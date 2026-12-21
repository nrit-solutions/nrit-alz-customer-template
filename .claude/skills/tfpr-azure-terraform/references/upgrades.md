# Upgrading a module

How to move an AVM pin and how to take over a Renovate pull request. The steps
for the engine, the toolchain and the policy libraries are in
[Upgrades](https://docs.nrit.cloud/reference/upgrades/). One module moves per
pull request, except in a grouped Renovate one.

## Contents

- [Read every release in between](#read-every-release-in-between)
- [Move the pin](#move-the-pin)
- [When the module needs a newer provider](#when-the-module-needs-a-newer-provider)
- [State moves](#state-moves)
- [Take over a Renovate pull request](#take-over-a-renovate-pull-request)

## Read every release in between

A 0.x minor can break, and each release lists only its own changes. Read the
notes of every version after the current one, up to the target:

```sh
FROM=<current> TO=<target> gh api --paginate repos/Azure/terraform-<provider>-<module>/releases --jq '
  def v: [scan("[0-9]+") | tonumber];
  .[] | select((.tag_name | v) > (env.FROM | v) and (.tag_name | v) <= (env.TO | v))
  | "## \(.tag_name)\n\(.body)\n"'
```

Look for breaking changes, renamed or new required inputs, moved resources, and
a raised provider or Terraform minimum. Notes can miss an input, so compare the
two versions too:

```sh
inputs() {
  curl -fsS "https://registry.terraform.io/v1/modules/Azure/<module>/<provider>/$1" |
    jq -S '.root.inputs | map({name, required, default, type}) | sort_by(.name)'
}
diff <(inputs <current>) <(inputs <target>)
```

## Move the pin

1. Change `version` in `main.tf`, and the inputs the release asks for.
2. Run the offline `init` and `validate` from
   [Validating offline](hierarchy.md#validating-offline).
3. Look at `git diff -- live/<unit>/.terraform.lock.hcl`. If the file changed,
   run the `providers lock` command from step 5 of
   [Workflow: add a unit](../SKILL.md#workflow-add-a-unit).
4. Add the changelog entry, open the pull request and read the plan with
   [reading-a-plan.md](reading-a-plan.md).

## When the module needs a newer provider

`init` then fails with "locked provider ... does not match configured version
constraint". Move the lock file in the same pull request. Run this, then the
same `providers lock` command:

```sh
terragrunt --working-dir live/<unit> init -backend=false -upgrade
```

`-upgrade` moves every provider of the unit to the newest version its
constraints allow, not only the one the module asked for. Read the lock file
diff and name each moved provider in the pull request. An entry that disappears
belongs to a provider the new version no longer uses.

When `init -upgrade` fails too, the module wants a version outside the
constraint in the `generate "provider"` block. Moving that constraint in
`live/root.hcl` touches every unit, so stop and ask.

## State moves

A new version can give a resource another address. Without a `moved` block,
Terraform destroys the old address and creates the new one.

**The module moved it.** Many AVM modules ship `moved` blocks when an address
changes. List them after the `init`:

```sh
grep -rn -A3 --include='*.tf' '^moved' live/<unit>/.terragrunt-cache/ | sed 's|.*/\.terraform/modules/||'
```

The plan then shows a move, and `tfpr apply` must still run to record it, even
when nothing else changes.

**The module did not.** When the plan shows a destroy and a create of the same
Azure resource under two addresses, add the block to the unit's `main.tf`. Copy
both addresses from the plan, index included:

```hcl
moved {
  from = module.<label>.<type>.<old name>
  to   = module.<label>.<type>.<new name>[0]
}
```

A move between two resource types works only when the target provider supports
it. Otherwise ask before you go on.

**The resource exists in Azure but not in state.** Add an `import` block with
the address from the plan's "will be created" line. Follow
[Import existing resources](https://docs.nrit.cloud/operations/runbook/import-existing-resources/).

Both blocks go through the pull request. Never run `terraform state mv` or
`terraform import` from a shell. Remove the block in a follow-up pull request,
whose plan must say `No changes`.

## Take over a Renovate pull request

Renovate moves the `version` lines and nothing else. Finish the rest on its
branch:

1. `gh pr checkout <number>`, then list the units from
   `gh pr diff <number> --name-only`.
2. For each module, read the releases in between. The notes in the pull request
   body can be cut short.
3. For each unit, do steps 2 and 3 of [Move the pin](#move-the-pin), with the
   code changes and the lock file its module needs. A module you cannot finish
   goes back to its old `version`: say so in the pull request.
4. Add one entry under `## [Unreleased]` in `CHANGELOG.md`: each module with
   its old and new version, and what changes in Azure.
5. Push a new commit. Never amend Renovate's commit: it would overwrite yours.
   After your push Renovate stops updating the branch. Ticking its rebase box
   throws your commits away.
6. Read the plan of **every** unit, also the ones you did not edit. Put the
   result per unit in the pull request.

## References

- [`terraform init -upgrade`](https://developer.hashicorp.com/terraform/cli/commands/init)
  and [`providers lock`](https://developer.hashicorp.com/terraform/cli/commands/providers/lock)
- [`moved` block](https://developer.hashicorp.com/terraform/language/block/moved)
  and [`import` block](https://developer.hashicorp.com/terraform/language/import)
- [Renovate: updating and rebasing](https://docs.renovatebot.com/updating-rebasing/)
