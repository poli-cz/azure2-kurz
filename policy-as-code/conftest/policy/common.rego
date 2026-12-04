# Pomocná pravidla pro všechny kontroly nad Terraform plánem (terraform show -json tfplan > plan.json).
package main

import rego.v1

# Zdroje, které plán vytváří nebo mění (bez mazání a bez no-op)
changed contains rc if {
	some rc in input.resource_changes
	some action in rc.change.actions
	action in {"create", "update"}
}
