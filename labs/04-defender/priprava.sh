#!/usr/bin/env bash
# Příprava Mini-labu 4: založí schválně nedokonalé zdroje, aby měl Defender for Cloud ráno co hodnotit.
# Spusťte ji na konci prvního dne po úklidu, posouzení nového zdroje trvá hodiny. Cena přes noc je do 1 Kč.
#   bash labs/04-defender/priprava.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Příprava Mini-labu 4" "$@"
case "$SUB_NAME" in
  AZURE-TRAIN-*) ;;
  *) echo "Předplatné $SUB_NAME není tréninkové (AZURE-TRAIN-XX), končím." >&2; exit 2 ;;
esac
set -e
RG="rg-defender-$SUF"; KUS=$(printf '%s' "$SUB_ID" | cut -c1-6)

az group create -n "$RG" -l westeurope -o none --tags CostCenter=CC-PLATFORM \
  Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal
# storage account s povolenými sdílenými klíči a veřejným endpointem
az storage account create -n "stdfc$SUF$KUS" -g "$RG" -l westeurope --sku Standard_LRS --kind StorageV2 \
  --min-tls-version TLS1_2 --allow-blob-public-access false -o none
# trezor bez purge protection, po úklidu ho proto jde hned odstranit natrvalo
if ! az keyvault show -n "kv-dfc-$SUF-$KUS" -g "$RG" -o none 2>/dev/null; then
  az keyvault create -n "kv-dfc-$SUF-$KUS" -g "$RG" -l westeurope --retention-days 7 -o none
fi
# subnet bez NSG
az network vnet create -n "vnet-dfc-$SUF" -g "$RG" -l westeurope --address-prefixes 10.99.0.0/24 \
  --subnet-name snet-app --subnet-prefixes 10.99.0.0/26 -o none
echo "-- hotovo, $RG má storage account, Key Vault a VNet. Doporučení se objeví během několika hodin."
