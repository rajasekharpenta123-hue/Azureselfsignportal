terraform {
  required_version = ">= 1.4.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
  # Auth is picked up from ARM_CLIENT_ID / ARM_CLIENT_SECRET / ARM_TENANT_ID env vars
}

# ============================================================
# LOCALS
# ============================================================
locals {
  rg_name     = var.create_new_rg ? azurerm_resource_group.rg[0].name : data.azurerm_resource_group.existing[0].name
  rg_location = var.create_new_rg ? azurerm_resource_group.rg[0].location : data.azurerm_resource_group.existing[0].location

  # Split "Standard_LRS" / "Premium_ZRS" etc. into tier + replication
  storage_parts       = split("_", var.storage_sku)
  storage_tier        = local.storage_parts[0]
  storage_replication = length(local.storage_parts) > 1 ? local.storage_parts[1] : "LRS"
  storage_kind        = local.storage_tier == "Premium" ? "BlockBlobStorage" : "StorageV2"

  # VNet/subnet RG (defaults to current RG if empty)
  vnet_rg = var.vnet_resource_group != "" ? var.vnet_resource_group : local.rg_name
}

# ============================================================
# RESOURCE GROUP
# ============================================================
resource "azurerm_resource_group" "rg" {
  count    = var.create_new_rg ? 1 : 0
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

data "azurerm_resource_group" "existing" {
  count = var.create_new_rg ? 0 : 1
  name  = var.resource_group_name
}

# ============================================================
# VIRTUAL MACHINE
# ============================================================
resource "azurerm_public_ip" "vm_pip" {
  count               = var.resource_type == "vm" ? 1 : 0
  name                = "${var.vm_name}-pip"
  location            = local.rg_location
  resource_group_name = local.rg_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_virtual_network" "vm_vnet" {
  count               = var.resource_type == "vm" ? 1 : 0
  name                = "${var.vm_name}-vnet"
  address_space       = ["10.10.0.0/16"]
  location            = local.rg_location
  resource_group_name = local.rg_name
  tags                = var.tags
}

resource "azurerm_subnet" "vm_subnet" {
  count                = var.resource_type == "vm" ? 1 : 0
  name                 = "${var.vm_name}-subnet"
  resource_group_name  = local.rg_name
  virtual_network_name = azurerm_virtual_network.vm_vnet[0].name
  address_prefixes     = ["10.10.1.0/24"]
}

resource "azurerm_network_security_group" "vm_nsg" {
  count               = var.resource_type == "vm" ? 1 : 0
  name                = "${var.vm_name}-nsg"
  location            = local.rg_location
  resource_group_name = local.rg_name
  tags                = var.tags

  security_rule {
    name                       = "SSH"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_interface" "vm_nic" {
  count               = var.resource_type == "vm" ? 1 : 0
  name                = "${var.vm_name}-nic"
  location            = local.rg_location
  resource_group_name = local.rg_name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.vm_subnet[0].id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.vm_pip[0].id
  }
}

resource "azurerm_network_interface_security_group_association" "vm_nsg_assoc" {
  count                     = var.resource_type == "vm" ? 1 : 0
  network_interface_id      = azurerm_network_interface.vm_nic[0].id
  network_security_group_id = azurerm_network_security_group.vm_nsg[0].id
}

resource "azurerm_linux_virtual_machine" "vm" {
  count                           = var.resource_type == "vm" ? 1 : 0
  name                            = var.vm_name
  resource_group_name             = local.rg_name
  location                        = local.rg_location
  size                            = var.vm_size
  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false
  network_interface_ids           = [azurerm_network_interface.vm_nic[0].id]
  tags                            = var.tags

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }
}

# ============================================================
# STORAGE ACCOUNT
# ============================================================
resource "azurerm_storage_account" "sa" {
  count                    = var.resource_type == "storage" ? 1 : 0
  name                     = var.storage_name
  resource_group_name      = local.rg_name
  location                 = local.rg_location
  account_tier             = local.storage_tier
  account_replication_type = local.storage_replication
  account_kind             = local.storage_kind
  min_tls_version          = "TLS1_2"
  tags                     = var.tags

  # Enforce lowercase alphanumeric + length
  lifecycle {
    precondition {
      condition     = can(regex("^[a-z0-9]{3,24}$", var.storage_name))
      error_message = "storage_name must be 3-24 characters, lowercase letters and numbers only."
    }
  }
}

# ============================================================
# APP SERVICE
# ============================================================
resource "azurerm_service_plan" "asp" {
  count               = var.resource_type == "appservice" ? 1 : 0
  name                = "${var.appservice_name}-plan"
  location            = local.rg_location
  resource_group_name = local.rg_name
  os_type             = "Linux"
  sku_name            = var.appservice_plan_sku
  tags                = var.tags
}

resource "azurerm_linux_web_app" "app" {
  count               = var.resource_type == "appservice" ? 1 : 0
  name                = var.appservice_name
  location            = local.rg_location
  resource_group_name = local.rg_name
  service_plan_id     = azurerm_service_plan.asp[0].id
  https_only          = true
  tags                = var.tags

  site_config {
    always_on = false
    application_stack {
      python_version = "3.11" # must match var.appservice_runtime; see note below
    }
  }
}

# ============================================================
# ATTACH DATA DISK TO EXISTING VM
# ============================================================
data "azurerm_virtual_machine" "target_vm" {
  count               = var.resource_type == "attach-disk" ? 1 : 0
  name                = var.target_vm_name
  resource_group_name = local.rg_name
}

resource "azurerm_managed_disk" "data_disk" {
  count                = var.resource_type == "attach-disk" ? 1 : 0
  name                 = var.disk_name
  location             = local.rg_location
  resource_group_name  = local.rg_name
  storage_account_type = var.disk_sku
  create_option        = "Empty"
  disk_size_gb         = var.disk_size_gb
  tags                 = var.tags
}

resource "azurerm_virtual_machine_data_disk_attachment" "attach" {
  count              = var.resource_type == "attach-disk" ? 1 : 0
  managed_disk_id    = azurerm_managed_disk.data_disk[0].id
  virtual_machine_id = data.azurerm_virtual_machine.target_vm[0].id
  lun                = var.disk_lun
  caching            = "ReadOnly" # safe for Premium & Standard disks
}

# ============================================================
# ADD SUBNET TO EXISTING VNET
# ============================================================
data "azurerm_virtual_network" "target_vnet" {
  count               = var.resource_type == "add-subnet" ? 1 : 0
  name                = var.vnet_name
  resource_group_name = local.vnet_rg
}

resource "azurerm_subnet" "new_subnet" {
  count                = var.resource_type == "add-subnet" ? 1 : 0
  name                 = var.subnet_name
  resource_group_name  = local.vnet_rg
  virtual_network_name = data.azurerm_virtual_network.target_vnet[0].name
  address_prefixes     = [var.subnet_prefix]

  lifecycle {
    precondition {
      condition     = can(cidrnetmask(var.subnet_prefix))
      error_message = "subnet_prefix must be a valid CIDR, e.g. 10.0.5.0/24."
    }
  }
}