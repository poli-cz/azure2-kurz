# Účty úložiště (například pro Terraform state): bez veřejného přístupu, bez sdíleného klíče, TLS 1.2.
package main

import rego.v1

deny contains msg if {
	some rc in changed
	rc.type == "azurerm_storage_account"
	rc.change.after.allow_nested_items_to_be_public != false
	msg := sprintf("%s: zakažte anonymní přístup k blobům (allow_nested_items_to_be_public = false)", [rc.address])
}

deny contains msg if {
	some rc in changed
	rc.type == "azurerm_storage_account"
	rc.change.after.shared_access_key_enabled != false
	msg := sprintf("%s: vypněte přístupové klíče (shared_access_key_enabled = false), přístup jen přes Entra ID", [rc.address])
}

deny contains msg if {
	some rc in changed
	rc.type == "azurerm_storage_account"
	rc.change.after.min_tls_version != "TLS1_2"
	msg := sprintf("%s: min_tls_version musí být TLS1_2", [rc.address])
}
