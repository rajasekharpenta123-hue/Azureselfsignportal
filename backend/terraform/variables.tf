# ============================================================
# CORE / SHARED
# ============================================================
variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "resource_group_name" {
  description = "Name of the resource group (new or existing)"
  type        = string
}

variable "location" {
  description = "Azure region for the resource"
  type        = string
}

variable "resource_type" {
  description = "Which resource to deploy"
  type        = string
  validation {
    condition = contains(
      ["vm", "storage", "appservice", "attach-disk", "add-subnet"],
      var.resource_type
    )
    error_message = "resource_type must be one of: vm, storage, appservice, attach-disk, add-subnet."
  }
}

variable "create_new_rg" {
  description = "true = create the RG, false = use existing"
  type        = bool
  default     = true
}

# ============================================================
# VIRTUAL MACHINE
# ============================================================
variable "vm_name" {
  description = "Name of the VM"
  type        = string
  default     = ""
}

variable "vm_size" {
  description = "Azure VM SKU"
  type        = string
  default     = "Standard_B1s"
}

variable "admin_username" {
  description = "VM admin username"
  type        = string
  default     = "azureuser"
}

variable "admin_password" {
  description = "VM admin password"
  type        = string
  default     = ""
  sensitive   = true
}

# ============================================================
# STORAGE ACCOUNT
# ============================================================
variable "storage_name" {
  description = "Storage account name (3-24 chars, lowercase, alphanumeric)"
  type        = string
  default     = ""
}

variable "storage_sku" {
  description = "Storage SKU like Standard_LRS, Premium_ZRS, Standard_GRS etc."
  type        = string
  default     = "Standard_LRS"
}

# ============================================================
# APP SERVICE
# ============================================================
variable "appservice_name" {
  description = "Name of the web app"
  type        = string
  default     = ""
}

variable "appservice_plan_sku" {
  description = "App service plan SKU (B1, P1v3, etc.)"
  type        = string
  default     = "B1"
}

variable "appservice_runtime" {
  description = "Runtime, e.g. PYTHON|3.11, NODE|20-lts, DOTNETCORE|8.0"
  type        = string
  default     = "PYTHON|3.11"
}

# ============================================================
# ATTACH DISK TO EXISTING VM
# ============================================================
variable "target_vm_name" {
  description = "Existing VM to attach the disk to"
  type        = string
  default     = ""
}

variable "disk_name" {
  description = "Name of the new managed disk"
  type        = string
  default     = ""
}

variable "disk_size_gb" {
  description = "Disk size in GiB"
  type        = number
  default     = 32
}

variable "disk_sku" {
  description = "Disk SKU (Standard_LRS, Premium_LRS, StandardSSD_LRS, ...)"
  type        = string
  default     = "Standard_LRS"
}

variable "disk_lun" {
  description = "LUN slot on the VM (0-63)"
  type        = number
  default     = 0
}

# ============================================================
# ADD SUBNET TO EXISTING VNET
# ============================================================
variable "vnet_name" {
  description = "Existing virtual network name"
  type        = string
  default     = ""
}

variable "vnet_resource_group" {
  description = "Resource group of the VNet (leave empty to use current RG)"
  type        = string
  default     = ""
}

variable "subnet_name" {
  description = "Name of the new subnet"
  type        = string
  default     = ""
}

variable "subnet_prefix" {
  description = "CIDR for the new subnet, e.g. 10.0.5.0/24"
  type        = string
  default     = ""
}

# ============================================================
# TAGS
# ============================================================
variable "tags" {
  description = "Common tags applied to resources"
  type        = map(string)
  default = {
    managed_by = "cloud-deployer"
  }
}