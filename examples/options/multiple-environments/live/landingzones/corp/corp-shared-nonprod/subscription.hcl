# subscription.hcl
#
# The landing zone subscription. Both the placement unit (_global/lz-vending)
# and the spoke network unit (westeurope/network) read this. It is a different
# subscription from the management subscription that holds the shared state
# backend, so the id is set explicitly.
#
# Replace the id, the business unit and the cost center with the real ones.

locals {
  subscription_id = "00000000-0000-0000-0000-000000000000"

  # The business unit that owns this subscription, not the customer name.
  business_unit = "finance"

  # The cost center that pays for it, as finance knows it.
  cost_center = "CC-4100"
}
