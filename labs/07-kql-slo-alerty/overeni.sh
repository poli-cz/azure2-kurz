#!/usr/bin/env bash
# Mini-lab 7: ověří workspace, dotazy SLI, action group, log search alert, processing rule a výsledek obou testů. Jen čte.
#   bash labs/07-kql-slo-alerty/overeni.sh s01
#   LAB_WS=law-sentinel-s02 LAB_RG=rg-sentinel-s02 bash labs/07-kql-slo-alerty/overeni.sh s01     sdílený workspace
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 7: KQL, SLO a alerty" "$@"

KOREN="$(cd "$(dirname "$0")/../.." && pwd)"
RG="${LAB_RG:-rg-sentinel-$SUF}"; WS="${LAB_WS:-law-sentinel-$SUF}"
ARM="https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$RG/providers"

# dotaz "KQL" "JMESPath"   pustí dotaz ve workspace a vrátí jednu hodnotu
dotaz() {
  az rest --method get --resource https://api.loganalytics.io \
    --url "https://api.loganalytics.io/v1/workspaces/$WSID/query" \
    --url-parameters "query=$1" --query "$2" -o tsv 2>/dev/null
}

echo "-- Výchozí stav"
WSID=$(az monitor log-analytics workspace show -g "$RG" -n "$WS" --query customerId -o tsv 2>/dev/null)
over_neprazdne "workspace $WS existuje" "$WSID" "dokončete krok 1 Workshopu 2 (labs/05-workshop2-sentinel.md)"
if [ -n "$WSID" ]; then
  N=$(dotaz "AzureActivity | where TimeGenerated > ago(1d) | count" "tables[0].rows[0][0]")
  over_aspon "Activity log teče do workspace (záznamy za 24 hodin)" "$N" 1 "zkontrolujte konektor Azure Activity z Workshopu 2, první data dorazí za 3 až 20 minut"
fi

echo "-- SLI a error budget"
if [ -n "$WSID" ]; then
  KQL=$(cat "$KOREN/observability/slo-sli-errorbudget.kql")
  over_rovno "dotaz SLI vrátí 99.97" "$(dotaz "$KQL" "tables[0].rows[0][2]")" "99.97" "spusťte v Logs nezměněný observability/slo-sli-errorbudget.kql"
  SPOTREBA=$(dotaz "$KQL" "tables[0].rows[0][4]")
  over_rovno "spotřeba error budgetu je 60 %" "${SPOTREBA%.0}" "60" "spusťte v Logs nezměněný observability/slo-sli-errorbudget.kql"
fi

echo "-- Action group a alert"
MAIL=$(az monitor action-group show -g "$RG" -n "ag-ops-$SUF" --query "emailReceivers[0].emailAddress" -o tsv 2>/dev/null)
over_neprazdne "action group ag-ops-$SUF má e-mailového příjemce" "$MAIL" "krok 1 zadání, typ oznámení Email/SMS message/Push/Voice"
PRAVIDLO="$ARM/Microsoft.Insights/scheduledQueryRules/alr-delete-$SUF?api-version=2023-12-01"
over_rovno "alert alr-delete-$SUF je zapnutý" "$(az rest --method get --url "$PRAVIDLO" --query properties.enabled -o tsv 2>/dev/null)" "true" "krok 2 zadání"
A=$(az rest --method get --url "$PRAVIDLO" --query "length(properties.actions.actionGroups[?contains(@, 'ag-ops-$SUF')])" -o tsv 2>/dev/null)
over_aspon "alert volá action group ag-ops-$SUF" "$A" 1 "v pravidle záložka Actions, Select action groups"
OKNO=$(az rest --method get --url "$PRAVIDLO" --query properties.windowSize -o tsv 2>/dev/null)
over_rovno "alert hledá v posledních 30 minutách" "$OKNO" "PT30M" "Aggregation granularity nastavte na 30 minutes, Activity log se zpožďuje až o 20 minut"

echo "-- Alert processing rule"
APR="$ARM/Microsoft.AlertsManagement/actionRules/apr-udrzba-$SUF?api-version=2021-08-08"
over_rovno "apr-udrzba-$SUF je zapnutá" "$(az rest --method get --url "$APR" --query properties.enabled -o tsv 2>/dev/null)" "true" "krok 3 zadání"
over_rovno "apr-udrzba-$SUF odebírá action groups" "$(az rest --method get --url "$APR" --query "properties.actions[0].actionType" -o tsv 2>/dev/null)" "RemoveAllActionGroups" "v Rule settings vyberte Suppress notifications"
OD=$(az rest --method get --url "$APR" --query properties.schedule.effectiveFrom -o tsv 2>/dev/null)
if [ -n "$OD" ]; then info "okno údržby začíná $OD ($(az rest --method get --url "$APR" --query properties.schedule.timeZone -o tsv 2>/dev/null))"; fi

echo "-- Výsledek testů (alerty za posledních 24 hodin, Azure Resource Graph)"
# vystrelene "další podmínka"   počet alertů pravidla alr-delete
vystrelene() {
  az rest --method post --url "https://management.azure.com/providers/Microsoft.ResourceGraph/resources?api-version=2022-10-01" \
    --body "{\"subscriptions\":[\"$SUB_ID\"],\"query\":\"alertsmanagementresources | where type =~ 'microsoft.alertsmanagement/alerts' | extend e = properties.essentials | where tostring(e.alertRule) endswith 'alr-delete-$SUF' and todatetime(e.startDateTime) > ago(1d) $1 | summarize n = count()\"}" \
    --query "data[0].n" -o tsv 2>/dev/null
}
over_aspon "první test: alert vystřelil a poslal oznámení" "$(vystrelene "and tostring(e.actionStatus.isSuppressed) =~ 'false'")" 1 "smažte rg-test-$SUF (krok 4) a počkejte až 25 minut"
over_aspon "druhý test: alert vystřelil v okně údržby bez oznámení" "$(vystrelene "and tostring(e.actionStatus.isSuppressed) =~ 'true'")" 1 "zopakujte test až po začátku okna údržby (krok 11)"
info "e-maily skript nevidí, zkontrolujte schránku ${MAIL:-z action group}: po prvním testu e-mail přišel, po druhém ne"

lab_souhrn
