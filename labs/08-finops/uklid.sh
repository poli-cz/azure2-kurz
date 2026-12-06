#!/usr/bin/env bash
# Mini-lab 8: smaže budget a export na resource group rg-finops-sXX, potom celou skupinu a nakonec místní stav
# Terraformu ve finops/terraform, aby další terraform apply začínal od nuly.
# Budgety na předplatném (patří lektorovi) skript nečte ani nemaže.
#   bash labs/08-finops/uklid.sh s01               vypíše, co by smazal
#   bash labs/08-finops/uklid.sh s01 --provest     opravdu maže
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Úklid mini-labu 8" "$@"

RG="rg-finops-$SUF"
ARM="https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$RG/providers"

# smaz_rest "popis" URL   smaže prostředek, jen pokud existuje
smaz_rest() {
  if az rest --method get --url "$2" --output none 2>/dev/null; then smaz "$1" az rest --method delete --url "$2"
  else info "$1 neexistuje, není co mazat"; fi
}

smaz_rest "budget budget-finops-$SUF" "$ARM/Microsoft.Consumption/budgets/budget-finops-$SUF?api-version=2024-08-01"
smaz_rest "export focus-daily-$SUF" "$ARM/Microsoft.CostManagement/exports/focus-daily-$SUF?api-version=2025-03-01"
smaz_rg "$RG"
TF="$(cd "$(dirname "$0")/../../finops/terraform" && pwd)"
if [ -f "$TF/terraform.tfstate" ]; then smaz "místní stav Terraformu v $TF" rm -f "$TF/terraform.tfstate" "$TF/terraform.tfstate.backup"
else info "místní stav Terraformu neexistuje, není co mazat"; fi

uklid_souhrn
