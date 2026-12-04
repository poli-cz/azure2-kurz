package main

import rego.v1

test_westeurope_ok if {
	count(deny) == 0 with input as {"resource_changes": [rc("azurerm_virtual_network", {"location": "westeurope", "tags": good_tags})]}
}

test_eastus_denied if {
	some msg in deny with input as {"resource_changes": [rc("azurerm_virtual_network", {"location": "eastus", "tags": good_tags})]}
	contains(msg, "eastus")
}
