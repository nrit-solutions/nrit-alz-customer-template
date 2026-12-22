# AGENTS.md

Instructions for AI coding agents working in this repository. Humans should read
`README.md` first; this file is the same picture written for an agent, with the
rules that are easy to get wrong made explicit.

This file is generic and identical across every repository built on this
platform. It describes the shape and the standards, never one tenant's values.
Anything specific to this repository lives in the files it points at:
`README.md`, `ONBOARDING.md`, `CHANGELOG.md`, and the `live/` tree itself.

## What this repository is

An infrastructure-live repository for one Azure tenant. It holds Terragrunt
configuration for a Cloud Adoption Framework (CAF) landing zone under `live/`,
and it is operated by the `tfpr` comment-ops engine. Five caller files
in `.github/workflows/` consume it at a pinned release from the public
`nrit-solutions/tfpr` repository: two reusable workflows and three that run
the dispatch action.

Two things drive most of the rules below:

1. **You never apply infrastructure from a shell.** Plan and apply happen in CI,
   triggered by pull request comments. There are no local credentials for it and
   no push-to-main apply.
2. **State is real.** This tree manages a live tenant. A wrong `terraform state`
   or `az` command is not recoverable by reverting a commit.

Each repository owns its own version pins. Upgrades arrive as deliberate,
reviewed commits, never automatically.

## Read these before changing anything

In-repo, in this order:

| File | What it tells you |
| --- | --- |
| `README.md` | The shape of this repository and its change flow |
| `ONBOARDING.md` | Every value to set for this tenant, and the required repo configuration |

Everything else lives in the public platform documentation
(<https://docs.nrit.cloud/>). The repository carries no `docs/` folder.

| Page | Use it for |
| --- | --- |
| [Repository anatomy](https://docs.nrit.cloud/anatomy/) | The live tree, the root contract, the foundation units (including the multi-region decision and deploy order), the policy library |
| [Scenarios](https://docs.nrit.cloud/scenarios/) | Adding a connectivity hub, a landing zone, or a unit, each with a copyable example tree. The flattening rule |
| [Sharing data between units](https://docs.nrit.cloud/operations/sharing-data-between-units/) | How units share values and ordering. Read before adding any cross-unit reference |
| [Plan and apply](https://docs.nrit.cloud/operations/plan-and-apply/) | The run flow, dependency-ordered apply, cross-PR unit locks |
| [Gates](https://docs.nrit.cloud/operations/gates/) | The commit-time hooks and the plan-time policy, security, and cost gates |
| [Runbook](https://docs.nrit.cloud/operations/runbook/) | Teardown ordering, AMBA remediation, stale locks, moving a unit |
| [Versions](https://docs.nrit.cloud/reference/versions/) | What is pinned where |
| [Upgrades](https://docs.nrit.cloud/reference/upgrades/) | How to move a pin, and the steps for each engine major |
| [Azure Policy](https://docs.nrit.cloud/operations/policy/) | Customizing assignments, enforcement strategy, testing a policy change |
| [Command reference](https://docs.nrit.cloud/reference/commands/) | Every comment command and what it posts |
| [projects.yml schema](https://docs.nrit.cloud/reference/projects-yml/) | Discovery and hook configuration |
| [License](https://docs.nrit.cloud/reference/license/) | The license variables `tfpr apply` needs, and every license state |
| [Troubleshooting](https://docs.nrit.cloud/reference/troubleshooting/) | Failure modes and their fixes |

The docs site describes the platform as the template ships it. This repository
owns its own pins, so read a pin from the file that owns it. Prose in older
documents can be stale; the workflow files, `main.tf` files, and `mise.toml` are
the truth.

## Layout

```text
<repo>/
├── AGENTS.md, README.md, ONBOARDING.md, CHANGELOG.md, LICENSE
├── mise.toml                    # the pinned toolchain (terraform, terragrunt, linters)
├── projects.yml                 # engine discovery config and post-plan gate hooks
├── policy/                      # conftest policies (the policy gate)
│   └── tags.rego.example        #   a starter policy; drop .example to activate
├── .github/workflows/           # thin engine callers, plus the runner checks
└── live/                        # everything deployable
    ├── root.hcl                 # backend, providers, and the locals contract
    ├── tenant.hcl               # tenant id
    ├── customer.hcl             # root management group id, region, AMBA inbox (stamped repositories)
    ├── _foundation/             # tenant-wide governance, applied first
    │   ├── management-resources/#   Log Analytics, DCRs, AMA identity
    │   ├── landing-zones/       #   MG hierarchy, base policy, subscription placement
    │   │   └── lib/             #   vendored ALZ policy library
    │   └── amba/                #   Azure Monitor Baseline Alerts
    ├── platform/                # connectivity, identity, management, security
    ├── landingzones/            # corp, online, local
    ├── sandbox/                 # Sandbox MG
    └── decommissioned/          # Decommissioned MG
```

Folder names under `live/` are management group IDs. The tree mirrors the CAF
hierarchy: management group, then a subscription folder, then a region folder,
then units.

A management group folder with no `terragrunt.hcl` beneath it is a placeholder.
It documents the shape of the estate before the resources exist, costs nothing
at plan time, and is filled in when the tenant needs it. Follow
[Scenarios](https://docs.nrit.cloud/scenarios/), and
keep the folder's README accurate afterwards.

## Core concepts

**Unit.** A folder containing `terragrunt.hcl`. It is one Terraform root with its
own state. A folder without `terragrunt.hcl` is invisible to discovery. The
engine's word for a unit is "project", and the label is the path, for example
`live/platform/connectivity/westeurope/caf-connectivity-hub`.

Never add a `terragrunt.stack.hcl` here. A stack leaf has no `terragrunt.hcl`,
so discovery skips it entirely: the PR plans nothing, every gate passes with
nothing to gate, and it can merge green having deployed nothing.

**The root contract.** Every unit does
`include "root" { path = find_in_parent_folders("root.hcl"), expose = true }`.
`live/root.hcl` then generates three files into the unit at run time:

| Generated file | Holds |
| --- | --- |
| `backend.tf` | The azurerm backend. Entra ID auth, no account keys. State key is the path |
| `providers.tf` | Default `azurerm` + `azapi` + `azuread`. `azurerm` and `azapi` are pinned to the unit's subscription and tenant, `azuread` to its tenant |
| `context.tf` | `local.context`, the hierarchy values |

`local.context` is the only supported way to read hierarchy values in `main.tf`.
Every repository has `tenant_id`, `tenant_root_id`, `subscription_id`,
`location`, `location_short` and `environment`. Other keys differ between
repositories: read the `context` block of this repository's own
`live/root.hcl` for them, and use only the names it lists. Where `root.hcl`
reads `live/customer.hcl` and the file is missing (the unstamped template), the
customer values are placeholders, and the landing-zones precondition rejects
the all-zero `tenant_root_id`.

**The hierarchy files.** `tenant.hcl` sits at `live/`, and `subscription.hcl`,
`env.hcl` and `region.hcl` sit at the level they describe. `env.hcl` holds
`environment` and sits in `_foundation/`, in each platform subscription folder,
and in each landing zone folder. A landing zone that hosts more than one
environment in one subscription adds a folder per environment, each with its
own `env.hcl`. `region.hcl` holds only `location` and `location_short`.
`subscription.hcl` holds `subscription_id` and any other value `root.hcl` reads
from it. A repository the bootstrap created also has `live/customer.hcl`: the
bootstrap writes it once with the root management group, the foundation region
and the AMBA inbox, and the repository owns it after that. Edit it there, never in
`root.hcl`; `tenant_root_id` in it is a migration, not an edit, once applied. `find_in_parent_folders` only walks
ancestors, so every unit must have all four above it. A region-agnostic unit
still needs a `region.hcl`, which is why `_global/` folders carry one.

**Offline by design.** Every coordinate is a literal or falls back to a
placeholder through `get_env`, so the tree generates with no Azure access. Validating offline takes
one more step, because Terragrunt auto-initializes before it validates: a plain
`terragrunt validate` inits the real azurerm backend and fails to authorize
against the placeholder tenant. Run `init -backend=false` first, then validate
with auto-init disabled. The Commands section has the exact pair.

## Making a change

1. Branch from `main`. Use a `feat/`, `fix/`, `chore/`, or `docs/` prefix.
2. Edit units. Run the local checks below.
3. Update `CHANGELOG.md` under `## [Unreleased]`. CI warns, without failing, when
   a PR changes code and not the changelog. Skip it only for changes invisible to
   an operator.
4. Open a PR. Fill in `.github/pull_request_template.md` honestly, especially the
   list of impacted units and any pin that moved.
5. The engine plans every impacted unit automatically and posts a report comment.
   `include_dependents: true` in `projects.yml` means dependents are planned too.
6. Read the whole plan. Every delete and every replace. Read the gate panel.
7. Satisfy whatever review this repository requires, then comment `tfpr apply`. Units
   apply in dependency order. A failed unit skips its dependents rather than
   applying them against stale outputs.
8. Merge once `tfpr / merge-gate` is green.

Comment commands are `tfpr plan`, `tfpr apply`, `tfpr unlock`, and `tfpr help`, with
`-p <label>` to select one unit. The
[command reference](https://docs.nrit.cloud/reference/commands/) has every flag.
The engine adds a 👀 reaction when it accepts your comment and 😕
when it refuses it; the outcome is in the report comment, the per-unit checks,
and the merge gate, not in further reactions.

The first PR to plan a unit holds a cross-PR lock on it until that PR merges or
closes. Another PR touching the same unit gets a report that names the owning PR.
That is expected behavior, not a bug. `tfpr unlock` on the owning PR
force-releases.

**Approvals.** `tfpr apply` is gated on this repository's required reviews, read from
GitHub's review decision. A repository that deliberately requires no approvals
opts back in with the `TFPR_ALLOW_UNREVIEWED_APPLY` variable, which the
bootstrap sets from the approval settings; that is only appropriate for a
single-writer repository, where the plan review is the gate. Check the
repository's ruleset and that variable to know which applies here, and never set
it to work around a review that is failing.

**License.** `tfpr apply` also needs the `TFPR_LICENSE` and `TFPR_ENTITLEMENT`
repository variables, which the bootstrap onboarding script sets. Without them
plan, drift, and `tfpr unlock` still work and `tfpr apply` is refused. Never edit either
value by hand. See [License](https://docs.nrit.cloud/reference/license/).

If this repository is itself a GitHub template, the engine skips it: its own pull
requests run no plans, and review is by eye.

Expect a first foundation apply to take sixty to ninety minutes, because of
policy propagation.

## Authoring rules for units

**Shape.** A unit is `terragrunt.hcl` plus `main.tf`, with the committed
`.terraform.lock.hcl` next to them, and nothing else, unless a Terragrunt
`dependency` forces an `outputs.tf` on the producer and a `variables.tf` on the
consumer. Do not add `variables.tf`, `outputs.tf`,
`versions.tf`, `providers.tf`, or `backend.tf` speculatively. The last two are
generated and gitignored.

**`terragrunt.hcl` carries the comment header.** Every unit starts with a short
block saying what the unit owns, which providers it needs, and why it has its own
state. Match that style.

**Overriding providers.** A unit that needs a provider set other than
`azurerm` + `azapi` + `azuread` declares its own `generate "provider"` and must
set `merge_strategy = "deep"` on its include. Without the deep merge, two
same-named generate blocks are a hard error and nothing is generated.
`_foundation/landing-zones` and `_foundation/amba` are the worked examples.

**Modules.** Source public Azure Verified Modules from the registry, with an
explicit exact `version`. No `~>` on a module version, no git sources, no local
module directories. Set `enable_telemetry = false`. There is no private module
source: every unit sources a public module directly, and the only custom content
is the vendored policy library in `live/_foundation/landing-zones/lib/`. A unit
may carry a `lib/` folder only when it vendors such a library, loaded through a
`custom_url` library reference, with a `README.md` saying where it came from,
what changed and how to go back to the upstream ref. No scripts in it.

`Azure/naming/azurerm` is the one registry module here that is not an Azure
Verified Module. It is allowed, under Naming below, for a generated name. The
exact `version` rule still applies; `enable_telemetry` does not, because the
module has no such variable.

Where no AVM module exists, a plain resource is fine, with one exception:
manage Event Grid event subscriptions with `azapi_resource`, not the
`azurerm` resources. The `azurerm` ones read a subscription back through the
`getFullUrl` action, which the read-only plan identity cannot call, so every
plan after the first apply fails with 403. azapi reads with a plain GET.

**Naming.** Follow the Cloud Adoption Framework component order, with the type
abbreviation from the CAF
[abbreviation list](https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/resource-abbreviations)
(`afw`, `log`, `id`, `rsv`, `rt`; not the `Azure/naming` module's `fw`, `uai`
and `route`). Whether the name carries an environment depends on where the
unit sits in the tree.

```text
Platform, under _foundation/ and platform/
  <type abbreviation>-<purpose>-<region>[-<instance>]
  "${abbrev}-${purpose}-${local.context.location_short}"

Landing zones, under landingzones/
  <type abbreviation>-<purpose>-<environment>-<region>[-<instance>]
  "${abbrev}-${purpose}-${local.context.environment}-${local.context.location_short}"
```

| Unit lives under | Name | Why |
| --- | --- | --- |
| `_foundation/` | `rg-management-weu`, `log-management-weu`, `id-management-ama-weu`, `dcr-change-tracking-weu`, `rg-amba-weu` | Tenant singletons. One hierarchy, one workspace, one AMBA deployment, serving every environment in the tenant |
| `platform/` | `rg-hub-weu`, `vnet-hub-weu` | Platform shared services. The hub carries traffic for prod, dev, and sandbox spokes alike |
| `landingzones/` | `rg-corp-network-prod-weu`, `vnet-corp-prod-weu`, `snet-workload-prod-weu`, `nsg-corp-workload-prod-weu` | A landing zone belongs to exactly one environment |

A repository stamped before 2026-10-15 names the workspace and the AMA identity
`law-` and `uami-`. Keep those names there: renaming replaces the resources.

The rule behind the split: environment is a property of the workload, not of the
platform. There will never be a non-production management workspace, so
`log-management-prod-weu` would imply a sibling that cannot exist. CAF names its
shared resources the same way, for example `vnet-shared-eastus2-001`.

The instance suffix (`001`) is optional everywhere: add it when a second resource
of the same type, purpose, and region is plausible, and leave it off otherwise.
Decide it once, at creation. Azure resource names cannot be changed, so a
resource that starts without a number can never gain one. For the same reason,
**never rename an existing resource to match a newer convention**: renaming a
resource group destroys and recreates it and everything inside it. Expect a
mature tenant to be mixed, and leave the old names alone.

Never hardcode a region or an environment in a unit. Both come from
`local.context`, which `region.hcl` and `env.hcl` feed. `Azure/naming/azurerm` is available
where a generated name is acceptable.

Two length exceptions to know, and they are not the same exception. Storage
accounts take no hyphens and cap at 24 characters, so they compress to
`st<purpose><env><loc><instance>`. Key vaults cap at 24 characters too but do
allow hyphens, so they keep the normal component order,
`kv-<purpose>-<env>-<loc>-<suffix>`. Vault names are unique across all of Azure,
not only in your tenant, so a plain name can already be taken: add a short
suffix, or use the `name_unique` output of `Azure/naming/azurerm`. Watch the
length, start with a letter, and use no consecutive hyphens. Resource types with a tight
limit need checking against
[the naming rules](https://learn.microsoft.com/azure/azure-resource-manager/management/resource-name-rules)
before you commit to a long purpose. Everything the foundation creates today
sits at roughly half its limit.

**Subscription names.** Good practice, not a requirement, and nothing enforces
it. A landing zone subscription reads `<archetype>-<purpose>-<environment>`, for
example `corp-demo-dev`: the archetype is the management group it sits under, the
purpose is what the subscription is for, and the environment uses the same
vocabulary as `env.hcl` (`prod`, `staging`, `dev`). Platform subscriptions
stay singular, `connectivity`, `management`, `identity`, `security`, for the same
reason platform resources carry no environment: there is only ever one of each.

A subscription display name, unlike a resource name, can be changed in place and
nothing is destroyed. The AVM sub-vending module does it through
`subscription_update_existing` and `subscription_display_name`, so it is a
reviewed plan rather than a portal edit. Rename when the subscription's purpose
actually changes, not to chase this convention, and expect an established tenant
to be mixed. Keep the folder under `live/` matching the subscription name, but
that folder is the state key, so read the runbook before moving one.

Reference:
[Define your naming convention](https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/resource-naming)
and
[resource abbreviations](https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/resource-abbreviations).

**Tags.** The tag set belongs to the owner of this repository. To find it, read
in this order:

1. The `generate "context"` block in `live/root.hcl`, for the tag values the
   tree supplies.
2. The tag policy, if there is one, under `live/_foundation/landing-zones/` or
   in `policy/*.rego`, for required tags, allowed values and inherited tags.
3. The tags of a unit in the same subscription, or of the nearest one if there
   is none. Pick a unit that tags its own resource group, not `amba`. Copy its
   tag block, change the values that describe that unit or its subscription,
   and add any tag the policy requires.

The customer template ships with a
[recommended set](https://docs.nrit.cloud/anatomy/policy-library/), which the
owner of the repository can change or remove.

When an inherit policy is active, tag a virtual network as well as its resource
group, or it drifts on every plan.

Keep the AMBA resource group tags equal to the `amba_alz_resource_group_tags`
policy default value, or Terraform and AMBA remediation overwrite each other on
every cycle. `_foundation/amba/main.tf` feeds both from one local.

**Sharing values between units.** Take the first option that fits, in this order:

1. Convention. Derive the same name in both units. Comment the coupling on both
   sides.
2. A `data` source lookup by known name.
3. Key Vault, for anything secret. Read it with an `ephemeral
   "azurerm_key_vault_secret"` into a write-only `*_wo` argument, or use a
   service-side Key Vault reference. A plain `data "azurerm_key_vault_secret"`
   writes the secret into state.
4. A Terragrunt `dependency` block, only for a computed value with no stable
   name. It costs an output on the producer, a variable on the consumer, and it
   writes the value into the consumer's state.

Use `dependencies` (plural, paths only) when you need ordering and no value. Use
`dependency` (singular) only for data. Never pass a secret through a `dependency`
output: it lands in two state files. Any `dependency` with `mock_outputs` must
also set `mock_outputs_allowed_terraform_commands = ["validate", "plan"]`.

**Plan-time known values.** The `alz` provider reads data sources at plan time and
cannot accept unknown values. That is why `_foundation/landing-zones` computes
policy default value IDs from names instead of reading resource attributes. Keep
it that way.

**Preconditions over silent defaults.** Where an unset environment value would
change what gets deployed rather than fail, add a `lifecycle` precondition with a
message that names the fix. `_foundation/landing-zones/main.tf` guards
`tenant_root_id` this way.

**Azure Policy changes.** Adjust assignments through
`policy_assignments_to_modify` in `live/_foundation/landing-zones/main.tf`. That
file carries commented reference blocks for the common customizations and for the
recommended production hardening. Lift what you need out of them, merging by
management group key. Do not enforce a wave of guardrails in one commit: follow
the enforcement strategy on the docs site, scope the first wave with
`resource_selectors`, validate compliance, then widen.

**Comments.** Only where the reason is not obvious from the code. Comment the
why, not the what. Keep it to one line where you can. The existing longer headers
on `root.hcl` and unit `terragrunt.hcl` files are deliberate exceptions.

## Commands

Safe to run locally:

```sh
mise install                                            # the pinned toolchain
pre-commit install                                      # wire up the hooks, once
pre-commit run --all-files                              # everything the lint job runs; git add new files first, it skips untracked ones
terragrunt hcl fmt                                      # format HCL
terraform fmt -recursive live/                          # format Terraform
cd live && terragrunt find --json --dependencies --dag  # what discovery sees
terragrunt --working-dir live/<unit> init -backend=false
TG_NO_AUTO_INIT=true \
  terragrunt --working-dir live/<unit> validate          # only after the init above
conftest test <plan.json> -p policy/                    # if you have a plan JSON
```

The init and the validate are a pair, in that order. `init -backend=false`
populates the run directory without touching Azure. `TG_NO_AUTO_INIT` then stops
Terragrunt initializing again, which is what would configure the real backend.
Drop the variable and validate fails on authorization instead of on your code.
Skip the init and it fails saying the modules are not installed. That second
error is the honest one: run the init, do not drop the variable.

Never run, in this repository, without an explicit instruction from the user in
the same conversation:

- `terraform apply`, `terragrunt apply`, `run --all apply`, or any `destroy`
- `terraform init` with a real backend, `terraform state`, `import`, `taint`, or
  `force-unlock`
- any `az` command that writes, including policy remediation and role assignment
- `git push --force`, or any push to `main`
- `gh workflow run`, `gh pr merge`, or posting `tfpr apply` on someone's behalf

Reading is fine: `az account show`, `gh pr view`, `gh run view`. Confirm the
active identities first: `az` must be signed in to the tenant this repository
deploys to, and `gh` must be the account that should be acting here.

## Version pins

| What | Pinned in | Rule |
| --- | --- | --- |
| Terraform, Terragrunt | `mise.toml` | The engine auto-detects it. No workflow edit needed |
| The engine | the five caller files in `.github/workflows/` | Every `uses:` ref at the same tag, except during a two-PR bump. The `uses:` ref is the only engine pin |
| AVM modules | each unit's `main.tf` | Exact `version` |
| ALZ and AMBA libraries | `library_references` in the two foundation `terragrunt.hcl` files | `platform/alz` in `landing-zones` only, `platform/amba` in `amba` only. AMBA does not depend on the ALZ library |
| Providers | the `generate "provider"` blocks, then each unit's `.terraform.lock.hcl` | `~>` constraints in the generate block; the lock file is what actually pins |

Provider versions are settled by the committed `.terraform.lock.hcl` in each
unit, not by the `~>` constraints. Terragrunt copies it into the run directory
and back out again, so it is the file that decides what plan and apply use, and
both vendors say to commit it. Without one, every run re-resolves and `tfpr apply`
can run a different provider than the plan you reviewed.

A new unit ships its own lock file, and it must carry the runner platform's
hashes, not only your machine's: the engine's provider cache verifies every
cached package against the lock file on the runner, and a lock file written
on a Mac alone misses the cache on every job. Generate it with both commands:

```sh
terragrunt --working-dir live/<unit> init -backend=false
TG_NO_AUTO_INIT=true terragrunt --working-dir live/<unit> run -- providers lock -platform=darwin_arm64 -platform=linux_amd64
```

To move a provider version, run the `init` with `-upgrade`, then the same
`providers lock` command, and commit the diff as its own PR, unless a module
bump in the same PR needs it. Never delete a lock file to make an error go away.

A repository stamped from the template starts with none, on purpose: a lock file
records the versions resolved when it was written, so shipping pre-generated ones
would start every customer behind by however long the template had been sitting.
Onboarding generates them once, against that customer's own tree. Until then the
invariants check warns on every run.

Engine tags are immutable `vX.Y.Z`. There is no moving `v1` tag, so an upgrade is
always a commit here. Bump the `uses:` ref in all five callers in one commit. A
release that changes the ops caller's inputs takes two PRs: the ops and drift
callers first, then the PR, unlock and review callers, because a dispatched run uses the
ops caller on `main`. The invariants check allows exactly that intermediate
state. The release notes say which kind a release is. The `uses:` ref is the
whole pin: each job installs the engine runtime (the `tfpr` binary and the gate
scripts) from the release that ref names.

Move one pin per PR so the plan diff stays readable. Two exceptions: a grouped
Renovate pull request may move several module versions together, and a module
bump carries the lock file changes its new version needs. After bumping the
`platform/alz` ref, re-sync
`lib/architecture_definitions/*.alz_architecture_definition.json` against the
stock architecture at the new version and keep the repository's own archetypes
on the intermediate root. Nothing automates that. See
`live/_foundation/landing-zones/lib/README.md`.

[Versions](https://docs.nrit.cloud/reference/versions/) is the
version statement for the platform as the template ships it. Do not create a competing version table in
this repository.

## Gates

Checks run at two moments, and they are not interchangeable.

**On commit,** against the source. `.pre-commit-config.yaml` runs formatting,
tflint, checkov, and the repository invariants in
`.github/scripts/check-repo-invariants.sh`.
The invariants catch what the linters cannot: a generated `backend.tf`,
`providers.tf`, or `context.tf` staged by hand (they carry resolved tenant and
subscription ids), Terraform state, plan output, secret files (`.env`, `*.pem`,
`*.key`, a non-example `*.tfvars`), a `terragrunt.stack.hcl`, a directory
holding Terraform but no `terragrunt.hcl`, and engine callers pinned to
different releases. The stack file and the stray Terraform are the silent
failures: discovery skips them, so the PR plans nothing and merges green having
deployed nothing. It also warns, without blocking, about a unit with no
`.terraform.lock.hcl`. The `pre-commit` job in `tfpr-pr.yml` runs the
identical hooks on the files every pull request changes, and a failure there
stops the dispatch, so `--no-verify` buys nothing.

Checkov at this layer sees only the module calls, not what the Azure Verified
Modules expand to. `CKV_TF_1` is skipped in `.checkov.yaml`: registry sources
cannot carry a commit hash, and the exact `version` on every module call is what
`CKV_TF_2` checks instead. The scan that matters is the plan-time one below.

**On plan,** against the generated plan. Five checks run as `post_plan` hooks
on every plan and every drift plan, where the modules are expanded. They
are configured in `projects.yml` and their scripts live in the engine, resolved
through `$TFPR_ENGINE_DIR`. The engine reads hooks and `extra_env` from
`projects.yml` on `main`, so a PR that changes a hook does not run the change;
the next PR does.

| Gate | Tool | Config | Default |
| --- | --- | --- | --- |
| Policy | conftest | `policy/*.rego` | None active until you add one |
| Security | conftest, Azure/policy-library-avm `avmsec` (`avm-policy-gate.sh avmsec`) | `on_failure: warn`; high-severity rules only | Advisory |
| Reliability | conftest, Azure/policy-library-avm APRL (`avm-policy-gate.sh aprl`) | `on_failure: warn`; every rule | Advisory |
| Security | checkov | `on_failure: warn` in `projects.yml` | Advisory |
| Cost | infracost | engine script, needs the `INFRACOST_API_KEY` secret, the key under `extra_env`, and `infracost` in `TFPR_EXTRA_TOOLS` | Informational, always exits 0 |

The policy gate ships with nothing active. `policy/tags.rego.example` is a
starter, not a running rule: the gate globs `policy/*.rego`, and that name does
not match, so it reports "no policies found" and passes. Drop the `.example`
suffix to turn it on, after reading what it denies.

The AVM modules create many resources as `azapi_resource`, which checkov does
not check, so on an AVM plan the checkov row often reads "nothing checked". The
avmsec and APRL rows cover part of that gap; the library has no Key Vault
rules, so a clean row is not a full review. To skip a library rule, commit a
`.rego` file with an `exception` rule naming it under
`avm-policy-exceptions/avmsec/` or `avm-policy-exceptions/aprl/`, with the
reason in a comment, and only when the finding is a deliberate choice. Never
write custom Rego to replace or extend the library.

To enforce policy, add a `deny` rule. To enforce security, drop
`on_failure: warn` from the checkov hook. Do that deliberately, after triaging the report-only
findings, never as a side effect of another change.

A rule that matches no resource is the failure mode to watch for. It reports a
clean gate, which looks exactly like a rule that passed. Azure Verified Modules
increasingly declare `azapi_resource` rather than an `azurerm_*` type, so match
both shapes and test a new rule against a plan you know should fail it.

## Security and data handling

- No secrets in the tree. Not in `.tf`, not in `.hcl`, not in tfvars. Secrets are
  GitHub repository secrets, or Key Vault read with an `ephemeral` resource into
  a write-only `*_wo` argument so the value never reaches state.
- Subscription IDs, tenant IDs, and management group IDs are committed on
  purpose. They are identifiers, not credentials. Do not "fix" them.
- Never commit state, plan files, `.terraform/`, `.terragrunt-cache/`, or the
  generated `backend.tf`, `providers.tf`, `context.tf`. `.gitignore` covers the
  caches and the generated files. The repository invariants hook fails a commit
  that tracks state, plan output (`*.tfplan`, `tfplan`, `*.plan`, `plan.out`,
  `plan.json`), `.env`, `*.pem`, `*.key`, or a non-example `*.tfvars`.
- Authentication is Entra workload identity OIDC through the `plan` and `apply`
  GitHub environments. Do not add a client secret or a storage account key
  anywhere, and do not change the environment names: the federated credential
  subjects embed them.
- infracost sends region and SKU to a hosted pricing API. That is an accepted,
  documented trade-off. Do not add any other tool that sends repository content
  off-platform.
- Do not name other tenants or customers in this repository.

## Definition of done

- [ ] `pre-commit run --all-files` clean (formatting, tflint, checkov, invariants)
- [ ] `init -backend=false` then the offline `validate` pass for every changed unit without a `dependency` block
- [ ] A new unit ships its `.terraform.lock.hcl` with the runner platform's hashes, generated by the two commands under Version pins
- [ ] Only `terragrunt.hcl`, `main.tf`, and `.terraform.lock.hcl` added, unless a `dependency` required more or the unit vendors a library under `lib/`
- [ ] Every module version is exact, and `enable_telemetry = false`
- [ ] No hardcoded region, and names derive from `local.context`
- [ ] Ordering expressed with `dependencies`, data crossing justified per the list above
- [ ] A filled-in placeholder folder has its README updated to match
- [ ] `CHANGELOG.md` updated under `[Unreleased]`
- [ ] PR template filled in, impacted units listed, pins declared
- [ ] Plan read in full, including deletes and replaces, and the gate panel read
- [ ] `tfpr / merge-gate` green before merge

## Why this shape (CAF and WAF)

- **Operational Excellence**: one management group hierarchy, one policy set, one
  workspace. Every change is a reviewed pull request with a plan attached.
- **Reliability**: one unit is one state, so blast radius stays small. Adding a
  region touches connectivity and workloads, never the governance layer.
- **Security**: OIDC workload identity, no long-lived cloud secret, Entra ID auth
  to state, secrets in Key Vault rather than state or plan output.
- **Cost Optimization**: a single central Log Analytics workspace, and a cost
  estimate on every plan.

## External references

- [Azure Verified Modules](https://azure.github.io/Azure-Verified-Modules/)
- [Terraform Registry, AVM modules](https://registry.terraform.io/namespaces/Azure)
- [Azure Landing Zones Terraform accelerator](https://azure.github.io/Azure-Landing-Zones/accelerator/)
- [ALZ Library](https://azure.github.io/Azure-Landing-Zones-Library/)
- [Azure Monitor Baseline Alerts](https://azure.github.io/azure-monitor-baseline-alerts/)
- [Cloud Adoption Framework](https://learn.microsoft.com/azure/cloud-adoption-framework/)
- [Well-Architected Framework](https://learn.microsoft.com/azure/well-architected/)
- [Azure Policy](https://learn.microsoft.com/azure/governance/policy/overview)
- [Terragrunt documentation](https://docs.terragrunt.com/)
- [Terraform language](https://developer.hashicorp.com/terraform/language)
- [HashiCorp Terraform style guide](https://developer.hashicorp.com/terraform/language/style)
- [conftest](https://www.conftest.dev/) and [Rego](https://www.openpolicyagent.org/docs/policy-language)
- [checkov](https://www.checkov.io/) and [infracost](https://www.infracost.io/docs/)
- [mise](https://mise.jdx.dev/)
