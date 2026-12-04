#!/usr/bin/env bash
# Krok 5 (bonus): propojí DNS zónu i se spokem e-shop a test zopakuje.
# DNS teď vrátí privátní IP, spojení ale dál selže, protože mezi spoky nevede trasa.
# Spuštění: bash 05-bonus-dns-link.sh s01
set -uo pipefail
source "$(dirname "$0")/00-promenne.sh" "${1:-}"
FQDN="${ST}.blob.core.windows.net"

az network private-dns link vnet create -g "$RG" --zone-name "$ZONE" -n link-eshop \
  --virtual-network "$ESHOP" --registration-enabled false -o none
az vm run-command invoke -g "$RG" -n "$VM_ESHOP" --command-id RunShellScript \
  --scripts "nslookup ${FQDN}; nc -zvw 5 ${FQDN} 443" --query "value[0].message" -o tsv
