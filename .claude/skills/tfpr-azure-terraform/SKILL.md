---
name: tfpr-azure-terraform
description: >-
  Units in an Azure infrastructure-live repository run by the tfpr PR engine:
  a unit's terragrunt.hcl and main.tf, root.hcl and the customer.hcl,
  tenant.hcl, subscription.hcl, env.hcl and region.hcl layers, Azure Verified
  Modules, sharing values or secrets between units, and the tfpr plan and apply
  flow. Also Terraform style for unit code and the Terragrunt 1.0 CLI. Use it
  to add, change or review a unit or a hierarchy file, to choose or upgrade a
  module, to take over a Renovate PR, to read a plan or explain an unexpected
  replace, or to answer a Terraform or Terragrunt question in such a
  repository, even when the request names neither tool.
---

# tfpr Azure Terraform

How to write and review units in an Azure live repository that the `tfpr`
engine plans and applies from pull request comments.

## Read AGENTS.md first

The repository's `AGENTS.md` holds the house rules. This skill is the how-to
and the reference behind them. When the two disagree, `AGENTS.md` wins, and the
repository's own files win over both: `mise.toml`, `projects.yml`, the workflow
files and each `main.tf` are the truth for pins.

Before any change, read these `AGENTS.md` sections: **Core concepts**,
**Authoring rules for units** (shape, modules, naming, tags, sharing values),
**Commands** (what never runs from a shell) and **Definition of done**.

Then read the `generate "context"` block in the repository's `live/root.hcl`.
It lists every name `local.context` holds there. Repositories differ, so use
only the names you find in it.

## Mental model

- **The repository.** One Azure tenant. Everything deployable sits under
  `live/`, and folder names under `live/` are management group IDs. Below a
  management group: a subscription folder, a region folder, then units.
- **A unit** is a folder holding `terragrunt.hcl`. It is one Terraform root
  with its own state, keyed by its path. A folder without `terragrunt.hcl` is
  invisible: the engine never plans it.
- **The root contract.** Every unit includes `live/root.hcl`. The root
  generates `backend.tf`, `providers.tf` and `context.tf` into the unit at run
  time. Units never carry a backend or a default provider block.
- **The context.** `root.hcl` reads the nearest `tenant.hcl`,
  `subscription.hcl`, `env.hcl` and `region.hcl` above the unit, and
  `customer.hcl` where the repository has one, and writes them into
  `local.context`. Position in the tree is the wiring.
- **The engine.** `tfpr` discovers units from `projects.yml`, plans every
  impacted unit when a PR opens, and applies on a `tfpr apply` comment. Nobody
  applies from a shell. State is real, so a wrong state command is not undone
  by a revert.

Most public Terragrunt examples use other shapes: a catalog repository with
`?ref=` git sources, Stacks (`terragrunt.stack.hcl`), or `_envcommon` with a
second include. Never bring them in. tfpr discovery skips a stack, so its PR
plans nothing and merges green having deployed nothing. Review a repository
built that way by its own conventions, and treat a migration as its own project.

## The unit contract

A unit is `terragrunt.hcl` plus `main.tf`, and a committed
`.terraform.lock.hcl`. Nothing else, unless a `dependency` block forces an
`outputs.tf` on the producer and a `variables.tf` on the consumer, or the unit
vendors a library under `lib/`.

| File | Holds |
| --- | --- |
| `terragrunt.hcl` | A short header comment, `include "root"`, and optional `dependencies`, `dependency` or provider override. No resources, no `terraform { source }` |
| `main.tf` | Plain Terraform. Locals, then data sources, then Azure Verified Module calls at an exact `version` with `enable_telemetry = false` |
| `.terraform.lock.hcl` | Provider hashes for your platform and `linux_amd64` |

Names and locations come from `local.context`. A unit never hardcodes a
region, an environment or its own subscription id. Detail:
[references/unit-anatomy.md](references/unit-anatomy.md).

## Workflow: add a unit

1. **Place it.** Pick the folder from the hierarchy: management group,
   subscription, region (or `_global`), unit name. Confirm a
   `subscription.hcl`, `env.hcl` and `region.hcl` exist above it.
   Done when the path matches the tree's existing pattern and all three layer
   files resolve from it. See
   [references/hierarchy.md](references/hierarchy.md).
2. **Write `terragrunt.hcl`** from
   [templates/unit-terragrunt.hcl](templates/unit-terragrunt.hcl). Fill the
   header: what the unit owns, its providers, why it has its own state. Add a
   `dependencies` path for every unit that must apply first.
3. **Write `main.tf`** from [templates/unit-main.tf](templates/unit-main.tf).
   Find the AVM module, pin its version and read its inputs as in
   [references/modules.md](references/modules.md). Copy the tag block as
   `AGENTS.md` says under **Tags**, and build names in the CAF order from the
   `local.context` names in `live/root.hcl`. Follow
   [references/terraform-style.md](references/terraform-style.md).
4. **Choose how values cross units.** Take the first option that fits in
   [references/sharing-values.md](references/sharing-values.md). Done when every
   value from another unit is a derived name, a data source, an ephemeral Key
   Vault read, or a justified `dependency`.
5. **Run the local checks.** All of these pass, except that a unit with a
   `dependency` block cannot [validate offline](references/hierarchy.md#validating-offline).
   `git add` comes before `pre-commit`, which skips untracked files:

   ```sh
   terragrunt hcl fmt
   terraform fmt -recursive live/
   terragrunt --working-dir live/<unit> init -backend=false
   TG_NO_AUTO_INIT=true terragrunt --working-dir live/<unit> validate
   TG_NO_AUTO_INIT=true terragrunt --working-dir live/<unit> run -- providers lock -platform=darwin_arm64 -platform=linux_amd64
   git add live/<unit>   # and any new layer file above it
   pre-commit run --all-files
   ```

6. **Open the PR.** Branch with a `feat/` or `fix/` prefix, add a line under
   `## [Unreleased]` in `CHANGELOG.md`, fill in the PR template with the
   impacted units and any pin that moved.
7. **Read the plan.** The engine plans every impacted unit and its dependents
   and posts a report comment. Read every create, delete and replace, and every
   gate row, as in
   [references/reading-a-plan.md](references/reading-a-plan.md). Push a fix and
   the engine re-plans. Done when the plan shows only the intended changes and
   no gate row is red.
8. **Apply through the PR.** After the required review, a person with write
   access comments `tfpr apply`. Units apply in dependency order. Merge once
   `tfpr / merge-gate` is green. Posting `tfpr apply` is never yours to do
   unless the user asks in the same conversation.

Commands and flags: [tfpr command reference](https://docs.nrit.cloud/reference/commands/).
The run flow and cross-PR unit locks:
[Plan and apply](https://docs.nrit.cloud/operations/plan-and-apply/).

## Workflow: upgrade a module

Follow [references/upgrades.md](references/upgrades.md), also for an open
Renovate PR. Done when the notes of every release in between are read, the lock
file matches, `CHANGELOG.md` has its entry, and every replace and delete in
every unit's plan has a named cause.

## Workflow: review a unit

1. Read `AGENTS.md`, then the diff, then the newest plan report on the head
   commit, if one exists. An older report does not count. Look for removed
   units and for `moved` and `import` blocks.
2. Walk [references/review-checklist.md](references/review-checklist.md) top
   to bottom. Every item gets a verdict: pass, finding, or not applicable.
3. Report each finding with `file:line`, the rule it breaks, and the fix.
   Order findings by risk: state loss and secrets first, then plan failures,
   then style.

Done when every checklist item has a verdict and every finding names its fix.

## References

Open the matching page before you answer a question. Terragrunt 1.0 renamed
most commands and flags, and the platform shape differs from most public
examples, so answers from memory are often wrong.

| Question about | Read |
| --- | --- |
| A unit's files, its Terragrunt blocks, `local.context`, a provider override, the lock file, a provider version | [unit-anatomy.md](references/unit-anatomy.md) |
| `root.hcl`, the layer files, placement, where a value comes from, validating offline | [hierarchy.md](references/hierarchy.md) |
| Ordering units, moving a value between them, `dependency` and `inputs`, any secret | [sharing-values.md](references/sharing-values.md) |
| Backend, providers, AVM, azapi, provider registration | [azure.md](references/azure.md) |
| Which module or version to use, a module's inputs, no module | [modules.md](references/modules.md) |
| A module upgrade, a state move, a Renovate PR | [upgrades.md](references/upgrades.md) |
| A plan, an unexpected replace or delete | [reading-a-plan.md](references/reading-a-plan.md) |
| Terraform style: layout, naming, variables, `for_each`, the validation tools | [terraform-style.md](references/terraform-style.md) |
| What to check in a review | [review-checklist.md](references/review-checklist.md) |
| A Terragrunt command or flag, or an old name for one | [terragrunt-cli.md](references/terragrunt-cli.md) |

For anything the references do not cover, check
<https://docs.terragrunt.com/> for Terragrunt, the Terraform registry for a
module's inputs, and Microsoft Learn for Azure behavior. Platform behavior is
documented at <https://docs.nrit.cloud/>.

## Templates

Copy, then replace every `<placeholder>`. All of them pass `terraform fmt` and
`terragrunt hcl fmt`.

| File | Goes to |
| --- | --- |
| [templates/unit-terragrunt.hcl](templates/unit-terragrunt.hcl) | `live/<...>/<unit>/terragrunt.hcl` |
| [templates/unit-main.tf](templates/unit-main.tf) | `live/<...>/<unit>/main.tf` |
| [templates/subscription.hcl](templates/subscription.hcl) | Each subscription folder, or a flattened management group folder |
| [templates/env.hcl](templates/env.hcl) | Each subscription folder, and each environment folder |
| [templates/region.hcl](templates/region.hcl) | Each region folder, and each `_global` folder |
| [templates/customer.hcl](templates/customer.hcl) | `live/customer.hcl`, once, only where `root.hcl` reads that file. The bootstrap normally writes it |

There is no template for `root.hcl`: the repository's own `live/root.hcl` is
the one to read.
