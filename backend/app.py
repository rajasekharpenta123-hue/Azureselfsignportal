import os
import json
import subprocess
import pathlib
import traceback
from flask import Flask, request, jsonify, session, send_from_directory, redirect
from flask_cors import CORS
import msal
from azure.identity import ClientSecretCredential
from azure.mgmt.resource import ResourceManagementClient
from azure.mgmt.subscription import SubscriptionClient
from azure.mgmt.compute import ComputeManagementClient
from azure.mgmt.network import NetworkManagementClient
from dotenv import load_dotenv

load_dotenv()

# ============================================================
# PATHS & APP SETUP
# ============================================================
BASE_DIR = pathlib.Path(__file__).resolve().parent
FRONTEND_DIR = BASE_DIR.parent / "frontend"

# THE CRITICAL FIX: Force a hardcoded absolute path
# This prevents Python from getting confused about relative folders.
TF_DIR = BASE_DIR / "terraform"
TF_DIR_STR = str(TF_DIR)

print(f"\n=======================================================")
print(f"🔍 LOOKING FOR TERRAFORM FILES AT THIS EXACT PATH:")
print(f"👉 {TF_DIR_STR}")
if not os.path.exists(TF_DIR_STR):
    print("❌ ERROR: THIS FOLDER DOES NOT EXIST!")
    print("You MUST create a folder named 'terraform' right inside the 'backend' folder.")
else:
    print("✅ FOLDER FOUND! Terraform will run here.")
print(f"=======================================================\n")

app = Flask(__name__, static_folder=None)
app.secret_key = os.getenv("SESSION_SECRET", "change-me-please")
CORS(app, supports_credentials=True)

# ============================================================
# AZURE / MSAL CONFIG
# ============================================================
TENANT_ID     = os.getenv("AZURE_TENANT_ID")
CLIENT_ID     = os.getenv("AZURE_CLIENT_ID")
CLIENT_SECRET = os.getenv("AZURE_CLIENT_SECRET")
REDIRECT_URI  = os.getenv("REDIRECT_URI", "http://localhost:5000/api/auth/callback")
AUTHORITY     = f"https://login.microsoftonline.com/{TENANT_ID}"
SCOPES        = ["https://management.azure.com/user_impersonation"]

msal_app = msal.ConfidentialClientApplication(
    CLIENT_ID,
    authority=AUTHORITY,
    client_credential=CLIENT_SECRET,
)

def sp_credential():
    return ClientSecretCredential(TENANT_ID, CLIENT_ID, CLIENT_SECRET)

def require_login(): return "user" in session

# ============================================================
# STATIC & AUTH
# ============================================================
@app.route("/")
def index(): return send_from_directory(FRONTEND_DIR, "index.html")

@app.route("/<path:path>")
def static_files(path): return send_from_directory(FRONTEND_DIR, path)

@app.get("/api/auth/login")
def auth_login():
    return redirect(msal_app.get_authorization_request_url(scopes=SCOPES, redirect_uri=REDIRECT_URI))

@app.get("/api/auth/callback")
def auth_callback():
    code = request.args.get("code")
    if not code: return "No code", 400
    result = msal_app.acquire_token_by_authorization_code(code=code, scopes=SCOPES, redirect_uri=REDIRECT_URI)
    if "access_token" in result:
        session["user"] = result.get("id_token_claims", {}).get("preferred_username", "user")
        return redirect("/?login=success")
    return "Login failed", 401

@app.get("/api/auth/me")
def auth_me():
    if "user" in session: return jsonify(authenticated=True, user=session["user"])
    return jsonify(authenticated=False)

@app.post("/api/auth/logout")
def auth_logout():
    session.clear()
    return jsonify(success=True, logout_url=f"{AUTHORITY}/oauth2/v2.0/logout?post_logout_redirect_uri=http://localhost:5000/")

# ============================================================
# AZURE DATA
# ============================================================
@app.get("/api/subscriptions")
def get_subscriptions():
    client = SubscriptionClient(sp_credential())
    return jsonify([{"id": s.subscription_id, "name": s.display_name} for s in client.subscriptions.list()])

@app.get("/api/resourcegroups/<sub_id>")
def get_resource_groups(sub_id):
    client = ResourceManagementClient(sp_credential(), sub_id)
    return jsonify([{"name": rg.name} for rg in client.resource_groups.list() if not rg.name.startswith("NetworkWatcher")])

@app.get("/api/regions/<sub_id>")
def get_regions(sub_id):
    client = SubscriptionClient(sp_credential())
    return jsonify([{"name": l.name, "display_name": l.display_name} for l in client.subscriptions.list_locations(sub_id)])

@app.get("/api/vm-sizes/<sub_id>/<location>")
def get_vm_sizes(sub_id, location):
    client = ComputeManagementClient(sp_credential(), sub_id)
    skus = client.resource_skus.list(filter=f"location eq '{location}'")
    sizes = []
    for sku in skus:
        if sku.resource_type == "virtualMachines" and location in sku.locations:
            caps = {c.name: c.value for c in sku.capabilities}
            sizes.append({"name": sku.name, "label": f"{sku.name} ({caps.get('vCPUs')} vCPU, {caps.get('MemoryGB')} GiB)"})
    return jsonify(sizes)

# ============================================================
# DEPLOYMENT (TERRAFORM)
# ============================================================
@app.post("/api/deploy")
def deploy():
    if not require_login(): return jsonify(success=False, error="Not authenticated"), 401

    if not os.path.exists(TF_DIR_STR):
        return jsonify(success=False, error=f"❌ FOLDER MISSING: Create a folder named 'terraform' at {TF_DIR_STR}"), 500

    payload = request.get_json() or {}
    
    # Ensure no empty strings are sent to Terraform
    rg_name = payload.get("resource_group_name", "").strip()
    loc = payload.get("location", "").strip()
    
    if not rg_name or not loc:
        return jsonify(success=False, error="❌ Resource Group or Location is missing. Please go back to Step 1 and ensure they are filled."), 400

    tf_vars = {
    # ---- Core ----
    "subscription_id":     payload.get("subscription_id", ""),
    "resource_group_name": rg_name,
    "location":            loc,
    "resource_type":       payload.get("resource_type", ""),
    "create_new_rg":       "true" if payload.get("rg_mode") == "new" else "false",

    # ---- VM ----
    "vm_name":         payload.get("vm_name", ""),
    "vm_size":         payload.get("vm_size", "Standard_B1s"),
    "admin_username":  payload.get("admin_username", "azureuser"),
    "admin_password":  payload.get("admin_password", ""),

    # ---- Storage ----
    "storage_name": payload.get("storage_name", ""),
    "storage_sku":  payload.get("storage_sku", "Standard_LRS"),

    # ---- App Service ----
    "appservice_name":     payload.get("appservice_name", ""),
    "appservice_plan_sku": payload.get("appservice_plan_sku", "B1"),
    "appservice_runtime":  payload.get("appservice_runtime", "PYTHON|3.11"),

    # ---- Attach disk ----
    "target_vm_name": payload.get("target_vm_name", ""),
    "disk_name":      payload.get("disk_name", ""),
    "disk_size_gb":   str(payload.get("disk_size_gb", 32)),
    "disk_sku":       payload.get("disk_sku", "Standard_LRS"),
    "disk_lun":       str(payload.get("disk_lun", 0)),

    # ---- Add subnet ----
    "vnet_name":           payload.get("vnet_name", ""),
    "vnet_resource_group": payload.get("vnet_resource_group", ""),
    "subnet_name":         payload.get("subnet_name", ""),
    "subnet_prefix":       payload.get("subnet_prefix", ""),
   }

    var_flags = [f"-var={k}={v}" for k, v in tf_vars.items() if v and str(v).strip() != ""]
    env = os.environ.copy()
    env.update({
        "ARM_CLIENT_ID": CLIENT_ID, "ARM_CLIENT_SECRET": CLIENT_SECRET,
        "ARM_TENANT_ID": TENANT_ID, "ARM_SUBSCRIPTION_ID": payload.get("subscription_id")
    })

    try:
        print("\n--- Running terraform init ---")
        init = subprocess.run(["terraform", "init", "-input=false"], cwd=TF_DIR_STR, env=env, capture_output=True, text=True)
        
        if init.returncode != 0:
            return jsonify(success=False, error="Terraform Init Failed", log=init.stderr), 500

        print("--- Running terraform apply ---")
        apply = subprocess.run(["terraform", "apply", "-auto-approve", "-input=false"] + var_flags, cwd=TF_DIR_STR, env=env, capture_output=True, text=True)
        
        if apply.returncode == 0:
            return jsonify(success=True, message="Resource deployed successfully!")
        else:
            # CRITICAL: This sends the actual error log to the frontend
            print("TERRAFORM ERROR:\n", apply.stderr)
            return jsonify(success=False, error="Terraform deployment failed.", log=apply.stderr), 500

    except FileNotFoundError:
        return jsonify(success=False, error="❌ Terraform is not installed on your computer or not in your PATH."), 500
    except Exception as e:
        import traceback
        print(traceback.format_exc())
        return jsonify(success=False, error=str(e)), 500
    
if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=True, use_reloader=False)