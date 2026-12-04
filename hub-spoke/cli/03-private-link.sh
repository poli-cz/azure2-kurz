#!/usr/bin/env bash
# Krok 3: storage account bez veřejného přístupu, Private Endpoint ve spoku ERP a privátní DNS zóna.
# Spuštění: bash 03-private-link.sh s01   (asi 3 minuty)
set -euo pipefail
source "$(dirname "$0")/00-promenne.sh" "${1:-}"

az storage account create -g "$RG" -n "$ST" -l "$LOC" --sku Standard_LRS --kind StorageV2 \
  --public-network-access Disabled --allow-blob-public-access false --min-tls-version TLS1_2 \
  --tags "${TAGS[@]}" -o none
STID=$(az storage account show -g "$RG" -n "$ST" --query id -o tsv)

# Private Endpoint pro sub-resource blob v subnetu snet-pep
az network private-endpoint create -g "$RG" -n "pep-${ST}" -l "$LOC" \
  --vnet-name "$ERP" --subnet snet-pep \
  --private-connection-resource-id "$STID" --group-id blob --connection-name "pep-${ST}-conn" -o none

# privátní DNS zóna, propojená se spokem ERP a s hubem (spoke e-shop zatím ne)
az network private-dns zone create -g "$RG" -n "$ZONE" -o none
az network private-dns link vnet create -g "$RG" --zone-name "$ZONE" -n link-erp \
  --virtual-network "$ERP" --registration-enabled false -o none
az network private-dns link vnet create -g "$RG" --zone-name "$ZONE" -n link-hub \
  --virtual-network "$HUB" --registration-enabled false -o none

# skupina zón: Azure sám zapíše a udržuje záznam A pro endpoint
az network private-endpoint dns-zone-group create -g "$RG" --endpoint-name "pep-${ST}" -n default \
  --private-dns-zone "$ZONE" --zone-name blob -o none

az network private-dns record-set a list -g "$RG" -z "$ZONE" --query "[].{zaznam:name, ip:aRecords[0].ipv4Address}" -o table
