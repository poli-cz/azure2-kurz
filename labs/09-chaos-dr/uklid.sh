#!/usr/bin/env bash
# Úklid Mini-labu 9: zastaví případný běžící experiment a smaže resource group cvičení.
#   bash labs/09-chaos-dr/uklid.sh s01              vypíše, co by smazal
#   bash labs/09-chaos-dr/uklid.sh s01 --provest    opravdu smaže
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Úklid Mini-labu 9" "$@"
RG="rg-chaos-$SUF"
EXP="https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$RG/providers/Microsoft.Chaos/experiments/exp-dns-$SUF"
bezi=$(az rest --method get --url "$EXP/executions?api-version=2024-01-01" \
  --query "length(value[?properties.stoppedAt==null])" -o tsv 2>/dev/null)
case "$bezi" in ''|0) ;; *) smaz "běh experimentu exp-dns-$SUF (zrušení)" az rest --method post --url "$EXP/cancel?api-version=2024-01-01" -o none ;; esac
smaz_rg "$RG"
uklid_souhrn
