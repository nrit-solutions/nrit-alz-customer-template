# Review checklist

Walk every item and give each a verdict: pass, finding, or not applicable.
Cite `file:line` for every finding, name the rule, and name the fix. Report
the highest-risk findings first: state loss and secrets, then plan failures,
then style.

Read `AGENTS.md` before you start. Where this list and `AGENTS.md` differ,
`AGENTS.md` wins.

## The plan you are reading

How to find and read it: [reading-a-plan.md](reading-a-plan.md).

- [ ] Every impacted unit has a completed plan on the pull request's head
      commit. A report marked Outdated, or from before the last push, does not
      count.
- [ ] Every replace and delete has a named cause. One without a cause, on a
      resource that holds data, stops the review.

## State and placement

- [ ] No unit was moved or renamed without the state-move procedure. The path
      is the state key, so a moved folder plans to recreate everything.
- [ ] No existing Azure resource is renamed to match a newer convention. A
      rename is a destroy and a create.
- [ ] A removed unit states its outcome in the pull request. `tfpr apply -p
      <unit>` destroys its resources, merging without it leaves them running
      with no owner, and a plain `tfpr apply` never destroys them. See
      [Decommissioning a unit](https://docs.nrit.cloud/operations/runbook/decommission-a-unit/).
- [ ] A removed unit and an added one with the same content are a move, not a
      decommission.
- [ ] Every `moved` block has a `from` that is in state, and the plan shows it
      as a move with no destroy.
- [ ] Every `import` block imports, with no create or replace of that resource.
      One resource is imported into one unit only.
- [ ] A `moved` or `import` block that has been applied is removed in a
      follow-up pull request.
- [ ] The unit sits under the right management group, subscription and region
      folder, or under `_global/` if it is region-agnostic.
- [ ] A `subscription.hcl`, `env.hcl` and `region.hcl` resolve above it.
- [ ] No `terragrunt.stack.hcl`, and no folder with `.tf` files but no
      `terragrunt.hcl`. Discovery skips both, and the PR merges green having
      deployed nothing.
- [ ] A filled-in placeholder folder has its `README.md` updated.

## Unit shape

- [ ] Only `terragrunt.hcl`, `main.tf` and `.terraform.lock.hcl` are added,
      unless a `dependency` forced an `outputs.tf` or `variables.tf`, or the
      unit vendors a library under `lib/` with a `README.md`.
- [ ] No generated `backend.tf`, `providers.tf` or `context.tf`, no state, no
      plan output, no `.terraform/` or `.terragrunt-cache/`, no `.env`, `*.pem`,
      `*.key` or non-example `*.tfvars`.
- [ ] `terragrunt.hcl` opens with the header: what the unit owns, its
      providers, why it has its own state.
- [ ] `include "root"` uses `find_in_parent_folders("root.hcl")` and
      `expose = true`.
- [ ] No `terraform { source }` block.
- [ ] A provider override sets `merge_strategy = "deep"` on the include, and
      the root's default `generate "provider"` is untouched.

## Ordering and values

- [ ] Every unit that must exist first is in a `dependencies` path.
- [ ] Each value from another unit uses the lightest option that works:
      convention, then data source, then Key Vault, then `dependency`.
- [ ] Every `dependency` is justified in the PR and follows every rule in
      [sharing-values.md](sharing-values.md#5-computed-value-dependency-last-resort).
- [ ] Every naming coupling with another unit is commented on both sides.
- [ ] Every literal id from outside the ancestor path names its owner.
- [ ] Values the `alz` provider reads are built from names, not outputs.

## Secrets

Check each secret against
[sharing-values.md](sharing-values.md#4-secrets-key-vault-read-ephemerally).

- [ ] No secret in the tree, in an output, or in state through one of the forms
      listed there as looking safe.
- [ ] Every secret the diff reads, generates or stores uses an `ephemeral` block
      and a `*_wo` argument, or is resolved service-side.
- [ ] Every `*_wo` argument has a `*_wo_version`, and a rotation bumps it.

## main.tf

- [ ] Content in order: `locals`, aliased `provider`, `data`, `ephemeral`,
      `module`, `resource`.
- [ ] Every registry module has an exact `version`. No `~>`, git or local
      source.
- [ ] Every AVM module sets `enable_telemetry = false`.
- [ ] No default `provider` block, no `required_providers` and no `backend`
      block. A `provider` block with an `alias` for a second subscription is
      fine, with `resource_provider_registrations = "none"` on `azurerm` and
      `skip_provider_registration = true` on `azapi`.
- [ ] Every `local.context` name exists in the `context` block of the
      repository's `live/root.hcl`.
- [ ] No hardcoded region, environment or own subscription id: all from
      `local.context`.
- [ ] Names follow the CAF order for where the unit lives, with CAF
      abbreviations (`log`, `id`, `afw`, `rg`, `vnet`, `kv`, `st`). Platform
      names carry no environment. Landing zone names do.
- [ ] Length-limited names fit: storage accounts and key vaults cap at 24
      characters. Vault names are unique across Azure, so they carry a suffix
      or a generated unique name.
- [ ] Every landing zone subnet gets its network security group when it is
      created, not through a later association.
- [ ] The tags match the repository's own set, found as in `AGENTS.md` under
      **Tags**. With an inherit policy, a virtual network carries them too.
- [ ] Repeated children use `for_each` over a map with stable keys. `count`
      only for on or off.
- [ ] A change from `count` to `for_each`, or a key change, ships with `moved`
      blocks.
- [ ] Labels are `snake_case`, name the role, and do not repeat the type.
- [ ] Variables and outputs, if present, have `type` and `description`, and
      secrets are not outputs.
- [ ] Event Grid event subscriptions use `azapi_resource`.
- [ ] A new resource namespace is registered for the target subscription. The
      generated provider blocks register nothing: a unit or the sub-vending
      module registers what it needs.
- [ ] Comments say why, in one line, and do not narrate the code.

## Pins

- [ ] A new unit ships `.terraform.lock.hcl` with `linux_amd64` hashes.
- [ ] One pin moves per PR, and the PR declares it. A grouped Renovate pull
      request for modules is fine, and so are the lock file changes a module
      version needs.
- [ ] A module bump names what its releases change, for every version in
      between. See [upgrades.md](upgrades.md#read-every-release-in-between).
- [ ] No lock file was deleted to make an error go away.
- [ ] Any `platform/alz` ref bump re-syncs the vendored architecture
      definition, and `amba` does not load `platform/alz`.

## Terragrunt and tooling

- [ ] No deprecated CLI anywhere: `run-all`, `*-all`, `--terragrunt-*`,
      `TERRAGRUNT_*`, `hclfmt`, a top-level `skip` or `retryable_errors`. Map
      each to its 1.0 form from [terragrunt-cli.md](terragrunt-cli.md).
- [ ] `pre-commit run --all-files` is clean, run after `git add`, because it
      skips untracked files.
- [ ] The offline `init -backend=false` and `validate` pass for every changed
      unit without a `dependency` block.

## The pull request

- [ ] `CHANGELOG.md` has an entry under `## [Unreleased]`.
- [ ] The PR template lists every impacted unit and every moved pin.
- [ ] The plan was read in full: every create, delete, replace and move.
- [ ] Every gate row was read. A clean policy row was checked against a rule
      that could actually match, since an unmatched rule also reads clean.
- [ ] `tfpr / merge-gate` is green before merge.
