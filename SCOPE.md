# SCOPE.md — terraform-aci-l4-l7-device

## Design intent

Manage a Cisco ACI **L4-L7 device** (`aci_l4_l7_device`, class `vnsLDevVip`, DN
`uni/tn-{name}/lDevVip-{name}`) together with the objects that are meaningless without it — its concrete
cluster members, their concrete interfaces, its logical interfaces, and any references importing it into
other tenants — as one coherent unit. The device is the ACI representation of a service appliance (a
firewall, load balancer, or other service function) that a service graph inserts between EPGs/contracts.
Keeping the device and its member/interface topology in one module lets that whole service-insertion
target be authored, versioned, and reviewed atomically. The parent tenant, referenced physical/VMM
domains, fabric paths, and any consuming service-graph template are owned by their own modules and
consumed by reference.

## In scope

- `aci_l4_l7_device.this` — the L4-L7 device (single keystone), including its cluster/context posture
  (`active`, `context_aware`, `device_type`, `function_type`, `is_copy`, `managed`, `mode`,
  `promiscuous_mode`, `service_type`, `trunking`), the metadata tail, the flat classic relation to a
  physical domain, and the nested-block relation to a VMM domain.
- `aci_concrete_device.this` — concrete cluster members, created with `for_each` over a typed
  `concrete_devices` map keyed by a stable natural key.
- `aci_concrete_interface.this` — concrete interfaces, created with `for_each` over a typed
  `concrete_interfaces` map keyed independently and linked to its parent concrete device by a
  caller-supplied key.
- `aci_l4_l7_logical_interface.this` — logical interfaces, created with `for_each` over a typed
  `logical_interfaces` map, binding zero or more concrete interfaces by key.
- `aci_imported_logical_device.this` — references to this device imported into other tenants, created
  with `for_each` over a typed `imports` map keyed by a stable natural key (typically the target tenant
  name).

## Out of scope / consumed by DN

- The parent tenant (`tenant_dn`) — owned by `terraform-aci-tenant`, consumed as the device's `tenant_dn`.
- The physical domain and VMM domain referenced by `relation_to_physical_domain` /
  `relation_to_vmm_domain` — owned by `terraform-aci-physical-domain` / `terraform-aci-vmm-domain` and consumed
  by DN.
- The fabric path referenced by `concrete_interfaces[*].relation_to_fabric_path` — owned by the
  access-policy modules that create leaf ports/port-channels/vPCs, consumed by DN.
- The tenant(s) targeted by `imports[*].parent_dn` — owned by their own `terraform-aci-tenant` instances.
- The service-graph template that consumes this device — owned by
  `terraform-aci-l4-l7-service-graph-template`, consumed by this device's `id` (or, cross-tenant, by an
  import's `id`).
- `aci_relation_to_fibre_channel_path` (class `fvRsFcPathAtt`) is **excluded** from this module: its
  documented parent is `aci_application_epg` (DN `uni/tn-{name}/ap-{name}/epg-{name}/rsfcPathAtt-[{tDn}]`),
  not the L4-L7 device — it is an EPG-side fibre-channel path binding owned by
  `terraform-aci-application-epg`, not this device's MIT subtree.

## Consumes

| Input | Type | Source module |
|---|---|---|
| `tenant_dn` | string (DN) | terraform-aci-tenant |
| `l4_l7_device` | `object({...})` | caller (name + cluster/context posture + metadata + typed relations) |
| `concrete_devices` | `map(object({...}))` | caller |
| `concrete_interfaces` | `map(object({...}))` | caller (`concrete_device_key` references `concrete_devices`) |
| `logical_interfaces` | `map(object({...}))` | caller (`relation_to_concrete_interfaces` references `concrete_interfaces`) |
| `imports` | `map(object({...}))` | caller (`parent_dn` references another `terraform-aci-tenant` instance) |
| `l4_l7_device.relation_to_physical_domain` | string (DN) | terraform-aci-physical-domain |
| `l4_l7_device.relation_to_vmm_domain.domain_dn` | string (DN) | terraform-aci-vmm-domain |

## 🔑 Required APIC Roles & Privileges

- Role `tenant-admin` (or a custom role with **tenant-L4-L7-service-devices** write privilege) scoped to
  the tenant's security domain, to create/modify the device, its concrete devices/interfaces, and its
  logical interfaces.
- **Read** on the referenced physical domain, VMM domain, and fabric path(s).
- To create an `imports` entry, **write** privilege scoped to the *target* tenant's security domain (the
  tenant named by `imports[*].parent_dn`), in addition to read on this device.

## Cisco ACI Prerequisites

- A reachable APIC (`ACI_URL`) with the provider configured and authenticated by the caller (never in this
  module); in production, `insecure = false` with proper CA trust.
- The parent tenant (`tenant_dn`) exists.
- If `relation_to_physical_domain` is set, the referenced physical domain exists so the provider's DN
  validation passes; likewise for `relation_to_vmm_domain.domain_dn` against an existing VMM domain.
- Any fabric path referenced by `concrete_interfaces[*].relation_to_fabric_path` exists (the leaf
  port/port-channel/vPC is already configured).
- Any tenant targeted by `imports[*].parent_dn` exists.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | L4-L7 device DN (`uni/tn-{name}/lDevVip-{name}`) | service-graph template (device selection), `imports` (as `logical_device`) |
| `name` | Device name | composition / audit |
| `concrete_device_dns` | Map of `concrete_devices` key → concrete device DN | audits / downstream reference |
| `concrete_interface_dns` | Map of `concrete_interfaces` key → concrete interface DN | audits / downstream reference |
| `logical_interface_dns` | Map of `logical_interfaces` key → logical interface DN | service-graph logical interface context |
| `import_dns` | Map of `imports` key → imported logical device DN | cross-tenant service-graph consumers |

## Provider gotchas

- `l4_l7_device.name` is immutable (force-new) — a rename replaces the device and every concrete
  device/interface and logical interface under it.
- `aci_l4_l7_device` is a **classic (SDKv2)** resource: the parent is wired through its own `tenant_dn`
  attribute — the live schema exposes **no `parent_dn` attribute** on this resource, so `tenant_dn` is the
  correct (not deprecated) way to set the parent here.
- Boolean-style knobs (`active`, `is_copy`, `managed`, `promiscuous_mode`, `trunking`) are `yes`/`no`
  strings in the provider; the module surfaces them as `bool` and renders them.
- `relation_vns_rs_al_dev_to_phys_dom_p` is a flat string relation (classic shape);
  `relation_vns_rs_al_dev_to_dom_p` is a genuine nested block (`TypeSet`, max 1) rather than a typed
  attribute — the module renders it with a `dynamic` block, present only when
  `relation_to_vmm_domain` is set.
- `mode` accepts only `null` (inherit the provider default) or the single live-schema value
  `"legacy-Mode"` — confirmed against the provider's own validator, not assumed from documentation.
- `concrete_interfaces[*].concrete_device_key` and `logical_interfaces[*].relation_to_concrete_interfaces`
  are validated at plan time against the keys actually present in `concrete_devices` /
  `concrete_interfaces` — a typo surfaces before `apply`, not as a cryptic provider error.
- `validate_relation_dn` (provider default `true`) fails apply if `relation_to_physical_domain`,
  `relation_to_vmm_domain.domain_dn`, or a concrete interface's `relation_to_fabric_path` points at an
  object that does not exist — fix the missing referenced object rather than disabling validation.

## Design decisions

- Per this module suite's composite convention, the keystone is `aci_l4_l7_device.this`; concrete devices,
  concrete interfaces, logical interfaces, and cross-tenant imports are each a `for_each` map keyed by a
  stable natural key (never `count`).
- Per this suite's scope convention, the two-level concrete-device → concrete-interface hierarchy is
  flattened into two independently-keyed maps joined by a caller-supplied key, rather than nesting one
  resource's `for_each` inside another's — the standard pattern for a multi-level MIT subtree under one
  keystone.
- Per this suite's secure-by-default convention, the minimal call yields a single-context, non-trunking,
  non-promiscuous, physical `GoTo` device with no forced domain relations — nothing permissive by
  omission.
- Per this suite's type-is-the-contract convention, every closed enum (`context_aware`, `device_type`,
  `function_type`, `mode`, `service_type`, `switching_mode`) is validated at plan time using values
  confirmed against the live provider schema, and cross-map key references are validated structurally.
- Per this suite's coherence convention, `aci_relation_to_fibre_channel_path` is excluded here because its
  documented parent is the application EPG, not this device — it belongs to
  `terraform-aci-application-epg`.
