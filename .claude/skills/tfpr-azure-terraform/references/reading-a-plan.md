# Reading a plan

How to find the right plan report, explain every replace and delete in it, and
know when to stop. The report's layout is in
[Plan and apply](https://docs.nrit.cloud/operations/plan-and-apply/).

## Contents

- [Find the newest report](#find-the-newest-report)
- [List what happens](#list-what-happens)
- [Find what forces a replace](#find-what-forces-a-replace)
- [Tell a move from a replace](#tell-a-move-from-a-replace)
- [When to stop and ask](#when-to-stop-and-ask)

## Find the newest report

Only a plan of the pull request's head commit counts. The per-unit checks
belong to a commit, so start there:

```sh
sha=$(gh pr view <number> --json headRefOid --jq .headRefOid)
gh api --paginate "repos/{owner}/{repo}/commits/$sha/check-runs?per_page=100" --jq '
  .check_runs[] | select(.name | startswith("tfpr / plan"))
  | [.name, .status, .conclusion, .output.title, .details_url] | @tsv'
```

Skip rows titled `Outdated`. Every impacted unit needs a completed row. No row,
or one in progress, means there is no plan to judge yet. For a failed row, read
its title: after a failed gate the report still holds the full plan, so read
both. After a plan error or a lock there is no plan.

The full output is in the report comments. The engine hides the older ones:

```sh
gh pr view <number> --json comments --jq '.comments[] | select(.isMinimized | not) | .body' \
  >"${TMPDIR:-/tmp}/report.md"
```

Read the `Plan (<unit>)` sections: an `Apply` report can sit next to them. The
counts in a headline must match the title of that unit's check row. A very long
plan is cut in the comments and complete in the job log:
`gh run view --job <id> --log`, with the id from the end of `details_url`.

## List what happens

The report shows an update and a replace with the same `!`, so do not read the
symbols. Read the `#` line above each resource:

```sh
grep -nE '^###|^ *# .* (will|must) |has moved to|\((moved from|imported from|because)' "${TMPDIR:-/tmp}/report.md"
```

| Line | Means |
| --- | --- |
| `will be created` | New resource. In an existing unit, check that it does not exist yet |
| `will be updated in-place` | Same resource, changed properties |
| `must be replaced`, `will be replaced` | Destroyed and created again |
| `will be destroyed`, with `(because ...)` below it | Gone. The second line says why |
| `has moved to`, `(moved from ...)` | New address, same resource |
| `(imported from ...)` | Taken into state |
| `will no longer be managed by Terraform` | Out of state, still in Azure |

Compare the list with the `Plan:` line. A replace counts as one add and one
destroy.

## Find what forces a replace

1. Under the `must be replaced` line, find `# forces replacement`. The property
   on that line is the cause.
2. With no such marker, look at the line itself: `is tainted` means an earlier
   create failed halfway, `replace_triggered_by` points at another resource.
   Else read the changed `triggers` or `replace_triggers` values.
3. `-> (known after apply)` on the forcing property means its source is not
   known yet. Follow it to the resource it comes from: that one is created or
   replaced in the same plan, and is the real cause.
4. Trace the property to its origin: your diff, a release note of the module or
   provider, or a change someone made in Azure. Only the first two explain it.

## Tell a move from a replace

| You see | It is | Do |
| --- | --- | --- |
| `has moved to` or `(moved from ...)`, no destroy | A move. Azure does not change | Apply it, so the new address reaches state |
| One address with `must be replaced` | A real replace | Explain it, as above |
| `will be destroyed` and `will be created` with the same Azure name, under two addresses | A missed move. Applying it deletes the resource | Add a `moved` block, see [upgrades.md](upgrades.md#state-moves) |
| Every resource of an existing unit `will be created` | The unit's folder moved and its state did not | Stop. Follow [Moving or renaming a unit](https://docs.nrit.cloud/operations/runbook/move-or-rename-a-unit/) |

A changed `for_each` key or a switch from `count` reads as the third row, with
a reason such as `key [...] is not in for_each map` or `resource does not use
count`.

## When to stop and ask

**An unexplained replace or delete of a resource that holds data is always a
stop.** That covers storage accounts, databases, key vaults, disks, Log
Analytics workspaces and backup vaults, and a resource group or a network with
any of them inside. Do not propose an apply, and do not push a guess.

Stop also when:

- a replace or delete of any other resource has no cause you can name
- you can explain the replace or delete, but it loses data, changes a public
  address or cuts access. The user decides
- an import comes with a create or a replace of the same resource
- the plan changes something the pull request does not touch. Someone changed
  it in Azure, or another pull request did
- the only way to a clean plan is `ignore_changes` or a state command

Say which resource, at which address, what forces it, what is lost, and which
options you see. A replace of `terraform_data`, `time_sleep` or `random_*`
touches nothing in Azure by itself, but check what depends on it.

## References

- [`terraform plan`](https://developer.hashicorp.com/terraform/cli/commands/plan)
- [Refactor modules with `moved`](https://developer.hashicorp.com/terraform/language/modules/develop/refactoring)
