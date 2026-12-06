#!/usr/bin/env bash
# Krok 4: testy uvnitř VM přes Run command (bez SSH a bez veřejné IP).
# Spuštění: bash 04-testy.sh s01   (každý Run command trvá asi minutu)
set -uo pipefail
source "$(dirname "$0")/00-promenne.sh" "${1:-}"
FQDN="${ST}.blob.core.windows.net"

run() { # run <vm> <popis> <příkazy>
  echo; echo "=== $1: $2"
  az vm run-command invoke -g "$RG" -n "$1" --command-id RunShellScript --scripts "$3" \
    --query "value[0].message" -o tsv
}

echo "=== efektivní trasy na NIC ${VM_ERP} (chybí 10.2.0.0/16, spoky spolu nemluví)"
NIC_ID=$(az vm show -g "$RG" -n "$VM_ERP" --query "networkProfile.networkInterfaces[0].id" -o tsv)
az network nic show-effective-route-table --ids "$NIC_ID" -o table

echo; echo "=== Network Watcher Next hop z ${VM_ERP} na ${VM_ESHOP}"
az network watcher show-next-hop -g "$RG" --vm "$VM_ERP" --source-ip 10.1.1.4 --dest-ip 10.2.1.4 -o table

run "$VM_ERP"   "test 1, netranzitivita (čekáme 100% packet loss)" "ping -c 3 -W 2 10.2.1.4"
run "$VM_ERP"   "test 2, DNS a Private Endpoint (čekáme CNAME privatelink a 10.1.2.x)" "nslookup ${FQDN}; nc -zvw 5 ${FQDN} 443"
run "$VM_ESHOP" "test 3, spoke bez DNS linku (čekáme veřejnou IP a odpověď AuthorizationFailure, veřejný přístup je vypnutý)" \
  "nslookup ${FQDN}; nc -zvw 5 ${FQDN} 443; curl -s -m 8 https://${FQDN}/?comp=list"
