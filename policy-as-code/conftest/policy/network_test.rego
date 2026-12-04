package main

import rego.v1

subnet(key, name) := {
	"address": sprintf("module.spoke[\"erp\"].azurerm_subnet.this[\"%s\"]", [key]),
	"module_address": "module.spoke[\"erp\"]",
	"type": "azurerm_subnet",
	"index": key,
	"change": {"actions": ["create"], "after": {"name": name, "default_outbound_access_enabled": false}},
}

assoc(key) := {
	"address": sprintf("module.spoke[\"erp\"].azurerm_subnet_network_security_group_association.this[\"%s\"]", [key]),
	"module_address": "module.spoke[\"erp\"]",
	"type": "azurerm_subnet_network_security_group_association",
	"index": key,
	"change": {"actions": ["create"], "after": {}},
}

test_subnet_with_nsg_ok if {
	count(deny) == 0 with input as {"resource_changes": [subnet("snet-app", "snet-app"), assoc("snet-app")]}
}

test_subnet_without_nsg_denied if {
	some msg in deny with input as {"resource_changes": [subnet("snet-app", "snet-app")]}
	contains(msg, "NSG")
}

test_firewall_subnet_needs_no_nsg if {
	count(deny) == 0 with input as {"resource_changes": [subnet("AzureFirewallSubnet", "AzureFirewallSubnet")]}
}

test_default_outbound_denied if {
	s := subnet("snet-app", "snet-app")
	bad := object.union(s, {"change": {"actions": ["create"], "after": {"name": "snet-app", "default_outbound_access_enabled": true}}})
	some msg in deny with input as {"resource_changes": [bad, assoc("snet-app")]}
	contains(msg, "default_outbound_access_enabled")
}

test_public_ip_for_vm_denied if {
	some msg in deny with input as {"resource_changes": [rc("azurerm_public_ip", {"name": "pip-vm-erp", "location": "westeurope", "tags": good_tags})]}
	contains(msg, "veřejná IP")
}

test_public_ip_for_firewall_ok if {
	count(deny) == 0 with input as {"resource_changes": [rc("azurerm_public_ip", {"name": "pip-afw-hub-weu-s01", "location": "westeurope", "tags": good_tags})]}
}

test_premium_firewall_warns if {
	count(warn) == 1 with input as {"resource_changes": [rc("azurerm_firewall", {"sku_tier": "Premium", "location": "westeurope", "tags": good_tags})]}
}
