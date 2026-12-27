# Changelog

Changes to this repository: version bumps (AVM modules, the ALZ and AMBA
library refs, the engine caller pins), new units, and new workloads.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `policy-remediation` workflow: after a merge to `main` that changes
  `live/_foundation/landing-zones/`, and on manual dispatch, it scans every
  subscription under the root management group and starts remediation tasks
  for the diagnostic settings policy (`Deploy-Diag-LogsCat`), so resources
  that existed before the assignment get their diagnostic settings. It reads
  the root management group from the landing-zones architecture definition,
  runs with the apply identity, and skips template repositories and branches
  other than the default branch. The script is
  `.github/scripts/policy-remediation.sh`.

- Markdown lint: a pinned `markdownlint-cli2` pre-commit hook, configured in
  `.markdownlint-cli2.jsonc`, so the pre-commit job in `tfpr-pr.yml` runs it
  on every pull request. Line length (MD013) and inline HTML (MD033) are off,
  and repeated headings (MD024) only fail between siblings, such as
  `### Added` in each changelog section. `mise.toml` now pins `node`, which
  runs the hook. The existing findings are fixed: code fence languages in
  `AGENTS.md`, bare links in `SECURITY.md`, and a top-level heading in the
  pull request template.

- Azure/policy-library-avm `v1.0.0` as two report-only conftest rows:
  "Security scan (avmsec)" (high-severity rules only) and "Reliability check
  (APRL)" (every rule), through tfpr's `avm-policy-gate.sh`, which fetches
  the pinned release and checks its SHA256, as AVM's own module CI does. They
  check azapi resources, which checkov does not inspect. The library has no
  Key Vault rules. Rule exemptions go under
  `avm-policy-exceptions/<avmsec|aprl>/`.

- Renovate now tracks the Terraform registry modules in `live/`: every module
  bump arrives in one grouped pull request. A provider version outside its
  range in `root.hcl` or a unit override is listed on the dependency dashboard,
  with no pull request until it is approved there. Renovate only scans `live/`
  and `.github/`, so `examples/` is not tracked. Lock files stay manual.

### Changed

- The `tfpr-azure-terraform` skill taken from the platform skills bundle
  v2.1.2. Existing customer repositories can take the same files; none of
  them changes a plan.
  The command that lists the `subscription.hcl` files reading `get_env` now
  skips `#` comments, so a file copied from the skill's template, whose
  comment names `get_env`, is no longer listed by mistake. The template's
  comment now names the hierarchy page through the skill, since
  `references/hierarchy.md` does not resolve from a `live/` folder.
  The list is unchanged here: only `_foundation/`.

- `AGENTS.md` and the `tfpr-azure-terraform` skill taken from the platform
  skills bundle v2.1.1. Existing customer repositories can take the same
  files; none of them changes a plan.
  `AGENTS.md` now lists only the `local.context` keys every repository has
  (`tenant_id`, `tenant_root_id`, `subscription_id`, `location`,
  `location_short` and `environment`) and sends the reader to this
  repository's own `live/root.hcl` for any other key. It no longer names
  `amba_action_group_email` as a shared key. The skill says a
  `subscription.hcl` reads its id with `get_env` when its folder deploys into
  the management subscription, and gives the command that finds those files.

- `AGENTS.md`, the repository invariants check and the `tfpr-azure-terraform`
  skill taken from the platform skills bundle v2.1.0. Existing customer
  repositories can take the same files; none of them changes a plan.
  `AGENTS.md` no longer says `live/customer.hcl` holds the business unit:
  `subscription.hcl` holds it and any other value `root.hcl` reads from it.
  For tags it now points to `root.hcl`, the tag policy and a nearby unit
  instead of listing tag names, key vault names get a suffix because they are
  unique across Azure, and a grouped Renovate pull request or a module bump
  may move more than one pin. The skill gains pages on choosing and upgrading
  modules and on reading a plan, and carries no version numbers to copy.
  `references/config-blocks.md`, `references/functions.md`,
  `references/other-shapes.md` and `templates/root.hcl` are gone: their useful
  content moved into the other pages, and an agent reads this repository's own
  `live/root.hcl`. The invariants check fails on an engine caller line it
  cannot read instead of skipping it, and once either engine caller group
  (the ops and drift workflows, or the PR, unlock and review dispatch
  callers) is present, the other must be too.

- tfpr v12.10.0 to v12.11.0 in all five callers. The policy gate now warns
  when policy files exist but conftest evaluates no rule, for example a wrong
  namespace or no `deny` or `warn` rules, instead of passing quietly. With no
  policy files it still skips. The Infracost comment
  shows how much of the plan was priced. Installing the engine retries a
  refused or hanging connection instead of failing the run. No caller change
  besides the pin.
- Tags are set where they are true. `businessunit` (who owns it) and
  `costcenter` (who pays) come from `business_unit` and `cost_center` in each
  `subscription.hcl`, through `local.context`. Both are required: a unit below a
  file without one of them fails to plan. `business_unit` in
  `live/customer.hcl` is ignored and can be removed. The three landing zone
  examples set both tags on the subscription, and no longer `env`.
  `_foundation/management-resources` and the hub unit in the three connectivity
  examples set them on theirs, with one small resource that can be deleted on
  its own (`azapi_update_resource.subscription_tags`). It sets
  `ignore_missing_property = false`, so a tag of these two that someone deletes
  by hand shows in the plan and the drift check, and the next apply puts it
  back. Other tags on the subscription do not show. The vending module has no
  such setting, so a tag deleted on a landing zone subscription does not show.
  The `Enforce-Tag-Governance` policy set inherits `env` from the resource
  group instead of the subscription, and `env` is now a mandatory resource group tag;
  every effect stays `Audit`. `policy/tags.rego.example` follows the same split.
  An existing repository has to:
  - Add `business_unit` and `cost_center` to every `subscription.hcl` under
    `live/` in the same pull request as the new `root.hcl`. Every unit below a
    file without them fails to plan.
  - Replace the fixed `costcenter` value in each unit with
    `local.context.cost_center`. The first plan then updates both tags in place,
    on the foundation and on every unit that reads them. The AMBA resource group
    carries the foundation's two values in every subscription.
  - Make sure every resource group sets `env` before `rgMandatoryTagsEffect`
    goes to `Deny`, or before taking the new rules into an active
    `policy/tags.rego`, which then denies a group without it. If
    `rgMandatoryTags` is overridden, add `env` there.
  - Check the current tags on every subscription first. A tag with the same name
    is overwritten, and the others stay. If a tag exists under another casing,
    such as `BusinessUnit`, rename it to lower case in Azure first. Until then
    the plan shows the lower case tag as missing.
  - Then copy `azapi_update_resource.subscription_tags` into the
    `management-resources` unit and the connectivity hub unit, and set
    `subscription_tags` in each `lz-vending` unit. From then on the policy adds
    both tags to a resource that lacks them when it is created or updated, so
    set them in code on resources that Terraform manages, also from another
    repository, or the next plan there wants to remove them.
  - Remove an `env` tag from a subscription by hand if it is not wanted:
    dropping it from the code leaves it in Azure. Resources that already
    inherited `env` from the subscription keep that value, so correct the ones
    that are wrong.

- `_foundation/amba`: the AMBA pattern module (`avm-ptn-monitoring-amba-alz`)
  moves from 0.4.0 to 0.5.0. None of the inputs the unit sets changes. On an
  existing repository the first plan moves one resource in state, the AMBA
  resource group (`azapi_resource.this` to `azapi_resource.this[0]`), and
  changes nothing in Azure. Take the engine bump to v12.9.4 or later first:
  older versions skip a plan that only moves addresses. The module now needs
  `azurerm` 4.60 or later, so refresh the unit's lock file if it holds an
  older version.

- `projects.yml`: the infracost cost estimate is shown in euros, converted
  from infracost's USD prices. `INFRACOST_CURRENCY=EUR` sits on the hook's own
  run line, because hooks get an allow-listed environment and a repository
  variable of that name never reaches them. For another currency, change `EUR`
  there to any uppercase ISO 4217 code infracost supports. The engine reads
  hooks from the default branch, so an existing repository sees euros on the
  first plan after the change merges.

- `_foundation/landing-zones`: the ALZ library moves from `platform/alz`
  2026.10.0 to 2026.11.0, and `avm-ptn-alz` from 0.23.0 to 0.24.0 in
  `landing-zones` and `amba`. The `alz` provider constraint `~> 0.22` now
  resolves to 0.22.2, which grants policy identities only the roles their
  DeployIfNotExists and Modify policies need. On an existing tenant the
  first plan replaces `Deploy-Diag-LogsCat` and both `Enforce-GR-Automation0`
  assignments, creates `Enforce-Guardrails-Automation_20260910`, adds
  Windows VM hotpatch to the Compute guardrails (still `DoNotEnforce`), and
  trims the `Deploy-MCSB2-Monitoring` identity from seven broad roles at the
  intermediate root to the two Cognitive Services roles it uses.
  `Deploy-Diag-LogsCat` now uses the `allLogs` category group instead of
  `audit`: expect more Log Analytics ingestion where Front Door, Container
  Apps or other busy resources are in scope. Override it back to the audit
  initiative in `policy_assignments_to_modify` if the volume does not fit the
  budget.
- AVM module in the `vwan-firewall` example: virtual WAN connectivity 0.18.0
  to 0.18.2. No input changes: 0.18.1 adds static routes on hub connections,
  0.18.2 fixes a firewall replacement trigger and adds an optional `location`
  input, which the example does not set. Not planned or applied anywhere: no
  running environment uses this example.
- AVM modules: ALZ pattern 0.22.0 to 0.23.0 in `_foundation/amba` and
  `_foundation/landing-zones` (Renovate), and hub and spoke connectivity
  0.18.1 to 0.18.2 in the two hub examples under `examples/connectivity/`.
  The hub module 0.18.2 has a new required `location` input that its release
  notes do not mention; the examples pass `local.context.location`. On the
  reference repository the ALZ pattern bump planned an in-place metadata
  update of every policy definition and policy set definition, with no change
  to a rule, and the next plan was clean. An existing repository that takes
  hub and spoke 0.18.2 needs the same `location` line.
- AVM modules in `examples/`: Resource Group 0.4.0 to 0.5.0 and Storage Account
  0.10.0 to 0.11.0.
- tfpr v12.9.4 to v12.10.0 in all five callers (v12.9.5 included). The
  scheduled drift run now fails when a unit's plan errors or a selected unit
  produces no result; drift alone stays green, and each failure is an error
  annotation naming the unit. Install tokens in GitHub's longer, punctuated
  form are fully redacted in logs, and the engine builds with Go 1.26.12.
  No caller change besides the pin.
- tfpr v12.9.3 to v12.9.4 in all five callers: a plan whose only change is
  a moved address now applies instead of being skipped as "no changes", so a
  module bump that moves a resource reaches state and does not show up as
  drift the next day. Report headlines and check titles count moves
  ("1 to move", "1 moved"). No caller change besides the pin.
- tfpr v12.9.2 to v12.9.3 in all five callers: plan, apply and drift jobs
  only restore the provider cache. When the lock files changed, a separate
  `provider-cache` job in the ops run saves a fresh cache from the lock files;
  the merge gate no longer waits for that save. No caller change besides the
  pin.
- tfpr v12.9.0 to v12.9.2 in all five callers. The PR caller `tfpr-pr.yml`
  now dispatches the ops run as the last step of the `pre-commit` job. The
  separate `dispatch` job waited for its own runner on every push, about 10
  seconds. A pull request shows one caller row, `tfpr / pre-commit`. The
  `actions: write` permission moved from the dispatch job to the workflow,
  and the template guard from the dispatch job to the dispatch step.
  Copy the new `tfpr-pr.yml` when you bump; the old two-job file keeps
  working and shows a caller drift note.
- tfpr v12.8.1 to v12.9.0 in all five callers: `tfpr apply` applies units with
  no dependency between them side by side, two at once. The optional
  repository variable `TFPR_APPLY_PARALLELISM` changes the cap; `1` applies
  one unit at a time. No caller change besides the pin.
- tfpr v12.8.0 to v12.8.1 in all five callers: `resolve` starts with the run
  and waits for `discover` only where it reads the selection, the `floor` job
  is gone (its steps run inside `resolve`), the checkov gate reads only the
  unit's own files, and the tool setup no longer starts checkov to print its
  version. No caller change besides the pin.
- tfpr v12.5.3 to v12.8.0 in all five callers. v12.6.0 lets the conftest gate
  test every rego namespace (`CONFTEST_ALL_NAMESPACES=1`) and find policies in
  subdirectories, and builds the runtime with Go 1.26.11 for a `net/http`
  security fix. v12.7.0 groups policy findings by resource, words a warn
  hook's report as report-only without the command block, reports how many
  changed resources checkov checked, and logs conftest's summary and each
  failed hook's exit code. v12.8.0 ships `avm-policy-gate.sh`.
- tfpr v12.5.2 to v12.5.3 in all five callers: runtime downloads and GitHub
  reads retry for about 50 seconds, so a short GitHub 5xx no
  longer stops a run or leaves its check rows in progress.
- tfpr v12.5.0 to v12.5.2 in all five callers. v12.5.1 refuses an apply whose
  only approval a ruleset dismissed after a later push, names the forget action
  in the check row, and no longer fails a run when another run already released
  a lock; v12.5.2 makes a `tfpr unlock` comment release the locks again.
- tfpr v12.4.0 to v12.5.0 in all five callers. v12.4.1 stops a deleted shared
  `.hcl` that no unit reads from blocking a folder move; v12.5.0 warns when a
  caller drifts from the canonical example.
- tfpr v12.3.1 to v12.4.0 in all five callers: a pull request that deletes a
  unit folder plans the unit's destroy from the default branch.
  `tfpr apply -p <unit>` destroys it, merging without applying keeps it; a
  plain `tfpr apply` never destroys a removed unit.
- tfpr v12.3.0 to v12.3.1 in all five callers: report headings count imports
  (`1 to import, 0 to add, ...`), and the removed-unit comment and merge-gate
  title say the pull request destroys nothing instead of claiming resources
  keep running.
- `management-resources`: `Azure/avm-ptn-alz-management/azurerm` 0.9.0 to 0.10.0,
  matching the reference environment. 0.10.0 raises the azapi minimum to
  `~> 2.12`, which `root.hcl` already requires; telemetry stays off, so its
  new deployment permission does not apply. No other input or output change.
- `examples/connectivity/hub-spoke-minimal` and `hub-spoke-firewall`:
  `Azure/avm-ptn-alz-connectivity-hub-and-spoke-vnet/azurerm` 0.17.7 to 0.18.1,
  matching the reference environment. 0.18.0 stops imported subnets and peerings
  from dropping out of plans. 0.18.1 adds private-only Bastion; both examples
  keep Bastion off, so its state migration does not apply.
- checkov 3.3.8 to 3.4.0 in `mise.toml`, matching the runner image 2.1.0. No
  caller or unit change.
- The engine callers move to tfpr v12.3.0. Each release now carries an SPDX
  software bill of materials for the tfpr binaries, `tfpr.spdx.json`, with a
  keyless signature in `tfpr.spdx.json.bundle`. No caller change.
- The engine callers move to tfpr v12.2.0. Releases now also trust the
  license portal's standby signing key, so a later rotation of the license
  signing key needs no engine bump. No caller change.
- The engine callers move to tfpr v12.1.1. Plan reports, drift issues and the
  job log now redact credential-like values that Terraform does not mark
  sensitive (connection strings, instrumentation and access keys, secrets,
  passwords, tokens, SAS), and the public entrypoint ships a security policy.
  No caller change.

### Fixed

- `.github/renovate.json`: the note in Renovate's module pull requests now gives
  the two commands that refresh a unit's lock file. The old command started the
  backend and left the lock file unchanged.

- `policy/tags.rego.example`: a replaced resource group that misses a mandatory
  tag, or carries a value outside the allowed set, is now denied. The policy
  skipped every resource with a `delete` action, and a replace has one. A plain
  destroy still passes. The inherited-tag warnings now cover a replace too. A
  repository that already activated the policy needs the same one-line change.
