# Parametry pro účastníka s01. Zkopírujte a přepište příponu a e-mail.
suffix      = "s01"
location    = "westeurope"
owner_email = "platforma@acmesoft.example"
environment = "dev" # Terraform varianta nasazuje dev, aby se nepletla s Bicep (prod) ve stejném předplatném

# Sdílené předplatné: název vaší resource group, jinak nechte prázdné
single_resource_group = ""

# Firewall jen jako ukázka lektora; v tréninkovém předplatném nasazení zablokuje policy
deploy_firewall = false
