# Síťová pravidla AcmeSoft nad Terraform plánem.
package main

import rego.v1

# Podsítě, které NSG mít nesmějí nebo ho nepotřebují (spravuje je platforma)
special_subnets := {"AzureFirewallSubnet", "AzureFirewallManagementSubnet", "GatewaySubnet", "AzureBastionSubnet"}

# 1) Veřejná IP jen pro Azure Firewall v hubu (název pip-afw-*)
deny contains msg if {
	some rc in changed
	rc.type == "azurerm_public_ip"
	not startswith(rc.change.after.name, "pip-afw-")
	msg := sprintf("%s: veřejná IP je povolená jen pro firewall v hubu (pip-afw-*)", [rc.address])
}

# 2) Každá běžná podsíť musí mít v plánu asociaci s NSG (stejný modul a klíč)
deny contains msg if {
	some rc in changed
	rc.type == "azurerm_subnet"
	not rc.change.after.name in special_subnets
	not nsg_association_for(rc)
	msg := sprintf("%s: podsíť nemá NSG (chybí azurerm_subnet_network_security_group_association)", [rc.address])
}

nsg_association_for(subnet) if {
	some a in input.resource_changes
	a.type == "azurerm_subnet_network_security_group_association"
	object.get(a, "module_address", "") == object.get(subnet, "module_address", "")
	object.get(a, "index", "") == object.get(subnet, "index", "")
}

# 3) Podsítě privátní: bez výchozího odchozího přístupu do internetu
deny contains msg if {
	some rc in changed
	rc.type == "azurerm_subnet"
	object.get(rc.change.after, "default_outbound_access_enabled", true) == true
	msg := sprintf("%s: nastavte default_outbound_access_enabled = false (odchozí provoz přes NAT Gateway nebo firewall)", [rc.address])
}

# 4) Varování: firewall Premium je pro AcmeSoft zbytečně drahý, pokud ho nevyžaduje regulace
warn contains msg if {
	some rc in changed
	rc.type == "azurerm_firewall"
	rc.change.after.sku_tier == "Premium"
	msg := sprintf("%s: Azure Firewall Premium, ověřte, že ho vyžaduje regulace (TLS inspekce, IDPS)", [rc.address])
}
