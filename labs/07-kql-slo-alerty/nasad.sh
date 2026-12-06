#!/usr/bin/env bash
# Mini-lab 7, hotové řešení jedním během: action group, log search alert, okno údržby a první test smazáním resource group.
# Hodí se, když vám dojde čas, nebo lektorovi na zkoušku. Alert hlídá mazání provedené účtem, pod kterým jste přihlášení.
#   LAB_EMAIL=vas.email@example.com bash labs/07-kql-slo-alerty/nasad.sh s01
#   LAB_RG=rg-sentinel-s02 LAB_WS=law-sentinel-s02 LAB_EMAIL=… bash labs/07-kql-slo-alerty/nasad.sh s01     sdílený workspace
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 7, hotové řešení" "$@"

RG="${LAB_RG:-rg-sentinel-$SUF}"; WS="${LAB_WS:-law-sentinel-$SUF}"
KOREN="$(cd "$(dirname "$0")/../.." && pwd)"
if [ -z "${LAB_EMAIL:-}" ]; then echo "Chybí e-mail: LAB_EMAIL=vas.email@example.com bash $0 $SUF" >&2; exit 2; fi
UCET=$(az account show --query user.name -o tsv)

echo "1/2 action group, alert a okno údržby v $RG (alert hlídá účet $UCET), stejné příkazy jako kroky 1 až 3 zadání"
WS_ID=$(az monitor log-analytics workspace show -g "$RG" -n "$WS" --query id -o tsv) || { echo "Workspace $WS v $RG neexistuje" >&2; exit 1; }
az extension add -n scheduled-query --only-show-errors
az extension add -n alertsmanagement --only-show-errors
AG_ID=$(az monitor action-group create -g "$RG" -n "ag-ops-$SUF" --short-name "ops-$SUF" \
  --action email oncall "$LAB_EMAIL" usecommonalertschema --query id -o tsv) || exit 1
KQL=$(grep -v '^//' "$KOREN/kql/07-alert-delete.kql" | sed "s/student01@/${UCET%%@*}@/" | tr '\n' ' ')
az monitor scheduled-query create -g "$RG" -n "alr-delete-$SUF" --scopes "$WS_ID" \
  --condition "count 'Q1' > 0" --condition-query Q1="$KQL" \
  --window-size 30m --evaluation-frequency 5m \
  --severity 3 --auto-mitigate false --action-groups "$AG_ID" -o none || exit 1
OD=$(date -u -d '+35 min' '+%Y-%m-%d %H:%M:%S'); DO=$(date -u -d '+3 hours' '+%Y-%m-%d %H:%M:%S')
az monitor alert-processing-rule create -g "$RG" -n "apr-udrzba-$SUF" \
  --scopes "$(az group show -n "$RG" --query id -o tsv)" --rule-type RemoveAllActionGroups \
  --filter-alert-rule-name Equals "alr-delete-$SUF" \
  --schedule-start-datetime "$OD" --schedule-end-datetime "$DO" --schedule-time-zone UTC -o none || exit 1

echo "2/2 první test, založení a smazání rg-test-$SUF"
az group create -n "rg-test-$SUF" -l westeurope -o none \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal || exit 1
az group delete -n "rg-test-$SUF" --yes || exit 1

echo "Hotovo. E-mail čekejte za 5 až 25 minut, okno údržby začne za 35 minut. Potom rg-test-$SUF znovu založte a smažte (krok 11 zadání) a spusťte overeni.sh."
