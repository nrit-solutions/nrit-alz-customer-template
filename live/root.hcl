# root.hcl
#
# Shared backend, provider defaults, and locals contract for this customer's
# live tree. Every unit includes this:
#   include "root" { path = find_in_parent_folders("root.hcl") ; expose = true }
#
# What lives here:
#   - the remote state backend (Azure Storage, Entra ID auth, no account keys)
#   - the locals every unit reads: tenant, subscription, location,
#     environment, the subscription's business unit and cost center, and the
#     customer values from customer.hcl
#   - the default provider block: azurerm + azapi + azuread, the set most
#     units need.
#     A unit needing a different set (the landing-zones unit uses alz + azapi;
#     the amba unit adds alz) declares its own generate "provider" and sets
#     merge_strategy = "deep" on its include, so its block overrides this one.
#     Without the deep merge, two same-named generate blocks are a hard error.
#
# Coordinates come from the environment the reusable workflows export (the
# AZURE_* and BACKEND_* Action variables the bootstrap set). Each get_env falls
# back to a placeholder so the tree still generates and validates fully offline
# (init -backend=false) with no Azure access.
#
# customer.hcl is written once by the bootstrap when it creates the repository,
# and the repository owns it from then on. The template ships without it, so
# its values fall back to placeholders; the landing-zones precondition rejects
# the all-zero tenant_root_id, so an unstamped tree never deploys a hierarchy.

locals {
  customer_vars = read_terragrunt_config(find_in_parent_folders("customer.hcl", "customer.hcl"), {
    locals = {
      tenant_root_id          = "00000000-0000-0000-0000-000000000000"
      amba_action_group_email = "alerts@example.com"
    }
  })
  tenant_vars       = read_terragrunt_config(find_in_parent_folders("tenant.hcl"))
  subscription_file = find_in_parent_folders("subscription.hcl")
  subscription_vars = read_terragrunt_config(local.subscription_file)
  region_vars       = read_terragrunt_config(find_in_parent_folders("region.hcl"))
  env_vars          = read_terragrunt_config(find_in_parent_folders("env.hcl"))

  tenant_id       = local.tenant_vars.locals.tenant_id
  subscription_id = local.subscription_vars.locals.subscription_id
  location        = local.region_vars.locals.location
  location_short  = local.region_vars.locals.location_short
  environment     = local.env_vars.locals.environment

  # The fallback only runs when a value is missing or empty, to fail with an error that names the file.
  subscription_tags = {
    for key in ["business_unit", "cost_center"] : key => try(
      regex("\\S.*", local.subscription_vars.locals[key]),
      run_cmd("--terragrunt-quiet", "sh", "-c", "echo \"$1\" >&2; exit 1", "sh", "Set ${key} in the locals of ${local.subscription_file}")
    )
  }
  business_unit = local.subscription_tags.business_unit
  cost_center   = local.subscription_tags.cost_center

  # Changing it after the first apply moves the whole hierarchy: a migration, not an edit.
  tenant_root_id          = local.customer_vars.locals.tenant_root_id
  amba_action_group_email = local.customer_vars.locals.amba_action_group_email
}

# The hierarchy values, generated into every unit so main.tf can read them as
# plain Terraform. Namespaced under one object because leaves define their own
# location local; local.context.location never collides with it.
generate "context" {
  path      = "context.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    locals {
      context = {
        tenant_id               = ${jsonencode(local.tenant_id)}
        tenant_root_id          = ${jsonencode(local.tenant_root_id)}
        amba_action_group_email = ${jsonencode(local.amba_action_group_email)}
        business_unit           = ${jsonencode(local.business_unit)}
        cost_center             = ${jsonencode(local.cost_center)}
        subscription_id         = ${jsonencode(local.subscription_id)}
        location                = ${jsonencode(local.location)}
        location_short          = ${jsonencode(local.location_short)}
        environment             = ${jsonencode(local.environment)}
      }
    }
  EOF
}

remote_state {
  backend = "azurerm"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    resource_group_name  = get_env("BACKEND_AZURE_RESOURCE_GROUP_NAME", "placeholder-rg")
    storage_account_name = get_env("BACKEND_AZURE_STORAGE_ACCOUNT_NAME", "placeholdersa")
    container_name       = get_env("BACKEND_AZURE_STORAGE_ACCOUNT_CONTAINER_NAME", "tfstate")
    key                  = "${path_relative_to_include()}/terraform.tfstate"
    # The state account lives in the management subscription, which is
    # AZURE_SUBSCRIPTION_ID. A unit's deploy subscription can differ from it
    # (connectivity, for example, deploys to its own subscription but shares
    # this one backend), so the backend subscription is read separately from
    # the per-folder subscription.hcl. Access is by Entra ID, no account keys.
    subscription_id  = get_env("AZURE_SUBSCRIPTION_ID", local.subscription_id)
    tenant_id        = local.tenant_id
    use_azuread_auth = true
  }
}

# Default providers: azurerm + azapi + azuread, pinned to the unit's own
# subscription and tenant. The two units that need the alz provider
# (landing-zones, amba) declare their own generate "provider" and set
# merge_strategy = "deep" on their include, so their block overrides this one.
generate "provider" {
  path      = "providers.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    terraform {
      required_providers {
        azapi = {
          source  = "Azure/azapi"
          version = "~> 2.12"
        }
        azuread = {
          source  = "hashicorp/azuread"
          version = "~> 3.10"
        }
        azurerm = {
          source  = "hashicorp/azurerm"
          version = "~> 4.0"
        }
      }
    }

    provider "azurerm" {
      subscription_id                 = "${local.subscription_id}"
      tenant_id                       = "${local.tenant_id}"
      resource_provider_registrations = "none"
      features {}
    }

    provider "azapi" {
      subscription_id            = "${local.subscription_id}"
      tenant_id                  = "${local.tenant_id}"
      skip_provider_registration = true
    }

    provider "azuread" {
      tenant_id = "${local.tenant_id}"
    }
  EOF
}

terraform_binary              = "terraform"
terraform_version_constraint  = ">= 1.12"
terragrunt_version_constraint = ">= 1.0"
