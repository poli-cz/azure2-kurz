package main

import rego.v1

good_sa := {
	"location": "westeurope",
	"tags": good_tags,
	"allow_nested_items_to_be_public": false,
	"shared_access_key_enabled": false,
	"min_tls_version": "TLS1_2",
}

test_hardened_storage_ok if {
	count(deny) == 0 with input as {"resource_changes": [rc("azurerm_storage_account", good_sa)]}
}

test_public_blob_denied if {
	sa := object.union(good_sa, {"allow_nested_items_to_be_public": true})
	some msg in deny with input as {"resource_changes": [rc("azurerm_storage_account", sa)]}
	contains(msg, "anonymní")
}

test_shared_key_denied if {
	sa := object.union(good_sa, {"shared_access_key_enabled": true})
	some msg in deny with input as {"resource_changes": [rc("azurerm_storage_account", sa)]}
	contains(msg, "klíče")
}

test_old_tls_denied if {
	sa := object.union(good_sa, {"min_tls_version": "TLS1_0"})
	some msg in deny with input as {"resource_changes": [rc("azurerm_storage_account", sa)]}
	contains(msg, "TLS1_2")
}
