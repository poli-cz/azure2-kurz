# Část A2 Workshopu 1: hierarchie management groups pod vaší AZ2-sXX.
#   cd ~/azure2-kurz/landing-zone/hierarchie
#   terraform init
#   terraform plan -var suffix=$SUF -out ws1.tfplan
#   terraform apply ws1.tfplan
#
# Předplatné pod skupinou dědí politiky a role celé cesty až ke kořeni
# (Tenant Root Group > … > AZ2-sXX > az2-sXX-landingzones > az2-sXX-corp), i když má jen jednu přímou nadřazenou skupinu.

locals {
  prefix = "az2-${var.suffix}"
}

# vaše skupina od lektora, v cvičení hraje roli firemní skupiny acmesoft
data "azurerm_management_group" "root" {
  name = "AZ2-${var.suffix}"
}

# první patro pod AZ2-sXX
resource "azurerm_management_group" "patro1" {
  for_each = toset(["platform", "landingzones", "sandbox", "decommissioned"])

  name                       = "${local.prefix}-${each.key}"
  display_name               = "${local.prefix}-${each.key}"
  parent_management_group_id = data.azurerm_management_group.root.id
}

# druhé patro pod landingzones
resource "azurerm_management_group" "landingzones" {
  for_each = toset(["corp", "online"])

  name                       = "${local.prefix}-${each.key}"
  display_name               = "${local.prefix}-${each.key}"
  parent_management_group_id = azurerm_management_group.patro1["landingzones"].id
}
