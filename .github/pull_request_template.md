# Change

## What and why

<!-- What does this change deploy or modify, and why? -->

## Scope

<!-- A unit is a folder with a terragrunt.hcl. List every unit this PR touches. -->

- Units impacted:
- Subscription / landing zone:
- Version pins moved (AVM `version` in `main.tf`, policy library `ref`, engine pins):
  <!-- Write "none" if no pin moved. Engine pins are the uses: refs in the
       five caller workflows: tfpr-pr.yml, tfpr-unlock.yml,
       tfpr-review.yml, tfpr.yml, and drift.yml. All must match. -->

## Checklist

- [ ] Plan comment reviewed for every impacted unit, including deletes and replaces
- [ ] Policy, security, and cost gate output reviewed
- [ ] If an engine pin moved, every pin in the five caller workflows matches
- [ ] Affected `customer.hcl` / `env.hcl` / `subscription.hcl` / `region.hcl` values confirmed
- [ ] Reviewer from the required approver group requested (and the code owner,
      if `.github/` or `projects.yml` changed)
- [ ] `tfpr apply` run after approval and the apply succeeded
- [ ] `tfpr / merge-gate` is green
