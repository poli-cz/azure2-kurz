#!/usr/bin/env bash
# Lab 06, část A jedním během: síť hub-spoke z Terraformu s místním stavem, bez dotazů a bez GitHubu. Lze pustit opakovaně.
# Hodí se, když vám dojde čas, nebo lektorovi na zkoušku. Soubor s01.tfvars se nemění, přípona jde z příkazu.
#   bash labs/06-iac-hub-spoke-pipeline/nasad.sh s01
#   LAB_EMAIL=tym@example.com bash labs/06-iac-hub-spoke-pipeline/nasad.sh s01     jiný e-mail do tagu Owner
#   LAB_RG=moje-rg bash labs/06-iac-hub-spoke-pipeline/nasad.sh s01                sdílené předplatné, vše do jedné RG
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Lab 06, hotové řešení části A" "$@"
TF="$(cd "$(dirname "$0")/../../hub-spoke/terraform" && pwd)"
cd "$TF" || exit 1
export ARM_SUBSCRIPTION_ID="$SUB_ID"

# Stav už je v Azure Storage (část C), síť pak mění jen pipeline
if [ -f .terraform/terraform.tfstate ] && grep -q '"azurerm"' .terraform/terraform.tfstate; then
  echo "Stav je přesunutý do Azure Storage, síť už mění pipeline. Nechávám ji beze změny, stav zkontroluje overeni.sh."
  exit 0
fi

printf 'terraform {\n  backend "local" {}\n}\n' > backend_override.tf
terraform init -input=false >/dev/null || { echo "terraform init selhal, spusťte ho ručně a přečtěte chybu." >&2; exit 1; }
echo "Nasazuji hub, tři spoky a peering do West Europe, trvá 3 až 5 minut…"
terraform apply -input=false -auto-approve -var-file=s01.tfvars -var "suffix=$SUF" \
  -var "owner_email=${LAB_EMAIL:-platforma@acmesoft.example}" -var "single_resource_group=${LAB_RG:-}" || {
  echo "Nasazení selhalo, důvod je ve výpisu nad touto řádkou. Po opravě pusťte skript znovu." >&2; exit 1; }

echo "Hotovo, síť stojí a stav je v $TF/terraform.tfstate. overeni.sh zkontroluje část A hned, části C a D po pipeline."
