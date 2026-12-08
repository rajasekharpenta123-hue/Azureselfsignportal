let currentResource = null;

// AUTH
function doLogin() { window.location.href = "/api/auth/login"; }
async function checkAuth() {
    const r = await fetch("/api/auth/me"); const d = await r.json();
    if (d.authenticated) {
        document.getElementById("whoami-header").textContent = d.user;
        document.getElementById("login-section").classList.add("hidden");
        document.getElementById("welcome-section").classList.remove("hidden");
    } else {
        document.getElementById("login-section").classList.remove("hidden");
    }
}
async function logout() {
    const r = await fetch("/api/auth/logout", { method: "POST" });
    const d = await r.json(); window.location.href = d.logout_url;
}

// NAVIGATION
function backHome() {
    document.getElementById('config-section').classList.add('hidden');
    document.getElementById('welcome-section').classList.remove('hidden');
}

function selectResource(type) {
    currentResource = type;
    document.getElementById('welcome-section').classList.add('hidden');
    document.getElementById('config-section').classList.remove('hidden');
    
    const titles = {
        'vm': '🖥️ Create a Virtual Machine',
        'storage': '🗄️ Create a Storage Account',
        'appservice': '🌐 Create an App Service',
        'attach-disk': '💾 Attach Data Disk',
        'add-subnet': '🕸️ Add Subnet'
    };
    document.getElementById('cfg-title').textContent = titles[type];
    
    renderForm();
    loadSubscriptions();
}

// RENDER THE SINGLE PAGE FORM
function renderForm() {
    const f = document.getElementById('resource-fields');
    let html = '';

    if (currentResource === 'vm') {
        html = `
        <div class="form-section">
            <h3 class="section-title">1. Basics</h3>
            <label class="req">Subscription</label>
            <select id="subscription" onchange="loadRegionsAndRGs(this.value)"></select>
            
            <label class="req">Resource Group</label>
            <select id="rg-mode" onchange="toggleRGMode()">
                <option value="new">Create new</option><option value="existing">Use existing</option>
            </select>
            <div id="new-rg"><label class="req">New RG Name</label><input id="rg-name" placeholder="my-resource-group" /></div>
            <div id="existing-rg" class="hidden"><label class="req">Select RG</label><select id="rg-select"></select></div>

            <label class="req">Region</label>
            <select id="region" onchange="loadVmSizes()"></select>
        </div>

        <div class="form-section">
            <h3 class="section-title">2. Instance Details</h3>
            <label class="req">Virtual Machine Name</label>
            <input id="vm_name" placeholder="my-vm" />
            
            <label class="req">Size</label>
            <select id="vm_size"><option>Select region first...</option></select>

            <label class="req">Admin Username</label>
            <input id="admin_username" value="azureuser" />
            
            <label class="req">Admin Password</label>
            <input type="password" id="admin_password" />
        </div>
        
        <div class="wizard-footer">
            <button class="btn-primary" onclick="deploy()">🚀 Create Resource</button>
        </div>
        <div id="deploy-status" class="status info hidden" style="margin-top: 15px;"></div>`;
    } 
    else if (currentResource === 'storage') {
        html = `
        <div class="form-section">
            <h3 class="section-title">1. Basics</h3>
            <label class="req">Subscription</label>
            <select id="subscription" onchange="loadRegionsAndRGs(this.value)"></select>
            
            <label class="req">Resource Group</label>
            <select id="rg-mode" onchange="toggleRGMode()">
                <option value="new">Create new</option><option value="existing">Use existing</option>
            </select>
            <div id="new-rg"><label class="req">New RG Name</label><input id="rg-name" placeholder="my-resource-group" /></div>
            <div id="existing-rg" class="hidden"><label class="req">Select RG</label><select id="rg-select"></select></div>

            <label class="req">Region</label>
            <select id="region"></select>
        </div>

        <div class="form-section">
            <h3 class="section-title">2. Storage Details</h3>
            <label class="req">Storage Account Name (lowercase, alphanumeric)</label>
            <input id="storage_name" placeholder="mystorageaccount123" />
            
            <label class="req">Performance</label>
            <select id="storage_performance" onchange="toggleStorageRedundancy()">
                <option value="Standard">Standard</option>
                <option value="Premium">Premium</option>
            </select>
            
            <label class="req">Redundancy</label>
            <select id="storage_redundancy">
                <option value="LRS">Locally-redundant storage (LRS)</option>
                <option value="ZRS">Zone-redundant storage (ZRS)</option>
                <option value="GRS">Geo-redundant storage (GRS)</option>
            </select>
        </div>
        
        <div class="wizard-footer">
            <button class="btn-primary" onclick="deploy()">🚀 Create Resource</button>
        </div>
        <div id="deploy-status" class="status info hidden" style="margin-top: 15px;"></div>`;
    }
    // Add other resources here if needed

    f.innerHTML = html;
}

// UI HELPERS
function toggleRGMode() {
    const mode = document.getElementById('rg-mode').value;
    document.getElementById('new-rg').classList.toggle('hidden', mode !== 'new');
    document.getElementById('existing-rg').classList.toggle('hidden', mode !== 'existing');
}

function toggleStorageRedundancy() {
    const perf = document.getElementById('storage_performance').value;
    const red = document.getElementById('storage_redundancy');
    if (perf === 'Premium') {
        red.innerHTML = `<option value="LRS">LRS</option><option value="ZRS">ZRS</option>`;
    } else {
        red.innerHTML = `<option value="LRS">LRS</option><option value="ZRS">ZRS</option><option value="GRS">GRS</option>`;
    }
}

// LOADERS
async function loadSubscriptions() {
    const r = await fetch("/api/subscriptions"); const subs = await r.json();
    const sel = document.getElementById('subscription');
    if(!sel) return;
    sel.innerHTML = subs.map(s => `<option value="${s.id}">${s.name}</option>`).join('');
    if(subs.length) loadRegionsAndRGs(subs[0].id);
}

async function loadRegionsAndRGs(subId) {
    const regRes = await fetch(`/api/regions/${subId}`); const regs = await regRes.json();
    const regSel = document.getElementById('region'); 
    if(regSel) {
        regSel.innerHTML = regs.map(r => `<option value="${r.name}">${r.display_name}</option>`).join('');
        if(currentResource === 'vm') loadVmSizes(); 
    }
    
    const rgRes = await fetch(`/api/resourcegroups/${subId}`); const rgs = await rgRes.json();
    const rgSel = document.getElementById('rg-select'); 
    if(rgSel) rgSel.innerHTML = rgs.map(r => `<option value="${r.name}">${r.name}</option>`).join('');
}

async function loadVmSizes() {
    const subId = document.getElementById('subscription').value;
    const loc = document.getElementById('region').value;
    const sel = document.getElementById('vm_size');
    if(!sel || !loc) return;
    sel.innerHTML = '<option>Loading sizes...</option>';
    const r = await fetch(`/api/vm-sizes/${subId}/${loc}`); 
    const sizes = await r.json();
    sel.innerHTML = sizes.length ? sizes.map(s => `<option value="${s.name}">${s.label}</option>`).join('') : '<option>No sizes available</option>';
}

// DEPLOY
async function deploy() {
    const status = document.getElementById('deploy-status');
    status.className = 'status info'; status.innerHTML = '⏳ Deploying via Terraform...'; status.classList.remove('hidden');

    // GRAB DATA DIRECTLY FROM THE FORM
    const rgMode = document.getElementById('rg-mode').value;
    const payload = {
        resource_type: currentResource,
        subscription_id: document.getElementById('subscription').value,
        rg_mode: rgMode,
        resource_group_name: rgMode === 'new' ? document.getElementById('rg-name').value : document.getElementById('rg-select').value,
        location: document.getElementById('region').value
    };

    if (currentResource === 'vm') {
        payload.vm_name = document.getElementById('vm_name').value;
        payload.vm_size = document.getElementById('vm_size').value;
        payload.admin_username = document.getElementById('admin_username').value;
        payload.admin_password = document.getElementById('admin_password').value;
    } else if (currentResource === 'storage') {
        payload.storage_name = document.getElementById('storage_name').value;
        payload.storage_sku = document.getElementById('storage_performance').value + '_' + document.getElementById('storage_redundancy').value;
    }

    // Simple validation to prevent 400 errors
    if(!payload.resource_group_name) {
        status.className = 'status err'; status.innerHTML = '❌ Error: Resource Group Name is required.'; return;
    }
    if(!payload.location) {
        status.className = 'status err'; status.innerHTML = '❌ Error: Region is required.'; return;
    }

    try {
        const res = await fetch('/api/deploy', { method: 'POST', headers: {'Content-Type':'application/json'}, body: JSON.stringify(payload) });
        const d = await res.json();
        
        if (d.success) { 
            status.className = 'status ok'; 
            status.innerHTML = `✅ ${d.message}`; 
        } else { 
            status.className = 'status err'; 
            status.innerHTML = `
                <b>❌ Failed: ${d.error}</b>
                <div style="margin-top: 10px;">
                    <details>
                        <summary style="cursor: pointer; color: #fca5a5;">Click to view error logs</summary>
                        <pre style="background: #000; color: #fff; padding: 10px; border-radius: 4px; font-size: 0.75rem; overflow-x: auto;">${d.log || 'No logs provided.'}</pre>
                    </details>
                </div>
            `; 
        }
    } catch (e) {
        status.className = 'status err'; status.innerHTML = `❌ Network error: ${e.message}`;
    }
}

checkAuth();