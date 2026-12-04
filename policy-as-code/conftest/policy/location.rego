# Data AcmeSoft jen v EU: West Europe a North Europe.
package main

import rego.v1

allowed_locations := {"westeurope", "northeurope"}

deny contains msg if {
	some rc in changed
	loc := object.get(rc.change.after, "location", null)
	loc != null
	not lower(loc) in allowed_locations
	msg := sprintf("%s: region %q není povolený (jen %v)", [rc.address, loc, sort(allowed_locations)])
}
