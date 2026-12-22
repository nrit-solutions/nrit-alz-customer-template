# The subscription every unit below this folder deploys into.

# In the management subscription, read the id with get_env instead:
# see references/hierarchy.md.

locals {
  subscription_id = "00000000-0000-0000-0000-000000000000"

  # Add every other value live/root.hcl reads from this file.
}
