# Část B Workshopu 1: vlastní definice, iniciativa AcmeSoft baseline a přiřazení (Policy as Code).
# Definice a iniciativa se ukládají na vaši AZ2-sXX a baseline se přiřazuje tamtéž, takže platí pro celou vaši
# hierarchii. Zákaz veřejných IP se přiřazuje jen na az2-sXX-corp. Předpokladem je hotová část A (skupiny existují).
#   cd ~/azure2-kurz/landing-zone/pravidla
#   terraform init
#   terraform plan -var suffix=$SUF -out ws1.tfplan
#   terraform apply ws1.tfplan

locals {
  prefix   = "az2-${var.suffix}"
  pol      = "${path.module}/${var.policies_dir}"
  metadata = { version = "1.0.0", source = "AZURE2 Workshop 1" }

  # vestavěné definice (ID ověřena v repozitáři Azure/azure-policy, 11/2026)
  builtin = {
    allowed_locations    = "/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c"
    allowed_locations_rg = "/providers/Microsoft.Authorization/policyDefinitions/e765b5de-1225-4ba3-bd56-1ac6695af988"
    inherit_tag          = "/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcdc54f7b070"
    audit_diagnostics    = "/providers/Microsoft.Authorization/policyDefinitions/7f89b1eb-583c-429a-8828-af049802c1d9"
  }
}

data "azurerm_management_group" "root" {
  name = "AZ2-${var.suffix}"
}

data "azurerm_management_group" "corp" {
  name = "${local.prefix}-corp"
}

# vlastní definice, pravidlo a jeho parametry jsou v JSON ve složce policies/ (tytéž soubory čte az ve workshopu)
resource "azurerm_policy_definition" "rg_costcenter" {
  name                = "acme-rg-costcenter-modify"
  policy_type         = "Custom"
  mode                = "All"
  display_name        = "AcmeSoft: tag CostCenter na resource group (Modify)"
  description         = "Doplní tag CostCenter s výchozí hodnotou na každou resource group, která ho nemá. Existující resource groups opraví úloha nápravy (remediation task)."
  management_group_id = data.azurerm_management_group.root.id
  metadata            = jsonencode(merge(local.metadata, { category = "Tags" }))
  parameters          = file("${local.pol}/acme-rg-costcenter-modify.params.json")
  policy_rule         = file("${local.pol}/acme-rg-costcenter-modify.rules.json")
}

resource "azurerm_policy_definition" "deny_public_ip" {
  name                = "acme-deny-public-ip"
  policy_type         = "Custom"
  mode                = "Indexed"
  display_name        = "AcmeSoft: zákaz veřejných IP adres (Corp)"
  description         = "Zakáže vytvoření veřejné IP adresy. Přiřazuje se na management group Corp, kde aplikace komunikují jen privátně přes hub."
  management_group_id = data.azurerm_management_group.root.id
  metadata            = jsonencode(merge(local.metadata, { category = "Network" }))
  parameters          = file("${local.pol}/acme-deny-public-ip.params.json")
  policy_rule         = file("${local.pol}/acme-deny-public-ip.rules.json")
}

# iniciativa: pět pravidel, která se přiřazují najednou
resource "azurerm_management_group_policy_set_definition" "baseline" {
  name                = "acme-baseline"
  policy_type         = "Custom"
  display_name        = "AcmeSoft baseline"
  description         = "Firemní pravidla AcmeSoft: regiony v EU, tag CostCenter, dědění tagu a audit diagnostiky."
  management_group_id = data.azurerm_management_group.root.id
  metadata            = jsonencode({ category = "AcmeSoft", version = "1.0.0" })

  parameters = jsonencode({
    allowedLocations = {
      type     = "Array"
      metadata = { displayName = "Povolené regiony", strongType = "location" }
    }
    costCenterDefault = {
      type         = "String"
      defaultValue = "CC-UNASSIGNED"
      metadata     = { displayName = "Výchozí CostCenter" }
    }
    diagnosticResourceTypes = {
      type     = "Array"
      metadata = { displayName = "Typy zdrojů s auditem diagnostiky", strongType = "resourceTypes" }
    }
  })

  policy_definition_reference {
    reference_id         = "allowedLocations"
    policy_definition_id = local.builtin.allowed_locations
    parameter_values     = jsonencode({ listOfAllowedLocations = { value = "[parameters('allowedLocations')]" } })
  }

  policy_definition_reference {
    reference_id         = "allowedLocationsRg"
    policy_definition_id = local.builtin.allowed_locations_rg
    parameter_values     = jsonencode({ listOfAllowedLocations = { value = "[parameters('allowedLocations')]" } })
  }

  policy_definition_reference {
    reference_id         = "rgCostCenter"
    policy_definition_id = azurerm_policy_definition.rg_costcenter.id
    parameter_values = jsonencode({
      tagName  = { value = "CostCenter" }
      tagValue = { value = "[parameters('costCenterDefault')]" }
    })
  }

  policy_definition_reference {
    reference_id         = "inheritCostCenter"
    policy_definition_id = local.builtin.inherit_tag
    parameter_values     = jsonencode({ tagName = { value = "CostCenter" } })
  }

  policy_definition_reference {
    reference_id         = "auditDiagnostics"
    policy_definition_id = local.builtin.audit_diagnostics
    parameter_values = jsonencode({
      listOfResourceTypes = { value = "[parameters('diagnosticResourceTypes')]" }
      logsEnabled         = { value = true }
      metricsEnabled      = { value = false }
    })
  }
}

# přiřazení baseline na AZ2-sXX, platí pro všechno pod ní
resource "azurerm_management_group_policy_assignment" "baseline" {
  name                 = "acme-baseline"
  display_name         = "AcmeSoft baseline (${local.prefix})"
  management_group_id  = data.azurerm_management_group.root.id
  policy_definition_id = azurerm_management_group_policy_set_definition.baseline.id
  location             = var.location
  enforce              = var.enforce

  identity {
    type = "SystemAssigned"
  }

  parameters = jsonencode({
    allowedLocations        = { value = var.allowed_locations }
    costCenterDefault       = { value = var.cost_center_default }
    diagnosticResourceTypes = { value = var.diagnostic_resource_types }
  })

  non_compliance_message {
    content = "Porušení firemních pravidel AcmeSoft. Podrobnosti najdete v Azure Policy > Compliance."
  }

  non_compliance_message {
    content                        = "AcmeSoft povoluje jen regiony West Europe a North Europe."
    policy_definition_reference_id = "allowedLocations"
  }
}

# identita přiřazení dostane role, které uvádějí definice Modify (roleDefinitionIds):
# Tag Contributor pro vlastní pravidlo, Contributor pro vestavěné dědění tagu
resource "azurerm_role_assignment" "identita_baseline" {
  for_each = toset(["Tag Contributor", "Contributor"])

  scope                = data.azurerm_management_group.root.id
  role_definition_name = each.key
  principal_id         = azurerm_management_group_policy_assignment.baseline.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}

# zákaz veřejných IP jen pro interní aplikace v Corp
resource "azurerm_management_group_policy_assignment" "corp_deny_pip" {
  name                 = "corp-deny-pip"
  display_name         = "Corp – zákaz veřejných IP"
  management_group_id  = data.azurerm_management_group.corp.id
  policy_definition_id = azurerm_policy_definition.deny_public_ip.id
  enforce              = var.enforce

  non_compliance_message {
    content = "V Corp landing zone nejsou veřejné IP adresy povolené. Použijte Private Endpoint nebo publikaci přes hub. Výjimku schvaluje platformní tým."
  }
}
