data "azapi_client_config" "current" {}

locals {
  # The subscription this leaf adopts. The providers are pinned to it
  # (subscription.hcl), so the client-config subscription is that subscription.
  subscription_id = data.azapi_client_config.current.subscription_id

  # <archetype>-<purpose>-<environment>, the same as the folder name.
  subscription_display_name = "corp-shared-nonprod"

  # Microsoft.AlertsManagement and microsoft.insights are what AMBA needs on every subscription.
  resource_providers = {
    "Microsoft.AlertsManagement"    = []
    "Microsoft.KeyVault"            = []
    "Microsoft.ManagedIdentity"     = []
    "Microsoft.OperationalInsights" = []
    "Microsoft.Storage"             = []
    "Microsoft.Web"                 = []
    "microsoft.insights"            = []
  }
}

module "subscription_vending" {
  source  = "Azure/avm-ptn-alz-sub-vending/azure"
  version = "0.3.4"

  location = local.context.location

  # Adopt the existing subscription; do not vend a new one.
  subscription_alias_enabled = false
  subscription_id            = local.subscription_id

  # update_existing is what activates the module's rename action against the
  # adopted subscription; without it display_name is inert.
  subscription_update_existing = true
  subscription_display_name    = local.subscription_display_name

  # Check the current values before the first apply: the module overwrites a tag
  # with the same name and keeps the others. Look for another casing too, such
  # as BusinessUnit, which Azure treats as the same tag. env is set per resource
  # group. The ALZ inherit-tag policies only add a missing tag, never change a
  # value, and tag resources, not resource groups.
  subscription_tags = {
    businessunit = local.context.business_unit
    costcenter   = local.context.cost_center
  }

  # Place the subscription under its archetype. "corp" for a corp-connected
  # landing zone, "online" for an internet-facing one; nothing else differs.
  subscription_management_group_id                  = "corp"
  subscription_management_group_association_enabled = true

  # The root provider block registers nothing, and a fresh subscription lacks
  # most providers a workload needs. Registration is an idempotent POST, so an
  # already-registered provider is a no-op. Add to the list as workloads arrive.
  subscription_register_resource_providers_enabled      = true
  subscription_register_resource_providers_and_features = local.resource_providers

  # The monthly cost ceiling, in the billing currency. Owner notifications reach
  # whoever holds Owner on the subscription, including inherited assignments,
  # so no address is committed here.
  budget_enabled = true
  budgets = {
    monthly = {
      name              = "budget-${local.subscription_display_name}-monthly"
      amount            = 500
      time_grain        = "Monthly"
      time_period_start = "2026-11-01T00:00:00Z"
      time_period_end   = "2027-10-31T23:59:59Z"
      notifications = {
        actual80 = {
          enabled       = true
          operator      = "GreaterThan"
          threshold     = 80
          contact_roles = ["Owner"]
        }
        forecast100 = {
          enabled        = true
          operator       = "GreaterThan"
          threshold      = 100
          threshold_type = "Forecasted"
          contact_roles  = ["Owner"]
        }
      }
    }
  }

  # Identities and RBAC belong to the workload units, next to what they own.
  umi_enabled             = false
  role_assignment_enabled = false

  enable_telemetry = false
}
