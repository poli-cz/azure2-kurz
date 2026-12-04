#!/usr/bin/env bash
# Krok 1: resource group, hub a dva spoky s privátními subnety, peering hub <-> spoke.
# Spuštění: bash 01-site.sh s01   (asi 3 minuty)
set -euo pipefail
source "$(dirname "$0")/00-promenne.sh" "${1:-}"

az group create -n "$RG" -l "$LOC" --tags "${TAGS[@]}" -o none

# hub 10.0.0.0/22 a dva spoky podle adresního plánu AcmeSoft
az network vnet create -g "$RG" -n "$HUB"   -l "$LOC" --address-prefixes 10.0.0.0/22 --tags "${TAGS[@]}" -o none
az network vnet create -g "$RG" -n "$ERP"   -l "$LOC" --address-prefixes 10.1.0.0/16 --tags "${TAGS[@]}" -o none
az network vnet create -g "$RG" -n "$ESHOP" -l "$LOC" --address-prefixes 10.2.0.0/16 --tags "${TAGS[@]}" -o none

# privátní subnety (bez výchozího odchozího přístupu do internetu)
az network vnet subnet create -g "$RG" --vnet-name "$HUB"   -n snet-shared --address-prefixes 10.0.2.0/24 --default-outbound-access false -o none
az network vnet subnet create -g "$RG" --vnet-name "$ERP"   -n snet-app    --address-prefixes 10.1.1.0/24 --default-outbound-access false -o none
az network vnet subnet create -g "$RG" --vnet-name "$ERP"   -n snet-pep    --address-prefixes 10.1.2.0/24 --default-outbound-access false -o none
az network vnet subnet create -g "$RG" --vnet-name "$ESHOP" -n snet-app    --address-prefixes 10.2.1.0/24 --default-outbound-access false -o none

# peering je vždy dvojice, jedna strana v každé síti
for app in erp eshop; do
  [ "$app" = erp ] && SPOKE="$ERP" || SPOKE="$ESHOP"
  az network vnet peering create -g "$RG" -n "peer-hub-to-${app}" --vnet-name "$HUB" --remote-vnet "$SPOKE" \
    --allow-vnet-access true --allow-forwarded-traffic true -o none
  az network vnet peering create -g "$RG" -n "peer-${app}-to-hub" --vnet-name "$SPOKE" --remote-vnet "$HUB" \
    --allow-vnet-access true --allow-forwarded-traffic true -o none
done

az network vnet peering list -g "$RG" --vnet-name "$HUB" --query "[].{peering:name, stav:peeringState, sync:peeringSyncLevel}" -o table
