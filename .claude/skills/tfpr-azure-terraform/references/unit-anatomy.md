# Unit anatomy

A unit is one folder, one Terraform root, one state file. This page covers
what goes in the folder and how its two files talk to the rest of the tree.
The house rules for the shape are in `AGENTS.md`, under **Authoring rules for
units**.

## Contents

- [The files](#the-files)
- [terragrunt.hcl](#terragrunthcl)
- [Overriding the provider block](#overriding-the-provider-block)
- [main.tf](#maintf)
- [local.context](#localcontext)
- [The lock file](#the-lock-file)
- [Where a unit lives](#where-a-unit-lives)

## The files

| File | Who writes it | Committed |
| --- | --- | --- |
| `terragrunt.hcl` | You | Yes |
| `main.tf` | You | Yes |
| `.terraform.lock.hcl` | `providers lock` | Yes |
| `outputs.tf` | You, only on a `dependency` producer | Yes |
| `variables.tf` | You, only on a `dependency` consumer | Yes |
| `lib/` | You, only to vendor a policy library, with a `README.md` | Yes |
| `backend.tf`, `providers.tf`, `context.tf` | `root.hcl`, at run time | Never |

The generated files carry resolved tenant and subscription ids. They are
gitignored, and the repository invariants hook fails a commit that tracks one.
A `versions.tf`, `locals.tf` or `data.tf` is not part of the shape: put that
content in `main.tf`.

## terragrunt.hcl

The common case is a header and an include:

```hcl
# network: the spoke VNet, its subnets and NSGs, and the hub peering.
# Providers: the root default set (azurerm, azapi, azuread).
# Own state because workloads in this landing zone change more often than the spoke.

include "root" {
  path   = find_in_parent_folders("root.hcl")
  expose = true
}

dependencies {
  paths = [
    "../../../../../platform/connectivity/westeurope/caf-connectivity-hub",
    "../../_global/lz-vending",
  ]
}
```

- The header says what the unit owns, which providers it needs, and why it has
  its own state. It is the one place a multi-line comment is expected.
- `expose = true` makes the root locals readable as
  `include.root.locals.<name>`. A provider override uses that.
- One include per unit.
- `dependencies` orders units and reads nothing. Its paths are relative to the
  unit's folder. The rules for it, and for `dependency` and `inputs`, are in
  [sharing-values.md](sharing-values.md). Units normally take no `inputs`: the
  context replaces them.
- A unit never carries `terraform { source = ... }`. The Terraform code is the
  `main.tf` beside it.
- `errors` (retries), `exclude` (skip a unit) and `feature` (runtime flags) are
  valid blocks the platform does not use. The engine passes no feature flags,
  so in CI a flag always takes its default. It finds units through
  `projects.yml`, so check how an excluded unit behaves in a PR before you rely
  on it. Every block and attribute:
  [HCL blocks](https://docs.terragrunt.com/reference/hcl/blocks/).

## Overriding the provider block

A unit that needs a different provider set declares its own
`generate "provider"` and sets `merge_strategy = "deep"` on the include:

```hcl
include "root" {
  path           = find_in_parent_folders("root.hcl")
  expose         = true
  merge_strategy = "deep"
}

generate "provider" {
  path      = "providers.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    # The whole set: terraform { required_providers { ... } }, then each provider.
    provider "azapi" {
      subscription_id            = "${include.root.locals.subscription_id}"
      tenant_id                  = "${include.root.locals.tenant_id}"
      skip_provider_registration = true
    }
  EOF
}
```

- The unit's block replaces the root's, so it carries the full set the unit
  needs. The worked examples are `_foundation/landing-zones` and
  `_foundation/amba`.
- Without the deep merge the run stops with
  `Detected generate blocks with the same name: [provider]`. The Terragrunt docs
  suggest a child block wins under any strategy. On Terragrunt 1.0 it does not.
- Never solve that error by deleting the root's block: every other unit depends
  on it.
- `overwrite_terragrunt` overwrites only files Terragrunt wrote, never a
  hand-written file of the same name.
- A provider block that needs the unit's own folder, such as a vendored `lib/`,
  gets it from `get_terragrunt_dir()`.

## main.tf

Plain Terraform that reads like any other root module. Order its content:

1. `locals`: the purpose, the name parts, the repository's tag block.
2. An aliased `provider`, only for a second subscription.
3. `data` sources, for values looked up by known name.
4. `ephemeral` blocks, for secrets read from Key Vault.
5. `module` calls to Azure Verified Modules.
6. Plain `resource` blocks, only where no AVM module fits.

Style rules for all of it are in [terraform-style.md](terraform-style.md).
[../templates/unit-main.tf](../templates/unit-main.tf) is the starting point.

## local.context

`root.hcl` writes `context.tf` into the unit, so `main.tf` reads the hierarchy
as plain Terraform. Read the `context` block in the repository's `live/root.hcl`
first, and use only the names it lists. These are the usual ones:

| Key | Comes from |
| --- | --- |
| `tenant_id` | `tenant.hcl` |
| `tenant_root_id` | `customer.hcl`, else an all-zero placeholder. `tenant.hcl` in a repository without that layer |
| `amba_action_group_email` | `customer.hcl`, else a placeholder. Not in every repository |
| `subscription_id` | the nearest `subscription.hcl` |
| `location`, `location_short` | the nearest `region.hcl` |
| `environment` | the nearest `env.hcl` |

It is the only supported way to read these values in `main.tf`. An id that is
not on an ancestor path is not in the context. See
[Cross-scope ids](sharing-values.md#cross-scope-ids).

## The lock file

Each unit commits `.terraform.lock.hcl`, and it decides which provider
versions plan and apply use. It needs the hashes for your machine and for the
runner, so `init` alone is not enough. The `providers lock` command that writes
them, right after the offline `init`, is in step 5 of
[Workflow: add a unit](../SKILL.md#workflow-add-a-unit).

The rules for moving a provider version are in `AGENTS.md`, under **Version
pins**, and in
[Versions](https://docs.nrit.cloud/reference/versions/#provider-lock-files).

## Where a unit lives

```text
live/<management group>/<subscription>/<region or _global>/<unit>/
```

- One unit per thing that changes on its own schedule. Two resources that
  hand each other a computed value belong in the same unit.
- Region-agnostic work (subscription placement, budgets, RBAC) goes under
  `_global/`, which still carries a nominal `region.hcl`.
- The folder path is the state key. Moving or renaming a unit points it at an
  empty state, and the next plan creates everything again. Follow
  [Moving or renaming a unit](https://docs.nrit.cloud/operations/runbook/move-or-rename-a-unit/).

The layer files and the placement rules are in [hierarchy.md](hierarchy.md).
A worked example of a workload unit:
[Add a workload unit](https://docs.nrit.cloud/scenarios/options/add-a-workload-unit/).
