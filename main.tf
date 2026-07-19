# ── Keystone: the L4-L7 device ───────────────────────────────────────────────────
# The L4-L7 device (vnsLDevVip) represents a service appliance (physical, virtual,
# or cloud) registered into the ACI policy model; its id is the Distinguished Name
# uni/tn-{tenant}/lDevVip-{name}. `name` is immutable — a change forces a new
# device. aci_l4_l7_device is a classic (SDKv2) resource: the parent tenant is
# wired through its own tenant_dn attribute (this resource has no parent_dn
# attribute in the live schema), boolean-style knobs are yes/no strings, and the
# VMM-domain relation is a genuine nested block rather than a typed attribute.
resource "aci_l4_l7_device" "this" {
  tenant_dn = var.tenant_dn
  name      = var.l4_l7_device.name

  active           = var.l4_l7_device.active ? "yes" : "no"
  context_aware    = var.l4_l7_device.context_aware
  device_type      = var.l4_l7_device.device_type
  function_type    = var.l4_l7_device.function_type
  is_copy          = var.l4_l7_device.is_copy ? "yes" : "no"
  managed          = var.l4_l7_device.managed ? "yes" : "no"
  mode             = var.l4_l7_device.mode
  promiscuous_mode = var.l4_l7_device.promiscuous_mode ? "yes" : "no"
  service_type     = var.l4_l7_device.service_type
  trunking         = var.l4_l7_device.trunking ? "yes" : "no"

  # Metadata tail.
  annotation  = var.l4_l7_device.annotation
  name_alias  = var.l4_l7_device.name_alias
  description = var.l4_l7_device.description

  # Flat classic relation (vnsRsALDevToPhysDomP) — a physical domain DN, for
  # PHYSICAL devices. Left at the provider default when null.
  relation_vns_rs_al_dev_to_phys_dom_p = var.l4_l7_device.relation_to_physical_domain

  # Genuine nested block (vnsRsALDevToDomP, TypeSet, max 1) — a VMM domain binding,
  # for VIRTUAL devices. Rendered as a dynamic block, present only when set.
  dynamic "relation_vns_rs_al_dev_to_dom_p" {
    for_each = var.l4_l7_device.relation_to_vmm_domain == null ? [] : [var.l4_l7_device.relation_to_vmm_domain]
    content {
      domain_dn      = relation_vns_rs_al_dev_to_dom_p.value.domain_dn
      switching_mode = relation_vns_rs_al_dev_to_dom_p.value.switching_mode
    }
  }
}

# ── Children: concrete devices (cluster members) ─────────────────────────────────
# One aci_concrete_device (vnsCDev) per entry, iterated with for_each over a keyed
# map so inserts/removals never churn the whole set. Each is created under the
# L4-L7 device via l4_l7_device_dn = the keystone's DN.
resource "aci_concrete_device" "this" {
  for_each = var.concrete_devices

  l4_l7_device_dn = aci_l4_l7_device.this.id
  name            = coalesce(each.value.name, each.key)

  annotation        = each.value.annotation
  name_alias        = each.value.name_alias
  description       = each.value.description
  vm_name           = each.value.vm_name
  vmm_controller_dn = each.value.vmm_controller_dn
}

# ── Children: concrete interfaces ────────────────────────────────────────────────
# One aci_concrete_interface (vnsCIf) per entry, keyed independently of its parent
# concrete device and linked to it by the caller-supplied concrete_device_key (a
# key into var.concrete_devices) — the standard flattened parent/child pattern for
# a two-level for_each hierarchy under one keystone.
resource "aci_concrete_interface" "this" {
  for_each = var.concrete_interfaces

  concrete_device_dn = aci_concrete_device.this[each.value.concrete_device_key].id
  name               = coalesce(each.value.name, each.key)

  annotation  = each.value.annotation
  name_alias  = each.value.name_alias
  description = each.value.description
  encap       = each.value.encap
  vnic_name   = each.value.vnic_name

  # Flat classic relation (vnsRsCIfPathAtt) — the fabric path (leaf port/PC/vPC)
  # this concrete interface attaches to.
  relation_vns_rs_c_if_path_att = each.value.relation_to_fabric_path
}

# ── Children: logical interfaces ─────────────────────────────────────────────────
# One aci_l4_l7_logical_interface (vnsLIf) per entry, created directly under the
# L4-L7 device and binding zero or more concrete interfaces (by key into
# var.concrete_interfaces) via the flat set relation relation_vns_rs_c_if_att_n.
resource "aci_l4_l7_logical_interface" "this" {
  for_each = var.logical_interfaces

  l4_l7_device_dn = aci_l4_l7_device.this.id
  name            = coalesce(each.value.name, each.key)

  annotation               = each.value.annotation
  name_alias               = each.value.name_alias
  description              = each.value.description
  encap                    = each.value.encap
  enhanced_lag_policy_name = each.value.enhanced_lag_policy_name

  relation_vns_rs_c_if_att_n = [
    for ck in each.value.relation_to_concrete_interfaces : aci_concrete_interface.this[ck].id
  ]
}

# ── Children: imports into other tenants ─────────────────────────────────────────
# One aci_imported_logical_device (vnsLDevIf) per entry — a reference to this
# device's DN created under a (typically different) tenant's parent_dn, so a
# service graph in that tenant can consume the device cluster owned here.
resource "aci_imported_logical_device" "this" {
  for_each = var.imports

  parent_dn      = each.value.parent_dn
  logical_device = aci_l4_l7_device.this.id
  name           = coalesce(each.value.name, each.key)

  annotation  = each.value.annotation
  name_alias  = each.value.name_alias
  description = each.value.description

  annotations = length(each.value.annotations) > 0 ? [
    for k, v in each.value.annotations : { key = k, value = v }
  ] : null
  tags = length(each.value.tags) > 0 ? [
    for k, v in each.value.tags : { key = k, value = v }
  ] : null
}
