#!/usr/bin/env bash
# Mini-lab 7: smaže alert, processing rules, action group a testovací resource group. Workspace a Sentinel nechá.
#   bash labs/07-kql-slo-alerty/uklid.sh s01               vypíše, co by smazal
#   bash labs/07-kql-slo-alerty/uklid.sh s01 --provest     opravdu maže
#   LAB_RG=rg-sentinel-s02 bash labs/07-kql-slo-alerty/uklid.sh s01     zdroje ve sdílené resource group
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Úklid mini-labu 7" "$@"

RG="${LAB_RG:-rg-sentinel-$SUF}"
ARM="https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$RG/providers"

# smaz_rest "popis" URL   smaže prostředek, jen pokud existuje
smaz_rest() {
  if az rest --method get --url "$2" --output none 2>/dev/null; then smaz "$1" az rest --method delete --url "$2"
  else info "$1 neexistuje, není co mazat"; fi
}

smaz_rest "log search alert alr-delete-$SUF" "$ARM/Microsoft.Insights/scheduledQueryRules/alr-delete-$SUF?api-version=2023-12-01"
smaz_rest "processing rule apr-udrzba-$SUF" "$ARM/Microsoft.AlertsManagement/actionRules/apr-udrzba-$SUF?api-version=2021-08-08"
smaz_rest "processing rule apr-sev01-$SUF" "$ARM/Microsoft.AlertsManagement/actionRules/apr-sev01-$SUF?api-version=2021-08-08"
if [ -n "$(az monitor action-group list -g "$RG" --query "[?name=='ag-ops-$SUF'].name" -o tsv 2>/dev/null)" ]; then
  smaz "action group ag-ops-$SUF" az monitor action-group delete -g "$RG" -n "ag-ops-$SUF"
else info "action group ag-ops-$SUF neexistuje, není co mazat"; fi
smaz_rg "rg-test-$SUF"
info "workspace v $RG zůstává, patří Workshopu 2"
info "pokud jste zkoušeli i observability/terraform, jeho lokální stav (terraform.tfstate) je po úklidu neplatný, smažte ho"

uklid_souhrn
