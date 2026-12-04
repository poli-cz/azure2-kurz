#!/usr/bin/env bash
# Postaví celý Workshop 2 z kódu jedním během (hotové řešení). Hodí se, když vám ve workshopu dojde čas, nebo lektorovi na zkoušku.
#   bash labs/05-workshop2-sentinel/nasad.sh s01
# Vytvoří resource group, workspace se Sentinelem, pravidlo, playbook s rolemi, automation rule, napojení Activity logu a testovací NSG.
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Workshop 2, hotové řešení" "$@"
. "$(dirname "$0")/spolecne.sh"
KOD="$(cd "$(dirname "$0")/../../sentinel" && pwd)"
konec() { echo "CHYBA  $1" >&2; exit 1; }

echo "1/5 resource group $RG"
az group create -n "$RG" -l westeurope -o none \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal || konec "resource group se nepodařilo vytvořit"

echo "2/5 oprávnění Sentinelu spouštět playbooky v $RG"
# service principal Azure Security Insights, za který Sentinel spouští playbooky
sid=$(az ad sp show --id 98785600-1bb7-4fb9-b9fa-19afe2c8a360 --query id -o tsv 2>/dev/null)
if [ -z "$sid" ]; then sid=$(az ad sp list --display-name "Azure Security Insights" --query "[0].id" -o tsv 2>/dev/null); fi
if [ -z "$sid" ]; then konec "service principal Azure Security Insights v tenantu není. Zaregistrujte provider (az provider register -n Microsoft.SecurityInsights) a za pár minut skript pusťte znovu"; fi
az role assignment create --assignee-object-id "$sid" --assignee-principal-type ServicePrincipal \
  --role "$ROLE_AUTOMATION" --scope "$RG_ID" -o none || konec "roli Microsoft Sentinel Automation Contributor se nepodařilo přidělit"

echo "3/5 workspace, Sentinel, pravidlo, playbook a automation rule (asi 3 minuty)"
pokus=1
# první pokus může narazit na roli, která se ještě nepropsala. Šablona se dá pustit opakovaně.
until az deployment group create -g "$RG" -n "workshop2-$SUF" -f "$KOD/bicep/main.bicep" -p suffix="$SUF" -o none; do
  if [ "$pokus" -ge 3 ]; then konec "nasazení selhalo třikrát, podívejte se do resource group › Deployments"; fi
  pokus=$((pokus + 1)); echo "      zkouším znovu za minutu ($pokus/3)"; sleep 60
done

echo "4/5 Activity log předplatného do $LAW"
if [ -n "$(activity_nastaveni)" ]; then info "už je napojený"
else
  az deployment sub create -l westeurope -n "az2-activity-$SUF" -f "$KOD/bicep/activity-log.bicep" \
    -p workspaceId="$WS_ID" settingName="az2-activity-$SUF" -o none || konec "diagnostic setting se nepodařilo vytvořit"
fi

echo "5/5 testovací změna, NSG $NSG s portem 3389 z internetu"
az network nsg create -g "$RG" -n "$NSG" -l westeurope -o none || konec "NSG se nepodařilo vytvořit"
az network nsg rule create -g "$RG" --nsg-name "$NSG" -n allow-rdp-internet --priority 100 --direction Inbound --access Allow \
  --protocol Tcp --source-address-prefixes Internet --destination-port-ranges 3389 -o none || konec "pravidlo NSG se nepodařilo vytvořit"
echo "-- hotovo. Nové napojení Activity logu začne posílat data až za několik minut a první změnu může minout."
echo "   Za 15 minut proto změnu zopakujte:"
echo "   az network nsg rule update -g $RG --nsg-name $NSG -n allow-rdp-internet --priority 110"
echo "   Za dalších 10 až 25 minut spusťte: bash labs/05-workshop2-sentinel/overeni.sh $SUF"
