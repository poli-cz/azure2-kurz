#!/usr/bin/env bash
# Mini-lab 8, hotové řešení jedním během: resource group s tagy, dědění tagu, action group s budgetem, export nákladů
# a storage account bez tagů. Hodí se, když vám dojde čas, nebo lektorovi na zkoušku. Trvá asi 8 minut, z toho
# 5 minut čeká na politiku. Lze pustit opakovaně. Když budget nebo export na novém předplatném ještě nejde založit,
# skript vypíše proč a pokračuje.
#   LAB_EMAIL=vas.email@example.com bash labs/08-finops/nasad.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 8, hotové řešení" "$@"

RG="rg-finops-$SUF"; ST="stfinops$SUF"; NEJDE=""
KOREN="$(cd "$(dirname "$0")/../.." && pwd)"
ARM="https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$RG/providers"
if [ -z "${LAB_EMAIL:-}" ]; then echo "Chybí e-mail: LAB_EMAIL=vas.email@example.com bash $0 $SUF" >&2; exit 2; fi

existuje() { [ -n "$(az rest --method get --url "$ARM/$1" --query name -o tsv 2>/dev/null)" ]; }

# nasad název šablona parametry…   nasadí Bicep do resource group, při chybě vypíše důvod a vrátí 1
nasad() {
  local nazev="$1" sablona="$2" vystup; shift 2
  if vystup=$(az deployment group create -g "$RG" -n "$nazev-$SUF" -f "$KOREN/finops/$sablona" -p suffix="$SUF" "$@" -o none 2>&1); then return 0; fi
  printf '%s\n' "$vystup" | grep -v '^WARNING' | cut -c1-600 | head -5 | sed 's/^/       /'
  return 1
}

echo "1/5 resource group $RG s povinnými tagy"
az group create -n "$RG" -l westeurope -o none \
  --tags CostCenter=CC-ESHOP Owner=eshop@acmesoft.example Environment=dev Application=eshop DataClass=internal || exit 1

echo "2/5 dědění tagu Application"
nasad lab08-tag policy/assign-inherit-tag.bicep || exit 1

echo "3/5 action group a budget"
if existuje "Microsoft.Consumption/budgets/budget-finops-$SUF?api-version=2024-08-01"; then
  info "budget-finops-$SUF už existuje"
elif ! nasad lab08-budget budget/main.bicep email="$LAB_EMAIL" amount=10; then
  NEJDE="budget"
  info "Budget se nepodařilo založit. Nejčastější důvod je předplatné mladší 48 hodin, pokračuji jen s action group."
  nasad lab08-ag budget/main.bicep email="$LAB_EMAIL" createBudget=false || exit 1
fi

echo "4/5 denní export nákladů (Pro zájemce)"
if existuje "Microsoft.CostManagement/exports/focus-daily-$SUF?api-version=2025-03-01"; then STAV="hotovo"
else STAV=$(az provider show -n Microsoft.CostManagementExports --query registrationState -o tsv 2>/dev/null); fi
if [ "$STAV" = "hotovo" ]; then info "focus-daily-$SUF už existuje"
elif [ "$STAV" != "Registered" ]; then
  NEJDE="$NEJDE export"
  info "Provider Microsoft.CostManagementExports není registrovaný (stav: ${STAV:-neznámý}), export vynechávám."
  info "Registrace: az provider register -n Microsoft.CostManagementExports, potom pusťte skript znovu."
elif ! nasad lab08-export export/export.bicep; then
  NEJDE="$NEJDE export"
  info "Export se nepodařilo založit, předplatné může být mladší 48 hodin nebo smlouva nepodporuje formát FOCUS."
fi

echo "5/5 storage account bez tagů"
if [ -n "$(az storage account list -g "$RG" --query "[?name=='$ST'].name" -o tsv 2>/dev/null)" ]; then
  info "$ST už existuje"
else
  info "čekám 5 minut, než přiřazení politiky začne platit"
  sleep "${LAB_CEKAT:-300}"
  az storage account create -n "$ST" -g "$RG" -l westeurope --sku Standard_LRS -o none || exit 1
fi

case "$NEJDE" in
  *budget*) echo "Hotovo bez budgetu. Ukázku jeho chování pustí python3 finops/budget/simulace.py, kontrolu LAB_BEZ_BUDGETU=1 bash labs/08-finops/overeni.sh $SUF" ;;
  *) echo "Hotovo, kontrolu pustí bash labs/08-finops/overeni.sh $SUF" ;;
esac
