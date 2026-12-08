# ============================================================
# CORE
# ============================================================
output "resource_group_name" {
  value = local.rg_name
}

output "resource_group_location" {
  value = local.rg_location
}

output "resource_type" {
  value = var.resource_type
}

# ============================================================
# VIRTUAL MACHINE
# ============================================================
output "vm_id" {
  value = length(azurerm_linux_virtual_machine.vm) > 0 ? azurerm_linux_virtual_machine.vm[0].id : null
}

output "vm_public_ip" {
  value = length(azurerm_public_ip.vm_pip) > 0 ? azurerm_public_ip.vm_pip[0].ip_address : null
}

output "vm_private_ip" {
  value = length(azurerm_network_interface.vm_nic) > 0 ? azurerm_network_interface.vm_nic[0].private_ip_address : null
}

# ============================================================
# STORAGE ACCOUNT
# ============================================================
output "storage_account_id" {
  value = length(azurerm_storage_account.sa) > 0 ? azurerm_storage_account.sa[0].id : null
}

output "storage_account_primary_blob_endpoint" {
  value = length(azurerm_storage_account.sa) > 0 ? azurerm_storage_account.sa[0].primary_blob_endpoint : null
}

# ============================================================
# APP SERVICE
# ============================================================
output "app_service_url" {
  value = length(azurerm_linux_web_app.app) > 0 ? "https://${azurerm_linux_web_app.app[0].default_hostname}" : null
}

output "app_service_plan_id" {
  value = length(azurerm_service_plan.asp) > 0 ? azurerm_service_plan.asp[0].id : null
}

# ============================================================
# ATTACH DISK
# ============================================================
output "attached_disk_id" {
  value = length(azurerm_managed_disk.data_disk) > 0 ? azurerm_managed_disk.data_disk[0].id : null
}

output "disk_attachment_lun" {
  value = length(azurerm_virtual_machine_data_disk_attachment.attach) > 0 ? azurerm_virtual_machine_data_disk_attachment.attach[0].lun : null
}

# ============================================================
# SUBNET
# ============================================================
output "new_subnet_id" {
  value = length(azurerm_subnet.new_subnet) > 0 ? azurerm_subnet.new_subnet[0].id : null
}