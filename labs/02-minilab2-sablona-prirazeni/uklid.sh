#!/usr/bin/env bash
# Úklid Mini-labu 2. Bez --provest jen vypíše, co by smazal. Šablonu acme-rg-costcenter-modify nechá, používá ji Workshop 1.
#   bash labs/02-minilab2-sablona-prirazeni/uklid.sh s01
#   bash labs/02-minilab2-sablona-prirazeni/uklid.sh s01 --provest
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Úklid Mini-labu 2" "$@"
SCOPE="/subscriptions/$SUB_ID"; A="owner-tag-$SUF"

if [ -n "$(az policy remediation show --name "rem-owner-$SUF" -g "rg-old-$SUF" --query name -o tsv 2>/dev/null)" ]; then
  smaz "záznam nápravy rem-owner-$SUF" az policy remediation delete --name "rem-owner-$SUF" -g "rg-old-$SUF" -o none
fi
MI=$(az policy assignment show --name "$A" --scope "$SCOPE" --query identity.principalId -o tsv 2>/dev/null)
if [ -n "$MI" ]; then
  # nejdřív role identity, po smazaném přiřazení by zůstala osiřelá
  for id in $(az role assignment list --scope "$SCOPE" --fill-principal-name false --query "[?principalId=='$MI'].id" -o tsv); do
    smaz "role identity přiřazení $A" az role assignment delete --ids "$id"
  done
  smaz "přiřazení politiky $A" az policy assignment delete --name "$A" --scope "$SCOPE"
else
  info "přiřazení $A neexistuje"
fi
for rg in "rg-old-$SUF" "rg-test-$SUF"; do smaz_rg "$rg"; done
uklid_souhrn
