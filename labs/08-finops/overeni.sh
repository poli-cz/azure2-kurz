#!/usr/bin/env bash
# Mini-lab 8: ověří tagy resource group, dědění tagu, action group a budget. Jen čte.
#   bash labs/08-finops/overeni.sh s01
#   LAB_BEZ_BUDGETU=1 bash labs/08-finops/overeni.sh s01     nové předplatné, místo budgetu jste pustili simulaci
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 8: Náklady pod kontrolou" "$@"

RG="rg-finops-$SUF"
ARM="https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$RG/providers"

echo "-- Tagy"
for t in CostCenter Owner Environment Application DataClass; do
  over_neprazdne "$RG má tag $t" "$(az group show -n "$RG" --query "tags.$t" -o tsv 2>/dev/null)" \
    "krok 1 zadání, nebo az group update -n $RG --set tags.$t=hodnota"
done
APP=$(az group show -n "$RG" --query tags.Application -o tsv 2>/dev/null)
ST=$(az storage account list -g "$RG" --query "[?!contains(name, 'exp')] | [0].name" -o tsv 2>/dev/null)
over_neprazdne "storage account bez vlastních tagů existuje" "$ST" "krok 4 zadání"
if [ -n "$ST" ]; then
  over_rovno "$ST zdědil Application z resource group" \
    "$(az storage account show -n "$ST" -g "$RG" --query tags.Application -o tsv 2>/dev/null)" "${APP:-eshop}" \
    "účet vznikl dřív, než přiřazení začalo platit; smažte ho a vytvořte znovu, nebo spusťte úlohu nápravy"
fi

echo "-- Action group a budget"
MAIL=$(az monitor action-group show -g "$RG" -n "ag-finops-$SUF" --query "emailReceivers[0].emailAddress" -o tsv 2>/dev/null)
over_neprazdne "action group ag-finops-$SUF má e-mailového příjemce" "$MAIL" "krok 3 zadání, typ oznámení Email/SMS message/Push/Voice"
if [ "${LAB_BEZ_BUDGETU:-0}" = 1 ]; then
  info "budget vynechán (nové předplatné), místo něj platí výstup finops/budget/simulace.py"
else
  B="$ARM/Microsoft.Consumption/budgets/budget-finops-$SUF?api-version=2024-08-01"
  CASTKA=$(az rest --method get --url "$B" --query properties.amount -o tsv 2>/dev/null)
  over_neprazdne "budget budget-finops-$SUF existuje" "$CASTKA" \
    "krok 3 zadání; u předplatného mladšího 48 hodin použijte náhradní postup a spusťte skript s LAB_BEZ_BUDGETU=1"
  if [ -n "$CASTKA" ]; then
    over_aspon "budget má tři prahy" "$(az rest --method get --url "$B" --query "length(values(properties.notifications))" -o tsv 2>/dev/null)" 3 \
      "doplňte Actual 50 %, Actual 100 % a Forecasted 100 %"
    over_aspon "práh 100 % volá action group" \
      "$(az rest --method get --url "$B" --query "length(values(properties.notifications)[].contactGroups[])" -o tsv 2>/dev/null)" 1 \
      "v budgetu otevřete Alert conditions a u Actual 100 % vyberte ag-finops-$SUF"
  fi
fi

info "výsledek kalkulačky skript nevidí, zkontrolujte, že vypsala bod zvratu rezervace"
lab_souhrn
