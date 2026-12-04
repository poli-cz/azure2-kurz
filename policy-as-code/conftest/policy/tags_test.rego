package main

import rego.v1

good_tags := {"CostCenter": "CC-ERP", "Owner": "erp@acmesoft.example", "Environment": "prod", "Application": "erp", "DataClass": "confidential"}

rc(type, after) := {"address": sprintf("%s.test", [type]), "type": type, "change": {"actions": ["create"], "after": after}}

test_all_tags_ok if {
	count(deny) == 0 with input as {"resource_changes": [rc("azurerm_resource_group", {"location": "westeurope", "tags": good_tags})]}
}

test_missing_costcenter_denied if {
	tags := object.remove(good_tags, ["CostCenter"])
	some msg in deny with input as {"resource_changes": [rc("azurerm_resource_group", {"location": "westeurope", "tags": tags})]}
	contains(msg, "CostCenter")
}

test_bad_environment_denied if {
	tags := object.union(good_tags, {"Environment": "production"})
	some msg in deny with input as {"resource_changes": [rc("azurerm_resource_group", {"location": "westeurope", "tags": tags})]}
	contains(msg, "Environment")
}

test_delete_is_ignored if {
	count(deny) == 0 with input as {"resource_changes": [{"address": "x", "type": "azurerm_resource_group", "change": {"actions": ["delete"], "after": null}}]}
}
