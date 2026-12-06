#!/usr/bin/env bash
# Úklid Mini-labu 4: smaže zdroje z priprava.sh a vrátí na Off placené plány Defender, které někdo omylem zapnul.
#   bash labs/04-defender/uklid.sh s01              vypíše, co by změnil
#   bash labs/04-defender/uklid.sh s01 --provest    smaže zdroje a vypne placené plány
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Úklid Mini-labu 4" "$@"
case "$SUB_NAME" in
  AZURE-TRAIN-*) ;;
  *) echo "Předplatné $SUB_NAME není tréninkové (AZURE-TRAIN-XX). Plány Defender tu mohou být zapnuté záměrně, končím." >&2; exit 2 ;;
esac

RG="rg-defender-$SUF"; KV="kv-dfc-$SUF-$(printf '%s' "$SUB_ID" | cut -c1-6)"
if az keyvault show -n "$KV" -g "$RG" -o none 2>/dev/null; then
  smaz "Key Vault $KV" az keyvault delete -n "$KV" -g "$RG" -o none
  smaz "Key Vault $KV natrvalo, aby šel název použít znovu" az keyvault purge -n "$KV" -l westeurope -o none
fi
smaz_rg "$RG"

placene=$(az rest --method get --url "/subscriptions/$SUB_ID/providers/Microsoft.Security/pricings?api-version=2024-01-01" \
  --query "value[?properties.pricingTier=='Standard' && name!='FoundationalCspm' && name!='Discovery'].name" -o tsv 2>/dev/null)
if [ -z "$placene" ]; then info "žádný placený plán Defender není zapnutý"; fi
for plan in $placene; do
  smaz "placený plán Defender $plan (přepnutí na Off)" az security pricing create -n "$plan" --tier Free -o none
done
if [ "$LAB_PROVEST" -eq 0 ]; then echo "-- dry-run, nic se nezměnilo. Ostrý běh: přidejte --provest"; else echo "-- hotovo"; fi
