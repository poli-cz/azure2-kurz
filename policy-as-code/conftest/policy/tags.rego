# Povinné tagy AcmeSoft na každém zdroji, který tagy podporuje.
package main

import rego.v1

required_tags := {"CostCenter", "Owner", "Environment", "Application", "DataClass"}

allowed_environments := {"prod", "dev", "test", "sandbox"}

deny contains msg if {
	some rc in changed
	tags := object.get(rc.change.after, "tags", null)
	tags != null
	missing := required_tags - {k | some k, _ in tags}
	count(missing) > 0
	msg := sprintf("%s: chybí povinné tagy %v", [rc.address, sort(missing)])
}

deny contains msg if {
	some rc in changed
	env := rc.change.after.tags.Environment
	not env in allowed_environments
	msg := sprintf("%s: tag Environment = %q, povoleno je %v", [rc.address, env, sort(allowed_environments)])
}
