#!/usr/bin/env bash
# Postaví celý Workshop 2 stejnými příkazy az jako zadání (hotové řešení). Hodí se, když vám ve workshopu dojde čas,
# nebo lektorovi na zkoušku. Skript můžete pustit opakovaně, příkazy PUT zdroj jen přepíšou na stejný stav.
#   bash labs/05-workshop2-sentinel/nasad.sh s01
# Těla požadavků jsou ve složce sentinel/az. Varianta jako kód (Terraform) je v sentinel/terraform.
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Workshop 2, hotové řešení" "$@"
. "$(dirname "$0")/spolecne.sh"
konec() { echo "CHYBA  $1" >&2; exit 1; }
TENANT=$(az account show --query tenantId -o tsv)
LOC=westeurope

echo "1/6 resource group, workspace $LAW a Microsoft Sentinel"
az group create -n "$RG" -l "$LOC" -o none \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal || konec "resource group se nepodařilo vytvořit"
az monitor log-analytics workspace create -g "$RG" -n "$LAW" -l "$LOC" --retention-time 90 -o none || konec "workspace se nepodařilo vytvořit"
az rest --method put --url "$SI/onboardingStates/default?$SI_API" --body '{"properties":{}}' -o none || konec "Sentinel se nepodařilo zapnout"

echo "2/6 Activity log předplatného do $LAW"
# předplatné má nejvýš 5 diagnostic settings, když Activity log do workspace už teče, druhé nastavení nezakládáme
if [ -n "$(activity_nastaveni)" ]; then info "Activity log už do $LAW teče, nastavení nezakládám"
else
  az monitor diagnostic-settings subscription create -n "az2-activity-$SUF" --location "$LOC" --workspace "$WS_ID" \
    --logs "@$AZ_DIR/activity-logs.json" -o none || konec "diagnostic setting předplatného se nepodařilo založit"
fi

echo "3/6 analytické pravidlo AZ2 – NSG otevírá port správy z internetu"
az rest --method put --url "$SI/alertRules/$RULE_ID?$SI_API" --body "@$AZ_DIR/pravidlo-nsg.json" -o none || konec "pravidlo se nepodařilo založit"

echo "4/6 playbook $PB a jeho oprávnění"
az rest --method put --url "$RG_ID/providers/Microsoft.Web/connections/azuresentinel-$PB?api-version=2016-06-01" \
  --body "$(telo pripojeni.json)" -o none || konec "připojení playbooku se nepodařilo založit"
PID=$(az rest --method put --url "$RG_ID/providers/Microsoft.Logic/workflows/$PB?api-version=2019-05-01" \
  --body "$(telo playbook.json)" --query identity.principalId -o tsv) || konec "playbook se nepodařilo založit"
[ -n "$PID" ] || konec "playbook nemá managed identity, v těle sentinel/az/playbook.json chybí identity SystemAssigned"
prirad() {  # prirad <objectId> <role>: přidělí roli na resource group, pokud ji identita ještě nemá
  if [ -z "$(az role assignment list --assignee "$1" --role "$2" --scope "$RG_ID" --query "[0].id" -o tsv 2>/dev/null)" ]; then
    az role assignment create --assignee-object-id "$1" --assignee-principal-type ServicePrincipal --role "$2" --scope "$RG_ID" -o none \
      || konec "roli $2 se nepodařilo přidělit"
  fi
}
prirad "$PID" "Microsoft Sentinel Responder"
# service principal Azure Security Insights, za který Sentinel spouští playbooky (Playbook permissions v portálu)
SID=$(az ad sp show --id 98785600-1bb7-4fb9-b9fa-19afe2c8a360 --query id -o tsv 2>/dev/null)
if [ -z "$SID" ]; then konec "service principal Azure Security Insights v tenantu není. Zaregistrujte provider (az provider register -n Microsoft.SecurityInsights) a za pár minut skript pusťte znovu"; fi
prirad "$SID" "Microsoft Sentinel Automation Contributor"

echo "5/6 automation rule, tag a spuštění playbooku"
pokus=1
# první pokus může narazit na roli, která se ještě nepropsala
until az rest --method put --url "$SI/automationRules/$AUTO_ID?$SI_API" --body "$(telo automation-rule.json)" -o none; do
  if [ "$pokus" -ge 3 ]; then konec "automation rule se nepodařilo založit ani na třetí pokus, přečtěte chybu výše"; fi
  pokus=$((pokus + 1)); echo "      zkouším znovu za minutu ($pokus/3)"; sleep 60
done

echo "6/6 testovací změna, NSG $NSG s portem 3389 z internetu"
az network nsg create -g "$RG" -n "$NSG" -l "$LOC" -o none || konec "NSG se nepodařilo vytvořit"
az network nsg rule create -g "$RG" --nsg-name "$NSG" -n allow-rdp-internet --priority 100 --direction Inbound --access Allow \
  --protocol Tcp --source-address-prefixes Internet --destination-port-ranges 3389 -o none || konec "pravidlo NSG se nepodařilo vytvořit"
echo "-- hotovo. Nové napojení Activity logu začne posílat data až za několik minut a první změnu může minout."
echo "   Za 15 minut proto změnu zopakujte:"
echo "   az network nsg rule update -g $RG --nsg-name $NSG -n allow-rdp-internet --priority 110"
echo "   Za dalších 10 až 25 minut spusťte: bash labs/05-workshop2-sentinel/overeni.sh $SUF"
