# Terraform style for units

How Terraform code in a unit should look. It applies to `main.tf`, and to the
`variables.tf` and `outputs.tf` that a `dependency` sometimes forces. The
house rules in `AGENTS.md` sit on top of this page and win where they differ.

## Contents

- [Files inside a unit](#files-inside-a-unit)
- [Formatting](#formatting)
- [Order inside a block](#order-inside-a-block)
- [Naming](#naming)
- [Locals](#locals)
- [Variables](#variables)
- [Outputs](#outputs)
- [for_each and count](#for_each-and-count)
- [Versions and providers](#versions-and-providers)
- [Comments](#comments)
- [Validation tools](#validation-tools)

## Files inside a unit

Everything lives in `main.tf`, in this order: `locals`, an aliased
`provider` if the unit needs one, `data`, `ephemeral`, `module`, `resource`. One file per unit keeps a reviewer on one page, and the
generated `context.tf`, `providers.tf` and `backend.tf` cover what other
layouts split into `versions.tf` or `providers.tf`.

Split only when a `dependency` forces it:

- `outputs.tf` on the producer, holding just the outputs a consumer reads.
- `variables.tf` on the consumer, holding just the variables its `inputs` set.

When `main.tf` grows past what one reviewer can follow, the unit is probably
two units. Split by change cadence, not by resource type.

## Formatting

`terraform fmt` decides the layout, and the pre-commit hook enforces it. Do not
fight it. What it does, so you write close to it the first time:

- Two spaces per indent level, no tabs.
- In a run of consecutive single-line arguments, the `=` signs line up. A blank
  line or a nested block starts a new run.
- One blank line between top-level blocks.

`.hcl` files follow the same rules through `terragrunt hcl fmt`.

```sh
terraform fmt -recursive live/
terragrunt hcl fmt
```

## Order inside a block

Put the arguments a reader needs first at the top, and lifecycle concerns at
the bottom. Separate each group with one blank line.

1. Meta-arguments that change what the block is: `source` and `version` on a
   module, then `for_each` or `count`, then `provider`.
2. Plain arguments, required ones first. Identity before configuration:
   `name`, `location`, `parent_id` or `resource_group_name`, then the rest.
3. `enable_telemetry` and `tags`, last among the arguments.
4. Nested blocks.
5. `lifecycle`, then `depends_on`.

```hcl
module "key_vault" {
  source  = "Azure/avm-res-keyvault-vault/azurerm"
  version = "<exact version>"

  name      = "kv-app-${local.context.environment}-${local.context.location_short}-<suffix>"
  location  = local.context.location
  parent_id = module.resource_group.resource_id
  tenant_id = local.context.tenant_id
  sku_name  = "standard"

  public_network_access_enabled = false
  purge_protection_enabled      = true

  enable_telemetry = false
  tags             = local.tags
}
```

The example shows the order, not a contract. Inputs change between releases,
so take them from the registry page of the version you pin.

## Naming

Two kinds of name, two sets of rules.

**Terraform labels** (the second string on a block, local and variable names):

- `snake_case`, lowercase, words separated by underscores.
- Name the role, not the type. The type is already on the block:
  `resource "azurerm_subnet" "workload"`, not `"workload_subnet"` or
  `"subnet_workload"`.
- Use `this` for the only instance of its type in the unit.
- Module labels describe what the module builds for this unit: `module "hub"`,
  `module "resource_group"`, `module "storage"`.
- Booleans read as a state: `public_access_enabled`, not `public_access`.
- Plural names for maps and lists: `subnets`, `role_assignments`.

**Azure resource names** follow the CAF component order and the CAF
abbreviations, built from `local.context`. The rule and the length exceptions
are in `AGENTS.md`, under **Naming**. Build each name once, in `locals` or in
the argument, never by string surgery on another resource's name.

```hcl
locals {
  name_suffix = "app-${local.context.environment}-${local.context.location_short}"
}

# rg-app-prod-weu, vnet-app-prod-weu, kv-app-prod-weu-<suffix>
```

## Locals

- Compute a value once and give it a name when it is used twice, or when the
  expression needs a name to be readable.
- Keep the repository's tag block in `locals.tags` and pass it to every module.
- Prefer a flat map of named values over one deeply nested object.
- A local that couples to another unit's naming carries a one-line comment
  naming that unit.

## Variables

A unit declares variables only to receive `dependency` outputs. When it does:

- Always set `type`, as tight as the value allows. Prefer an `object({...})`
  over `any`.
- Always set `description`, saying what the value is and where it comes from.
- Add a `validation` block when a wrong value would deploy rather than fail,
  and make the `error_message` name the fix.
- Leave `default` off, so a missing input fails at plan instead of deploying a
  guess.
- `nullable = false` when null would mean nothing sensible.

```hcl
variable "hub_firewall_private_ip" {
  type        = string
  description = "Private IP of the hub firewall, from the connectivity hub unit's output."
  nullable    = false

  validation {
    condition     = can(cidrhost("${var.hub_firewall_private_ip}/32", 0))
    error_message = "hub_firewall_private_ip must be an IPv4 address. Check the hub unit's outputs."
  }
}
```

## Outputs

A unit declares outputs only when another unit reads them through a
`dependency`. Keep them to what that consumer reads.

- Always set `description`.
- Output ids and names, not whole resource objects. A whole object couples the
  consumer to every attribute and puts all of it in the consumer's state.
- Never output a secret. See
  [sharing-values.md](sharing-values.md#4-secrets-key-vault-read-ephemerally).

```hcl
output "gateway_url" {
  description = "Gateway URL of the APIM instance, read by the app unit."
  value       = module.apim.gateway_url
}
```

## for_each and count

Use `for_each` over a map with stable, meaningful keys for anything that has
more than one instance. Each instance's address then carries its key, so
adding or removing one entry touches only that entry.

```hcl
locals {
  subnets = {
    workload = { address_prefixes = ["10.20.1.0/26"] }
    data     = { address_prefixes = ["10.20.1.64/26"] }
  }
}

module "network_security_group" {
  source   = "Azure/avm-res-network-networksecuritygroup/azurerm"
  version  = "<exact version>"
  for_each = local.subnets

  name      = "nsg-app-${each.key}-${local.context.environment}-${local.context.location_short}"
  location  = local.context.location
  parent_id = module.resource_group.resource_id

  enable_telemetry = false
  tags             = local.tags
}

module "virtual_network" {
  source  = "Azure/avm-res-network-virtualnetwork/azurerm"
  version = "<exact version>"

  name          = "vnet-app-${local.context.environment}-${local.context.location_short}"
  location      = local.context.location
  parent_id     = module.resource_group.resource_id
  address_space = ["10.20.1.0/24"]

  subnets = {
    for key, subnet in local.subnets : key => {
      name                   = "snet-app-${key}-${local.context.environment}-${local.context.location_short}"
      address_prefixes       = subnet.address_prefixes
      network_security_group = { id = module.network_security_group[key].resource_id }
    }
  }

  enable_telemetry = false
  tags             = local.tags
}
```

Landing zone policy denies a subnet that has no network security group at the
moment it is created. Set the group inside the subnet, as above. A plain
`azurerm_subnet` with a separate association resource is denied, because the
association comes second.

With `count` over a list, removing the first item shifts every later index, and
the plan destroys and recreates resources that did not change. Keep `count`
for the on-or-off case:

```hcl
resource "azurerm_monitor_diagnostic_setting" "this" {
  count = var.diagnostics_enabled ? 1 : 0
  # ...
}
```

Changing a block from `count` to `for_each`, or changing its keys, changes
every address. Add `moved` blocks in the same PR, and read the plan for
replacements.

Most AVM modules already take maps for their repeated children
(`private_endpoints`, `role_assignments`, `subnets`). Use the module's map
before reaching for `for_each` on the module itself.

## Versions and providers

- **Modules:** an exact `version` on every registry module. No `~>`, no git
  source, no local path. tflint fails anything else.
- **Providers:** the `~>` constraints live in the `generate "provider"` block
  of `root.hcl` or of an overriding unit. The committed `.terraform.lock.hcl`
  is the real pin.
- **One pin per PR,** so the plan stays readable. Two exceptions: a grouped
  Renovate pull request may move several module versions together, and a module
  bump carries the lock file changes its new version needs.
- **Terraform and Terragrunt:** pinned in `mise.toml`, with floors in
  `root.hcl`. A unit sets neither.
- **No default provider configuration in a unit.** No default `provider` block,
  no `required_providers`, no `terraform { backend }`. The root generates them.
  A unit with a genuinely different provider set
  [overrides the whole block](unit-anatomy.md#overriding-the-provider-block).
- **A second subscription** takes a `provider` block with an `alias` in
  `main.tf`. A resource that uses it sets `provider = azurerm.<alias>`, a module
  sets `providers = { azurerm = azurerm.<alias> }`. A module built on `azapi`
  needs an `azapi` alias. Both switch registration off:

  ```hcl
  provider "azurerm" {
    alias                           = "management"
    subscription_id                 = local.management_subscription_id
    tenant_id                       = local.context.tenant_id
    resource_provider_registrations = "none"
    features {}
  }

  provider "azapi" {
    alias                      = "management"
    subscription_id            = local.management_subscription_id
    tenant_id                  = local.context.tenant_id
    skip_provider_registration = true
  }
  ```

- **Namespaces.** The generated provider blocks register nothing. A unit or the
  sub-vending module registers what it needs. See
  [azure.md](azure.md#provider-registration).

## Comments

A comment says why, when the code cannot. One line where you can.

- The `terragrunt.hcl` header is the one expected multi-line comment: what the
  unit owns, its providers, why it has its own state.
- Comment every naming coupling with another unit, on both sides.
- Comment every [cross-scope id](sharing-values.md#cross-scope-ids) with its
  owner.
- Do not narrate the code. `# create the resource group` above
  `module "resource_group"` adds nothing.

## Validation tools

What runs, and where. The pre-commit hooks and the PR's `pre-commit` job run
the same set, so a skipped local hook fails in CI and stops the plan.

| Tool | Checks | Runs |
| --- | --- | --- |
| `terraform fmt`, `terragrunt hcl fmt` | Layout | Commit and PR |
| `tflint` (`.tflint.hcl`) | The recommended ruleset, plus exact module versions. The required-providers rules are off because the root generates providers | Commit and PR |
| `checkov` (`.checkov.yaml`) | Static checks on the module calls only. `CKV_TF_1` is skipped because registry sources carry no commit hash | Commit and PR |
| Repository invariants | Generated files, state, plan output and secret files tracked by mistake, stack files, Terraform outside a unit, engine pins | Commit and PR |
| `terragrunt validate`, offline | Types, references, required arguments | Locally, with `init -backend=false` first |
| conftest, checkov, infracost | Policy, security and cost against the real plan, where modules have expanded | Every plan, as `post_plan` hooks |

The commands, in order, are in step 5 of
[Workflow: add a unit](../SKILL.md#workflow-add-a-unit).

The plan-time gates are described on
[Gates](https://docs.nrit.cloud/operations/gates/), and the hook model on
[Hook and step model](https://docs.nrit.cloud/reference/hooks/).

The review checklist that pulls all of this together is
[review-checklist.md](review-checklist.md).
