#!/usr/bin/env bash
# Krok 2: dvě testovací VM bez veřejné IP, jedna v každém spoku.
# VM jsou záměrně bez zóny (žádné --zone), zóny blokované pro B2s_v2 se liší podle předplatného.
# Spuštění: bash 02-vm.sh s01   (asi 4 minuty, VM vznikají souběžně)
set -euo pipefail
source "$(dirname "$0")/00-promenne.sh" "${1:-}"

for pair in "$VM_ERP:$ERP:10.1.1.4" "$VM_ESHOP:$ESHOP:10.2.1.4"; do
  IFS=: read -r vm vnet ip <<< "$pair"
  az vm create -g "$RG" -n "$vm" -l "$LOC" \
    --image Canonical:ubuntu-24_04-lts:server:latest --size Standard_B2s_v2 \
    --vnet-name "$vnet" --subnet snet-app --private-ip-address "$ip" \
    --public-ip-address "" --nsg-rule NONE \
    --admin-username azureuser --generate-ssh-keys \
    --tags "${TAGS[@]}" --no-wait -o none
done
az vm wait -g "$RG" -n "$VM_ERP" --created --timeout 900
az vm wait -g "$RG" -n "$VM_ESHOP" --created --timeout 900
az vm list -g "$RG" -d --query "[].{vm:name, ip:privateIps, verejna_ip:publicIps, stav:powerState}" -o table
