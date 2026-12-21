# Terragrunt 1.0 CLI

Terragrunt 1.0 renamed most commands, dropped the `--terragrunt-` flag prefix
and moved environment variables from `TERRAGRUNT_*` to `TG_*`. Much of what is
written about Terragrunt predates it. Canonical:
<https://docs.terragrunt.com/reference/cli/> and
<https://docs.terragrunt.com/migrate/cli-redesign/>.

In a tfpr repository, plan and apply run in CI. Locally you format, discover,
validate offline and lock providers. `AGENTS.md`, under **Commands**, lists
what never runs from a shell.

## Old names you may meet

| Old form | 1.0 form |
| --- | --- |
| `run-all <command>`, `plan-all`, `apply-all` and other `*-all` | `run --all <command>` |
| `--terragrunt-working-dir` and other `--terragrunt-*` flags | `--working-dir`: the prefix is gone. Some are renamed too: `--terragrunt-tfpath` became `--tf-path` |
| `TERRAGRUNT_*` variables | `TG_*`. `TERRAGRUNT_TFPATH` became `TG_TF_PATH`, and `TERRAGRUNT_AUTO_INIT=false` became `TG_NO_AUTO_INIT=true` |
| `hclfmt`, `hclvalidate`, `validate-inputs`, `render-json` | `hcl fmt`, `hcl validate`, `hcl validate --inputs`, `render --format json` |
| An unknown command passed through to Terraform | `run -- <args>` |
| A root file named `terragrunt.hcl` | `root.hcl`, found with `find_in_parent_folders("root.hcl")` |
| Top-level `skip = true` | The `exclude` block |
| Top-level `retryable_errors`, `retry_*` | The `errors { retry { ... } }` block |

Any other old name is in the CLI redesign page linked above.

The default binary is `tofu`. This platform runs Terraform, so `root.hcl` sets
`terraform_binary = "terraform"`. Leave it set.

## The commands you use here

```sh
terragrunt hcl fmt                                      # format every .hcl file
terragrunt hcl fmt --check                              # fail on unformatted files
cd live && terragrunt find --json --dependencies --dag  # what discovery sees, in order
terragrunt --working-dir live/<unit> hcl validate --inputs --strict
terragrunt --working-dir live/<unit> render --format json
```

- The offline `init` and `validate`:
  [Validating offline](hierarchy.md#validating-offline).
- `providers lock`: step 5 of [Workflow: add a unit](../SKILL.md#workflow-add-a-unit).
- `run -- <args>` passes everything after `--` to Terraform verbatim. `init` and
  `validate` also work as shortcuts.
- `render` shows a unit's resolved configuration with every include merged. It
  is the fastest way to see which layer file a value came from.
- The engine discovers units through `projects.yml`, not through `find`, but
  both walk the same tree: a folder that `find` does not list is a folder the
  engine will not plan.
- `find --filter 'reading=<path>'`, run in `live/` with the path from there,
  lists the units that read a file. That is how you scope the impact of an edit
  to a layer file. More expressions:
  [Filters](https://docs.terragrunt.com/features/filter/).

## Traps

- `run --all` with `apply` or `destroy` adds `-auto-approve`, so nothing asks
  before it changes Azure.
- Auto-init re-initializes when sources or modules change, and can miss a
  provider constraint change, which shows as "Required plugins are not
  installed". Run `init` again, with `-backend=false` locally.
- Never set `TF_PLUGIN_CACHE_DIR` for a `run --all`. Concurrent writes corrupt
  the cache. Use `TG_PROVIDER_CACHE` instead.
