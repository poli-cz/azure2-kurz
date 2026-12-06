#!/usr/bin/env bash
# Lab 06: smaže síť z Terraformu (prod, případně starší dev), identitu pro GitHub a účet se stavem.
# Místní stav v hub-spoke/terraform smažte sami (rm -f terraform.tfstate* backend_override.tf), jinak by další plan hlásil změny.
#   bash labs/06-iac-hub-spoke-pipeline/uklid.sh s01             jen vypíše, co by smazal
#   bash labs/06-iac-hub-spoke-pipeline/uklid.sh s01 --provest   opravdu smaže
# Repo na GitHubu skript nemění. Bez identity se do Azure nepřihlásí.
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Lab 06 úklid" "$@"
IAC_RG="rg-iac-prod-weu-$SUF"

# Nejdřív role identity, jinak po smazání zůstane v IAM záznam „Identity not found“
PRINCIPAL_ID=$(az identity show -g "$IAC_RG" -n "mi-github-hubspoke-weu-$SUF" --query principalId -o tsv 2>/dev/null)
if [ -n "$PRINCIPAL_ID" ]; then
  for id in $(az role assignment list --all --query "[?principalId=='$PRINCIPAL_ID'].id" -o tsv); do
    smaz "přiřazení role identity pro GitHub" az role assignment delete --ids "$id"
  done
fi
smaz_rg "$IAC_RG"
for env in prod dev; do
  for app in hub erp eshop data; do smaz_rg "rg-$app-$env-weu-$SUF"; done
done
uklid_souhrn
