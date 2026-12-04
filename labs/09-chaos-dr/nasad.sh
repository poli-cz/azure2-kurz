#!/usr/bin/env bash
# Postaví Mini-lab 9 z kódu jedním během (hotové řešení): VNet, NSG, target, experiment a roli jeho identity.
#   bash labs/09-chaos-dr/nasad.sh s01              jen nasadí, poruchu nespustí
#   START=1 bash labs/09-chaos-dr/nasad.sh s01      nasadí a po třech minutách experiment spustí (10 minut, asi 1 USD)
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 9, hotové řešení" "$@"
RG="rg-chaos-$SUF"; KOD="$(cd "$(dirname "$0")/../../dr/chaos" && pwd)"
EXP="https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$RG/providers/Microsoft.Chaos/experiments/exp-dns-$SUF"
konec() { echo "CHYBA  $1" >&2; exit 1; }

echo "1/3 provider Microsoft.Chaos a resource group $RG"
az provider register --namespace Microsoft.Chaos --wait || konec "provider Microsoft.Chaos se nepodařilo zaregistrovat"
az group create -n "$RG" -l westeurope -o none \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal || konec "resource group se nepodařilo vytvořit"

echo "2/3 cíl, experiment a role identity (asi 1 minuta)"
az deployment group create -g "$RG" -n "chaos-$SUF" -f "$KOD/main.bicep" -p suffix="$SUF" -o none || konec "nasazení selhalo, podívejte se do resource group › Deployments"

if [ "${START:-0}" = "1" ]; then
  echo "3/3 čekám 3 minuty, než se role propíše, a spouštím experiment"
  sleep 180
  az rest --method post --url "$EXP/start?api-version=2024-01-01" -o none || konec "experiment se nespustil"
  echo "-- běží 10 minut, pravidlo chaos_dns uvidíte v NSG asi za minutu"
else
  echo "3/3 experiment je připravený, spustíte ho příkazem:"
  echo "   az rest --method post --url \"$EXP/start?api-version=2024-01-01\""
fi
echo "   kontrola: bash labs/09-chaos-dr/overeni.sh $SUF"
