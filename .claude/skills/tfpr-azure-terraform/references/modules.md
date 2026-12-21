# Choosing a module

How to find an Azure Verified Module (AVM), pick its version and read its
inputs. The pin rules are in `AGENTS.md`, under **Version pins**. Moving an
existing pin is in [upgrades.md](upgrades.md).

## Contents

- [Find the module](#find-the-module)
- [Pick the version](#pick-the-version)
- [Read the inputs](#read-the-inputs)
- [When no module exists](#when-no-module-exists)

## Find the module

Start with the AVM index. It knows the status of every module, which the
registry does not show:

```sh
index=https://raw.githubusercontent.com/Azure/Azure-Verified-Modules/main/docs/static/module-indexes
for kind in Resource Pattern Utility; do
  curl -fsS "$index/Terraform${kind}Modules.csv" | grep -i '<service>'
done
```

Search for the Azure resource type (`Microsoft.KeyVault`) or a plain word
(`vault`). `avm-res-*` is one resource with its children, `avm-ptn-*` a pattern
of several.

| `ModuleStatus` | Meaning |
| --- | --- |
| `Available` | Use it |
| `Orphaned` | No owner now, security and bug fixes only. Usable: tell the user |
| `Deprecated` | Archived. Never start on it: look for its successor in its README |
| `Proposed` | Not ready. Treat it as no module |

Then get the latest version. With the `terraform` MCP server from `.mcp.json`,
call `get_latest_module_version` (publisher `Azure`). Do not take the version
from `search_modules`: its result can be several releases behind. Without the
server, which needs Docker, ask the public registry:

```sh
curl -fsS "https://registry.terraform.io/v1/modules/Azure/<module>/<provider>" |
  jq '{version, published_at, source, deprecation}'
```

`<provider>` is the last part of the registry address. It is `azurerm` for most
modules and `azure` for some newer ones: the repository name
`terraform-<provider>-<module>` in the index tells you. Read the top-level
`version`. The `versions` list is not sorted, so its last item can be an older
release.

## Pick the version

**A new unit takes the newest stable release, pinned exactly.** There is no
waiting time after a release. Never take a pre-release (a version with a `-`
suffix) unless the user asks for one.

1. Read the release notes and the open issues of the module's repository:

   ```sh
   gh release view v<version> -R Azure/terraform-<provider>-<module>
   gh issue list -R Azure/terraform-<provider>-<module> --state open --limit 50
   ```

2. Skip a release with a known regression or a deprecation notice. Take the
   next older stable one, and say why in the pull request:

   ```sh
   curl -fsS "https://registry.terraform.io/v1/modules/Azure/<module>/<provider>" |
     jq -r '.versions[] | select(contains("-") | not)' | sort -V | tail -5
   ```

3. See which version the repository already uses:

   ```sh
   grep -rn -A1 --include=main.tf --exclude-dir=.terragrunt-cache 'Azure/<module>/' live/
   ```

   When other units are on an older version, the new unit still takes the
   newest. Do not bump the others in the same pull request. Name the gap in it:
   which units, and which version.

Use the repository's version instead only when:

- the newest release needs a provider or Terraform version outside the
  repository's constraints. Those are the `generate "provider"` block in
  `live/root.hcl`, or in the unit's own override, and `mise.toml`
- two units must match, for example two halves of one setup
- the same workload already runs in a lower environment: promote what was
  tested there

Name the exception in the pull request. The first one shows up in
`init -backend=false`, which fails on a constraint it cannot meet. Trust `init`
over the module's own requirements list, because a nested module can ask for
more.

## Read the inputs

Read them for the pinned version, never from memory or from the latest page:

```sh
m="${TMPDIR:-/tmp}/module.json"
curl -fsS "https://registry.terraform.io/v1/modules/Azure/<module>/<provider>/<version>" >"$m"
jq -r '.root.inputs[] | select(.required) | "\(.name): \(.type)"' "$m"
jq -r '.root.inputs[] | select(.name == "<input>") | .type, .default, .description' "$m"
jq -r '.root.outputs[] | "\(.name): \(.description | split("\n")[0])"' "$m"
jq -r '.examples[].path' "$m"
```

The MCP tool `get_module_details` returns the same facts for
`Azure/<module>/<provider>/<version>`, with every example in full, so its
answer is long.

Read an example at the tag of that version, because `main` can be ahead:
`https://github.com/Azure/terraform-<provider>-<module>/tree/v<version>/examples`.
An example calls the module with `source = "../../"`: replace that with the
registry address and the exact `version`.

## When no module exists

Conclude this only after both checks: the index has no `Available` or
`Orphaned` row for the resource type, and no module for its parent resource
manages it as a child. Search the parent module's inputs for the child. Then
write a plain `resource` in `main.tf`, and say in the pull request that no
module fits:

- **`azurerm`** by default, when it has the resource and the properties you
  need.
- **`azapi_resource`** when `azurerm` lacks the resource or the property, or
  when its read needs a permission the plan identity does not have. See
  [azure.md](azure.md#azapi-for-what-azurerm-cannot-plan). Pin a stable API
  version, not a `-preview` one, unless the feature needs it.

Never use a community module or a git source instead.

## References

- [AVM Terraform index](https://azure.github.io/Azure-Verified-Modules/indexes/terraform/)
  and [module lifecycle](https://azure.github.io/Azure-Verified-Modules/specs/shared/module-lifecycle/)
- [Registry API](https://developer.hashicorp.com/terraform/registry/api-docs)
- [Terraform MCP server](https://developer.hashicorp.com/terraform/mcp-server)
- [When to use the azapi provider](https://learn.microsoft.com/azure/developer/terraform/overview-azapi-provider)
