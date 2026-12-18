data "azapi_client_config" "current" {}

locals {

  amba_resource_group_name                 = "rg-amba-${local.context.location_short}"
  amba_user_assigned_managed_identity_name = "id-amba-${local.context.location_short}"
  amba_action_group_email                  = local.context.amba_action_group_email

  # AMBA's remediation re-creates this RG with the ALZMonitorResourceGroupTags
  # policy parameter, replacing its tag set, so Terraform and the policy must
  # carry the same tags or they overwrite each other on every cycle. The policy
  # creates this RG in every subscription, so all of them carry the platform's
  # owner and cost center: the platform team runs the alerts.
  amba_resource_group_tags = {
    businessunit        = local.context.business_unit
    env                 = local.context.environment
    costcenter          = local.context.cost_center
    app                 = "alz-platform-foundation"
    opsteam             = "platform-team"
    criticality         = "mission-critical"
    confidentiality     = "confidential"
    "managed-by"        = "terraform"
    "_deployed_by_amba" = "true"
  }

  # The action group email is an Array policy parameter, so it is wrapped in a
  # list (a scalar passes plan but fails apply with InvalidPolicyParameterType).
  amba_policy_default_values_raw = {
    amba_alz_management_subscription_id          = data.azapi_client_config.current.subscription_id
    amba_alz_resource_group_name                 = local.amba_resource_group_name
    amba_alz_resource_group_location             = local.context.location
    amba_alz_user_assigned_managed_identity_name = local.amba_user_assigned_managed_identity_name
    amba_alz_action_group_email                  = [local.amba_action_group_email]
    amba_alz_resource_group_tags                 = local.amba_resource_group_tags
    # Service Health alerts use their own action group, which stays empty unless this is set.
    amba_alz_sha_action_group_resources = {
      actionGroupEmail    = [local.amba_action_group_email]
      logicappResourceId  = ""
      logicappCallbackUrl = ""
      eventHubResourceId  = []
      webhookServiceUri   = []
      functionResourceId  = ""
      functionTriggerUrl  = ""
    }
  }
  amba_policy_default_values = { for key, value in local.amba_policy_default_values_raw : key => jsonencode({ value = value }) }
}

module "amba_resources" {
  source  = "Azure/avm-ptn-monitoring-amba-alz/azurerm"
  version = "0.5.0"

  location                            = local.context.location
  root_management_group_name          = "alz"
  resource_group_name                 = local.amba_resource_group_name
  user_assigned_managed_identity_name = local.amba_user_assigned_managed_identity_name
  enable_telemetry                    = false
  tags                                = local.amba_resource_group_tags
}

module "amba_policy" {
  source  = "Azure/avm-ptn-alz/azurerm"
  version = "0.24.0"

  architecture_name  = "amba"
  parent_resource_id = data.azapi_client_config.current.tenant_id
  location           = local.context.location
  enable_telemetry   = false

  policy_default_values = local.amba_policy_default_values

  # The identity must exist before AMBA assigns policies and grants it the
  # remediation roles.
  policy_assignments_dependencies      = [module.amba_resources]
  policy_role_assignments_dependencies = [module.amba_resources]

  # On a fresh stamp Entra has not replicated the new identities yet, so the role assignments can fail or time out.
  retries = {
    policy_role_assignments = {
      error_message_regex = [
        "AuthorizationFailed",
        "ResourceNotFound",
        "RoleAssignmentNotFound",
        "context deadline exceeded",
      ]
    }
  }
}
