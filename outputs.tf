output "id" {
  description = <<-EOT
    Distinguished Name (DN) of the L4-L7 device — uni/tn-{tenant}/lDevVip-{name}.
    This is the primary cross-module reference: pass it as the device DN to a
    service-graph module, or as `logical_device` when importing this device into
    another tenant.
  EOT
  value       = aci_l4_l7_device.this.id
}

output "name" {
  description = "The L4-L7 device name (vnsLDevVip.name)."
  value       = aci_l4_l7_device.this.name
}

output "concrete_device_dns" {
  description = "Map of concrete_devices key => concrete device DN (vnsCDev) for every managed cluster member."
  value       = { for k, r in aci_concrete_device.this : k => r.id }
}

output "concrete_interface_dns" {
  description = "Map of concrete_interfaces key => concrete interface DN (vnsCIf) for every managed interface."
  value       = { for k, r in aci_concrete_interface.this : k => r.id }
}

output "logical_interface_dns" {
  description = "Map of logical_interfaces key => logical interface DN (vnsLIf) for every managed logical interface."
  value       = { for k, r in aci_l4_l7_logical_interface.this : k => r.id }
}

output "import_dns" {
  description = "Map of imports key => imported logical device DN (vnsLDevIf) for every tenant this device was imported into."
  value       = { for k, r in aci_imported_logical_device.this : k => r.id }
}
