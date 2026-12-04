#!/usr/bin/env bash
# Lab 06, část A jedním během: síť hub-spoke z Bicep, bez dotazů a bez GitHubu. Lze pustit opakovaně.
# Hodí se, když vám dojde čas, nebo lektorovi na zkoušku. Parametry v main.bicepparam se nemění, přípona jde z příkazu.
#   bash labs/06-iac-hub-spoke-pipeline/nasad.sh s01
#   LAB_EMAIL=tym@example.com bash labs/06-iac-hub-spoke-pipeline/nasad.sh s01     jiný e-mail do tagu Owner
#   LAB_RG=moje-rg bash labs/06-iac-hub-spoke-pipeline/nasad.sh s01                sdílené předplatné, vše do jedné RG
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Lab 06, hotové řešení části A" "$@"
KOREN="$(cd "$(dirname "$0")/../.." && pwd)"
ESHOP_RG="${LAB_RG:-rg-eshop-prod-weu-$SUF}"

# Podsíť snet-web přidává až pull request. Šablona z kurzu ji nezná a nové nasazení by ji ze sítě odebralo.
if [ -n "$(az network vnet subnet show -g "$ESHOP_RG" --vnet-name "vnet-eshop-prod-weu-$SUF" -n snet-web --query name -o tsv 2>/dev/null)" ]; then
  echo "Síť už mění pipeline (obsahuje snet-web), nechávám ji beze změny. Stav zkontroluje overeni.sh."
  exit 0
fi

echo "Nasazuji hub, tři spoky a peering do West Europe, trvá 2 až 4 minuty…"
az deployment sub create --location westeurope --name "hub-spoke-$SUF" --template-file "$KOREN/hub-spoke/bicep/main.bicep" \
  --parameters suffix="$SUF" ownerEmail="${LAB_EMAIL:-platforma@acmesoft.example}" singleResourceGroup="${LAB_RG:-}" -o none || {
  echo "Nasazení selhalo. Důvod ukáže portál: Subscriptions > Deployments > hub-spoke-$SUF. Po opravě pusťte skript znovu." >&2; exit 1; }

echo "Hotovo, síť stojí. overeni.sh má smysl hned, zkontroluje část A. Části C a D (GitHub) ověří, až projdete pipeline."
