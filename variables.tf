variable "tenant_dn" {
  type        = string
  description = <<-EOT
    Distinguished Name (DN) of the parent tenant this L4-L7 device is created under
    (e.g. module.tenant.id, DN format uni/tn-{name}). Wired to the device's tenant_dn
    attribute — aci_l4_l7_device is a classic (SDKv2) resource that exposes only
    tenant_dn (it has no parent_dn attribute). Required — an L4-L7 device cannot
    exist outside a tenant.
  EOT

  validation {
    condition     = can(regex("^uni/tn-", var.tenant_dn))
    error_message = "tenant_dn must be a tenant DN of the form uni/tn-{name}."
  }
}

variable "l4_l7_device" {
  description = <<-EOT
    The L4-L7 device to manage (resource aci_l4_l7_device, class vnsLDevVip,
    DN uni/tn-{name}/lDevVip-{name}).

    An L4-L7 device represents a physical, virtual, or cloud service appliance
    (firewall, load balancer, or other service function) registered into the ACI
    policy model so a service graph can insert it between EPGs/contracts. The
    minimal call (only `name`) produces the safe object: a single-context,
    non-trunking, non-promiscuous physical GoTo device with no forced relations.

    object({
      name             = string                                    # REQUIRED. Device cluster name; immutable — a change forces replacement. 1-64 chars.
      active           = optional(bool, false)                      # Active/active cluster mode. Off by default (active/standby).
      context_aware    = optional(string, "single-Context")         # single-Context | multi-Context. Single VRF context by default.
      device_type      = optional(string, "PHYSICAL")                # CLOUD | PHYSICAL | VIRTUAL.
      function_type    = optional(string, "GoTo")                    # GoThrough | GoTo | L1 | L2 | None.
      is_copy          = optional(bool, false)                       # Mark as a copy (tap/SPAN) device. Off by default.
      managed          = optional(bool, true)                       # Device is managed via its device package. On by default (the ACI class default).
      mode              = optional(string, null)                     # null (inherit provider default) or "legacy-Mode" — the only value the live schema currently accepts.
      promiscuous_mode = optional(bool, false)                       # Allow all traffic to reach the VM on a promiscuous port. Off by default.
      service_type     = optional(string, "OTHERS")                  # ADC | COPY | FW | NATIVELB | OTHERS.
      trunking         = optional(bool, false)                       # Enable 802.1Q trunking on the device's port group. Off by default.
      annotation       = optional(string, "orchestrator:terraform")  # ACI annotation marker; preserved so Terraform-managed objects are identifiable in APIC.
      name_alias       = optional(string, null)                      # Display alias shown in the APIC GUI.
      description      = optional(string, null)                      # Free-form description.
      relation_to_physical_domain = optional(string, null)           # Flat relation (vnsRsALDevToPhysDomP) — DN of a physical domain (phys:DomP), for PHYSICAL devices.
      relation_to_vmm_domain = optional(object({                     # Classic nested-block relation (vnsRsALDevToDomP) — a VMM domain binding, for VIRTUAL devices.
        domain_dn      = string                                     # REQUIRED. DN of the VMM domain (vmmDomP) the device VM is deployed in.
        switching_mode = optional(string, "native")                  # native | AVE. Native switching by default.
      }), null)
    })
  EOT

  type = object({
    name                        = string
    active                      = optional(bool, false)
    context_aware               = optional(string, "single-Context")
    device_type                 = optional(string, "PHYSICAL")
    function_type               = optional(string, "GoTo")
    is_copy                     = optional(bool, false)
    managed                     = optional(bool, true)
    mode                        = optional(string, null)
    promiscuous_mode            = optional(bool, false)
    service_type                = optional(string, "OTHERS")
    trunking                    = optional(bool, false)
    annotation                  = optional(string, "orchestrator:terraform")
    name_alias                  = optional(string, null)
    description                 = optional(string, null)
    relation_to_physical_domain = optional(string, null)
    relation_to_vmm_domain = optional(object({
      domain_dn      = string
      switching_mode = optional(string, "native")
    }), null)
  })

  validation {
    condition     = length(var.l4_l7_device.name) >= 1 && length(var.l4_l7_device.name) <= 64
    error_message = "l4_l7_device.name must be 1-64 characters (the ACI managed-object name limit)."
  }
  validation {
    condition     = can(regex("^[a-zA-Z0-9_.:-]+$", var.l4_l7_device.name))
    error_message = "l4_l7_device.name may contain only letters, digits, and the characters _ . : - (ACI naming rules; no spaces)."
  }
  validation {
    condition     = contains(["single-Context", "multi-Context"], var.l4_l7_device.context_aware)
    error_message = "l4_l7_device.context_aware must be one of: single-Context, multi-Context."
  }
  validation {
    condition     = contains(["CLOUD", "PHYSICAL", "VIRTUAL"], var.l4_l7_device.device_type)
    error_message = "l4_l7_device.device_type must be one of: CLOUD, PHYSICAL, VIRTUAL."
  }
  validation {
    condition     = contains(["GoThrough", "GoTo", "L1", "L2", "None"], var.l4_l7_device.function_type)
    error_message = "l4_l7_device.function_type must be one of: GoThrough, GoTo, L1, L2, None."
  }
  validation {
    condition     = var.l4_l7_device.mode == null || var.l4_l7_device.mode == "legacy-Mode"
    error_message = "l4_l7_device.mode must be null (inherit the provider default) or \"legacy-Mode\" — the only value the live schema currently accepts."
  }
  validation {
    condition     = contains(["ADC", "COPY", "FW", "NATIVELB", "OTHERS"], var.l4_l7_device.service_type)
    error_message = "l4_l7_device.service_type must be one of: ADC, COPY, FW, NATIVELB, OTHERS."
  }
  validation {
    condition     = var.l4_l7_device.relation_to_vmm_domain == null || contains(["native", "AVE"], var.l4_l7_device.relation_to_vmm_domain.switching_mode)
    error_message = "l4_l7_device.relation_to_vmm_domain.switching_mode must be one of: native, AVE."
  }
}

variable "concrete_devices" {
  description = <<-EOT
    Concrete devices (cluster members) under this L4-L7 device (resource
    aci_concrete_device, class vnsCDev), as a map keyed by a stable natural key —
    typically the member name. Empty (the default) creates no concrete devices.

    map(object({
      name              = optional(string, null)                     # Concrete device name. Defaults to the map key when null.
      annotation        = optional(string, "orchestrator:terraform")
      name_alias        = optional(string, null)
      description       = optional(string, null)
      vm_name           = optional(string, null)                     # Name of the VM in the VMM controller (virtual devices only).
      vmm_controller_dn = optional(string, null)                     # DN of the VMM controller hosting the VM (virtual devices only).
    }))
  EOT

  type = map(object({
    name              = optional(string, null)
    annotation        = optional(string, "orchestrator:terraform")
    name_alias        = optional(string, null)
    description       = optional(string, null)
    vm_name           = optional(string, null)
    vmm_controller_dn = optional(string, null)
  }))
  default = {}
}

variable "concrete_interfaces" {
  description = <<-EOT
    Concrete interfaces under a concrete device (resource aci_concrete_interface,
    class vnsCIf), as a map keyed by a stable natural key. Each entry names the
    `concrete_devices` key it belongs to. Empty (the default) creates none.

    map(object({
      concrete_device_key     = string                               # REQUIRED. Key into var.concrete_devices identifying the parent concrete device.
      name                    = optional(string, null)                # Interface name. Defaults to the map key when null.
      annotation              = optional(string, "orchestrator:terraform")
      name_alias              = optional(string, null)
      description             = optional(string, null)
      encap                   = optional(string, null)                # Port encapsulation, e.g. "vlan-100".
      vnic_name               = optional(string, null)                # vNIC name of the device VM this interface represents (virtual devices only).
      relation_to_fabric_path = optional(string, null)                # Flat relation (vnsRsCIfPathAtt) — DN of the fabric path (fabric:PathEp, a leaf port/PC/vPC) this interface attaches to.
    }))
  EOT

  type = map(object({
    concrete_device_key     = string
    name                    = optional(string, null)
    annotation              = optional(string, "orchestrator:terraform")
    name_alias              = optional(string, null)
    description             = optional(string, null)
    encap                   = optional(string, null)
    vnic_name               = optional(string, null)
    relation_to_fabric_path = optional(string, null)
  }))
  default = {}

  validation {
    condition = alltrue([
      for k, ci in var.concrete_interfaces : contains(keys(var.concrete_devices), ci.concrete_device_key)
    ])
    error_message = "Every concrete_interfaces[*].concrete_device_key must match a key present in var.concrete_devices."
  }
}

variable "logical_interfaces" {
  description = <<-EOT
    Logical interfaces under this L4-L7 device (resource
    aci_l4_l7_logical_interface, class vnsLIf), as a map keyed by a stable natural
    key. A logical interface groups one or more concrete interfaces (from
    `concrete_interfaces`, referenced by key) for consumption by a service graph's
    logical interface context. Empty (the default) creates none.

    map(object({
      name                             = optional(string, null)      # Logical interface name. Defaults to the map key when null.
      annotation                       = optional(string, "orchestrator:terraform")
      name_alias                       = optional(string, null)
      description                      = optional(string, null)
      encap                            = optional(string, null)      # Port encapsulation, e.g. "vlan-100".
      enhanced_lag_policy_name         = optional(string, null)      # Name of an enhanced LAG policy for PC/vPC-attached members.
      relation_to_concrete_interfaces  = optional(list(string), [])  # Keys into var.concrete_interfaces bound to this logical interface (vnsRsCIfAttN).
    }))
  EOT

  type = map(object({
    name                            = optional(string, null)
    annotation                      = optional(string, "orchestrator:terraform")
    name_alias                      = optional(string, null)
    description                     = optional(string, null)
    encap                           = optional(string, null)
    enhanced_lag_policy_name        = optional(string, null)
    relation_to_concrete_interfaces = optional(list(string), [])
  }))
  default = {}

  validation {
    condition = alltrue([
      for k, li in var.logical_interfaces : alltrue([
        for ck in li.relation_to_concrete_interfaces : contains(keys(var.concrete_interfaces), ck)
      ])
    ])
    error_message = "Every logical_interfaces[*].relation_to_concrete_interfaces entry must match a key present in var.concrete_interfaces."
  }
}

variable "imports" {
  description = <<-EOT
    References to this L4-L7 device imported into other tenants (resource
    aci_imported_logical_device, class vnsLDevIf, DN uni/tn-{name}/lDevIf-[{ldev}]),
    as a map keyed by a stable natural key — typically the target tenant name. Use
    this to consume a device cluster owned by one tenant from a service graph in
    another. Empty (the default) creates no imports.

    map(object({
      parent_dn   = string                                     # REQUIRED. DN of the tenant the import reference is created under (e.g. another module.tenant.id).
      name        = optional(string, null)                      # Import object name. Defaults to the map key when null.
      annotation  = optional(string, "orchestrator:terraform")
      name_alias  = optional(string, null)
      description = optional(string, null)
      annotations = optional(map(string), {})                   # tagAnnotation {key,value} pairs as a {key = value} map.
      tags        = optional(map(string), {})                   # tagTag {key,value} pairs as a {key = value} map.
    }))
  EOT

  type = map(object({
    parent_dn   = string
    name        = optional(string, null)
    annotation  = optional(string, "orchestrator:terraform")
    name_alias  = optional(string, null)
    description = optional(string, null)
    annotations = optional(map(string), {})
    tags        = optional(map(string), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for k, i in var.imports : can(regex("^uni/tn-", i.parent_dn))])
    error_message = "Every imports[*].parent_dn must be a tenant DN of the form uni/tn-{name}."
  }
}
