#!/usr/bin/env bash
# Postaví Mini-lab 9 stejnými příkazy jako kroky 1 až 4 zadání: VNet, NSG, target, experiment a roli jeho identity.
#   bash labs/09-chaos-dr/nasad.sh s01              jen nasadí, poruchu nespustí
#   START=1 bash labs/09-chaos-dr/nasad.sh s01      nasadí a po třech minutách experiment spustí (10 minut, asi 1 USD)
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 9, hotové řešení" "$@"
RG="rg-chaos-$SUF"; LOC=westeurope; API="api-version=2024-01-01"
TAGY="CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal"
KOREN="$(cd "$(dirname "$0")/../.." && pwd)"
konec() { echo "CHYBA  $1" >&2; exit 1; }

echo "1/4 provider Microsoft.Chaos, resource group $RG, NSG a síť (krok 1)"
az provider register --namespace Microsoft.Chaos --wait || konec "provider Microsoft.Chaos se nepodařilo zaregistrovat"
# shellcheck disable=SC2086
az group create -n "$RG" -l "$LOC" --tags $TAGY -o none || konec "resource group se nepodařilo vytvořit"
az network nsg create -g "$RG" -n "nsg-app-$SUF" -l "$LOC" -o none || konec "NSG se nepodařilo vytvořit"
az network vnet create -g "$RG" -n "vnet-chaos-$SUF" -l "$LOC" --address-prefixes 10.50.0.0/24 --dns-servers 10.0.1.4 \
  --subnet-name snet-app --subnet-prefixes 10.50.0.0/26 --network-security-group "nsg-app-$SUF" -o none || konec "síť se nepodařilo vytvořit"
NSG_ID=$(az network nsg show -g "$RG" -n "nsg-app-$SUF" --query id -o tsv)
RG_ID=$(az group show -n "$RG" --query id -o tsv)
TARGET="https://management.azure.com$NSG_ID/providers/Microsoft.Chaos/targets/Microsoft-NetworkSecurityGroup"
EXP="https://management.azure.com$RG_ID/providers/Microsoft.Chaos/experiments/exp-dns-$SUF"

echo "2/4 target a capability na NSG (krok 2)"
az rest --method put --url "$TARGET?$API" --body '{"location":"westeurope","properties":{}}' -o none || konec "target se nepodařilo zapnout"
az rest --method put --url "$TARGET/capabilities/SecurityRule-1.0?$API" --body '{"properties":{}}' -o none || konec "capability se nepodařilo zapnout"

echo "3/4 experiment exp-dns-$SUF (krok 3)"
TMP=$(mktemp); trap 'rm -f "$TMP"' EXIT
sed "s|__TARGET__|${TARGET#https://management.azure.com}|" "$KOREN/labs/09-chaos-dr/experiment.json" > "$TMP"
az rest --method put --url "$EXP?$API" --body @"$TMP" -o none || konec "experiment se nepodařilo založit"

echo "4/4 role Network Contributor pro identitu experimentu, jen na NSG (krok 4)"
# identita experimentu vznikne až po založení (asi půl minuty)
for _ in 1 2 3 4 5 6 7 8 9 10; do
  PRINCIPAL=$(az rest --method get --url "$EXP?$API" --query identity.principalId -o tsv)
  [ -n "$PRINCIPAL" ] && break; sleep 10
done
[ -n "$PRINCIPAL" ] || konec "experiment zatím nemá identitu, spusťte skript znovu za minutu"
az role assignment create --assignee-object-id "$PRINCIPAL" --assignee-principal-type ServicePrincipal \
  --role "Network Contributor" --scope "$NSG_ID" -o none || konec "roli se nepodařilo přiřadit, potřebujete Owner"

if [ "${START:-0}" = "1" ]; then
  echo "-- čekám 3 minuty, než se role propíše, a spouštím experiment (krok 5)"
  sleep 180
  az rest --method post --url "$EXP/start?$API" -o none || konec "experiment se nespustil"
  echo "-- běží 10 minut, pravidlo chaos_dnsFakeRule uvidíte v NSG asi za minutu"
else
  echo "-- experiment je připravený, spustíte ho příkazem z kroku 5:"
  echo "   az rest --method post --url \"$EXP/start?$API\""
fi
echo "   kontrola: bash labs/09-chaos-dr/overeni.sh $SUF"
