locals {
  tags = {
    businessunit    = local.context.business_unit
    env             = local.context.environment
    costcenter      = local.context.cost_center
    app             = "alz-platform-foundation"
    opsteam         = "platform-team"
    criticality     = "mission-critical"
    confidentiality = "confidential"
    "managed-by"    = "terraform"
  }
}

module "management_resources" {
  source  = "Azure/avm-ptn-alz-management/azurerm"
  version = "0.10.0"

  automation_account_name                   = null
  location                                  = local.context.location
  resource_group_name                       = "rg-management-${local.context.location_short}"
  log_analytics_workspace_name              = "log-management-${local.context.location_short}"
  log_analytics_workspace_retention_in_days = 30

  data_collection_rules = {
    change_tracking = { name = "dcr-change-tracking-${local.context.location_short}" }
    vm_insights     = { name = "dcr-vm-insights-${local.context.location_short}" }
    defender_sql    = { name = "dcr-defender-sql-${local.context.location_short}" }
  }

  user_assigned_managed_identities = {
    ama = { name = "id-management-ama-${local.context.location_short}" }
  }

  enable_telemetry = false
  tags             = local.tags
}
