#!/usr/bin/env bash
# Workshop 2: projde řetězec od Activity logu po komentář playbooku a u každého článku vypíše OK nebo CHYBA. Jen čte.
#   bash labs/05-workshop2-sentinel/overeni.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Workshop 2, Sentinel" "$@"
. "$(dirname "$0")/spolecne.sh"

echo "Krok 1: workspace a Sentinel"
ws_cid=$(az monitor log-analytics workspace show -g "$RG" -n "$LAW" --query customerId -o tsv 2>/dev/null)
over_neprazdne "workspace $LAW existuje" "$ws_cid" "krok 1 zadání, az monitor log-analytics workspace create v $RG, region West Europe"
if [ -z "$ws_cid" ]; then info "bez workspace nemá smysl pokračovat"; lab_souhrn; exit 1; fi
sentinel=$(az rest --method get --url "$SI/onboardingStates/default?$SI_API" --query name -o tsv 2>/dev/null)
over_neprazdne "na workspace je zapnutý Microsoft Sentinel" "$sentinel" "krok 1 zadání, az rest --method put na onboardingStates/default"

echo "Krok 2: konektor Azure Activity"
nastaveni=$(activity_nastaveni | tr '\n' ' ')
over_neprazdne "Activity log předplatného teče do $LAW" "$nastaveni" \
  "krok 2 zadání, az monitor diagnostic-settings subscription create -n az2-activity-$SUF"
# dotaz do workspace přes REST, rozšíření az monitor log-analytics query není potřeba
dotaz() {
  az rest --method post --resource https://api.loganalytics.io --url "https://api.loganalytics.io/v1/workspaces/$ws_cid/query" \
    --body "{\"query\":\"$1\"}" --query "tables[0].rows[0][0]" -o tsv 2>/dev/null
}
n=$(dotaz "AzureActivity | where TimeGenerated > ago(1d) | count")
over_aspon "tabulka AzureActivity má záznamy" "$n" 1 "první data chodí 3 až 20 minut po připojení, chvíli počkejte"
n=$(dotaz "AzureActivity | where TimeGenerated > ago(1d) | where OperationNameValue =~ 'MICROSOFT.NETWORK/NETWORKSECURITYGROUPS/SECURITYRULES/WRITE' | count")
over_aspon "dorazila testovací změna NSG" "$n" 1 "vytvořte pravidlo v $NSG (krok 6) a počkejte až 20 minut"

echo "Krok 3: analytické pravidlo"
zap=$(az rest --method get --url "$SI/alertRules?$SI_API" \
  --query "length(value[?kind=='Scheduled'] | [?properties.enabled && starts_with(properties.displayName, 'AZ2')])" -o tsv 2>/dev/null)
over_aspon "je zapnuté pravidlo AZ2 typu Scheduled" "$zap" 1 "krok 3 zadání, az rest --method put na alertRules/$RULE_ID s tělem sentinel/az/pravidlo-nsg.json"

echo "Krok 4: playbook a jeho oprávnění"
pb_id=$(az resource show -g "$RG" -n "$PB" --resource-type Microsoft.Logic/workflows --query identity.principalId -o tsv 2>/dev/null)
over_neprazdne "playbook $PB má managed identity" "$pb_id" "krok 4 zadání, playbook z těla sentinel/az/playbook.json má identity SystemAssigned"
role_rg() {  # role_rg <GUID role> [principalId]   počet přiřazení role, která platí na resource group
  az rest --method get --url "$RG_ID/providers/Microsoft.Authorization/roleAssignments?api-version=2022-04-01" \
    --query "length(value[?ends_with(properties.roleDefinitionId, '$1') && contains(properties.principalId, '${2:-}')])" -o tsv 2>/dev/null
}
n=0; if [ -n "$pb_id" ]; then n=$(role_rg "$ROLE_RESPONDER" "$pb_id"); fi
over_aspon "identita playbooku má roli Microsoft Sentinel Responder" "$n" 1 "bez role skončí komentář chybou 403, krok 4 zadání, az role assignment create … Microsoft Sentinel Responder"
n=$(role_rg "$ROLE_AUTOMATION")
over_aspon "Sentinel smí playbook spustit (Playbook permissions)" "$n" 1 "krok 4 zadání, role Microsoft Sentinel Automation Contributor pro Azure Security Insights na $RG"

echo "Krok 5: automation rule"
n=$(az rest --method get --url "$SI/automationRules?$SI_API" \
  --query "length(value[?properties.triggeringLogic.isEnabled && properties.actions[?actionType=='RunPlaybook']])" -o tsv 2>/dev/null)
over_aspon "zapnutá automation rule spouští playbook" "$n" 1 "krok 5 zadání, az rest --method put na automationRules/$AUTO_ID"

echo "Krok 6: incident a reakce"
inc=$(az rest --method get --url "$SI/incidents?$SI_API" \
  --query "value[?properties.labels[?labelName=='az2-nsg-mgmt-port']] | [0].name" -o tsv 2>/dev/null)
over_neprazdne "existuje incident s tagem az2-nsg-mgmt-port" "$inc" \
  "incident přijde 10 až 25 minut po změně NSG, bez tagu zkontrolujte podmínku automation rule"
if [ -n "$inc" ]; then
  n=$(az rest --method get --url "$SI/incidents/$inc/comments?$SI_API" --query "length(value)" -o tsv 2>/dev/null)
  over_aspon "incident má komentář od playbooku" "$n" 1 "Logic App › Runs history, 403 znamená chybějící roli Responder"
  druhy=$(az rest --method post --url "$SI/incidents/$inc/entities?$SI_API" --query "metaData[].entityKind" -o tsv 2>/dev/null | sort | tr '\n' ' ')
  n=0; for d in Account Ip AzureResource; do case " $druhy" in *" $d "*) n=$((n + 1)) ;; esac; done
  over_aspon "incident má entity Account, IP a Azure resource" "$n" 3 "doplňte Entity mapping v pravidle a vyvolejte nový incident"
fi
beh=$(az rest --method get --url "$RG_ID/providers/Microsoft.Logic/workflows/$PB/runs?api-version=2016-06-01" \
  --query "length(value[?properties.status=='Succeeded'])" -o tsv 2>/dev/null)
over_aspon "playbook aspoň jednou doběhl ve stavu Succeeded" "$beh" 1 "Logic App › Overview › Runs history, neúspěšný běh opakujte tlačítkem Resubmit"
lab_souhrn
