#!/usr/bin/env bash
# Mini-lab 8, hotové řešení jedním během, stejnými příkazy az jako kroky 1–4 zadání: resource group s tagy, dědění
# tagu (Azure Policy), action group, budget se třemi prahy (az rest, protože az consumption budget neumí práh
# Forecasted) a storage account bez tagů. Hodí se, když vám dojde čas, nebo lektorovi na zkoušku. Trvá asi 7 minut,
# z toho 5 minut čeká na politiku. Lze pustit opakovaně. Když budget na novém předplatném ještě nejde založit, skript
# vypíše proč a pokračuje bez něj. Export nákladů (Pro zájemce) zakládá Terraform ve finops/terraform, ne tento skript.
#   LAB_EMAIL=vas.email@example.com bash labs/08-finops/nasad.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 8, hotové řešení" "$@"

RG="rg-finops-$SUF"; LOC=westeurope; ST="stfinops$SUF"; NEJDE=""
if [ -z "${LAB_EMAIL:-}" ]; then echo "Chybí e-mail: LAB_EMAIL=vas.email@example.com bash $0 $SUF" >&2; exit 2; fi
MAIL="$LAB_EMAIL"

echo "1/4 resource group $RG s povinnými tagy"
az group create -n "$RG" -l "$LOC" -o none \
  --tags CostCenter=CC-ESHOP Owner=eshop@acmesoft.example Environment=dev Application=eshop DataClass=internal || exit 1
RGID=$(az group show -n "$RG" --query id -o tsv)

echo "2/4 dědění tagu Application (Inherit a tag from the resource group if missing)"
if az policy assignment show -n "inherit-app-$SUF" --scope "$RGID" -o none 2>/dev/null; then
  info "přiřazení inherit-app-$SUF už existuje"
else
  az policy assignment create --name "inherit-app-$SUF" --scope "$RGID" \
    --policy ea3f2387-9b95-492a-a190-fcdc54f7b070 \
    --params '{"tagName":{"value":"Application"}}' \
    --mi-system-assigned --location "$LOC" --role Contributor --identity-scope "$RGID" -o none || exit 1
fi

echo "3/4 action group a budget se třemi prahy"
AG=$(az monitor action-group create -g "$RG" -n "ag-finops-$SUF" --short-name "finops$SUF" \
  --action email vlastnik "$MAIL" --query id -o tsv) || exit 1
BODY=$(mktemp)
cat > "$BODY" <<JSON
{"properties":{"category":"Cost","amount":10,"timeGrain":"Monthly",
 "timePeriod":{"startDate":"$(date +%Y-%m-01)T00:00:00Z"},
 "notifications":{
  "actual50":{"enabled":true,"operator":"GreaterThanOrEqualTo","threshold":50,"thresholdType":"Actual","contactEmails":["$MAIL"]},
  "actual100":{"enabled":true,"operator":"GreaterThanOrEqualTo","threshold":100,"thresholdType":"Actual","contactEmails":["$MAIL"],"contactGroups":["$AG"]},
  "forecast100":{"enabled":true,"operator":"GreaterThanOrEqualTo","threshold":100,"thresholdType":"Forecasted","contactEmails":["$MAIL"]}}}}
JSON
if ! VYSTUP=$(az rest --method put --body "@$BODY" -o none \
  --url "https://management.azure.com$RGID/providers/Microsoft.Consumption/budgets/budget-finops-$SUF?api-version=2024-08-01" 2>&1); then
  NEJDE="budget"
  printf '%s\n' "$VYSTUP" | head -3 | cut -c1-300 | sed 's/^/       /'
  info "Budget se nepodařilo založit. Nejčastější důvod je předplatné mladší 48 hodin, pokračuji bez něj."
fi
rm -f "$BODY"

echo "4/4 storage account bez tagů"
if [ -n "$(az storage account list -g "$RG" --query "[?name=='$ST'].name" -o tsv 2>/dev/null)" ]; then
  info "$ST už existuje"
else
  info "čekám 5 minut, než přiřazení politiky začne platit"
  sleep "${LAB_CEKAT:-300}"
  az storage account create -n "$ST" -g "$RG" -l "$LOC" --sku Standard_LRS -o none || exit 1
fi

case "$NEJDE" in
  *budget*) echo "Hotovo bez budgetu. Ukázku jeho chování pustí python3 finops/budget/simulace.py, kontrolu LAB_BEZ_BUDGETU=1 bash labs/08-finops/overeni.sh $SUF" ;;
  *) echo "Hotovo, kontrolu pustí bash labs/08-finops/overeni.sh $SUF" ;;
esac
