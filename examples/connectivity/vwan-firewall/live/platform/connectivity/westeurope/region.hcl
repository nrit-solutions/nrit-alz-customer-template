# region.hcl
#
# Region of this hub. One hub per region: add a sibling region folder with its
# own region.hcl and hub unit for a second region, and leave subscription_tags
# out of that unit: one unit per subscription sets them.

locals {
  location       = "westeurope"
  location_short = "weu"
}
