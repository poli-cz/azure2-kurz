#!/usr/bin/env bash
# Úklid mini-labu 3: smaže celou resource group (VM, disky, sítě, endpoint, DNS zónu, storage).
# Spuštění: bash 99-uklid.sh s01
set -euo pipefail
source "$(dirname "$0")/00-promenne.sh" "${1:-}"
az group delete -n "$RG" --yes --no-wait
rm -f "$ST_FILE"
echo "mazání ${RG} běží na pozadí, stav: az group show -n ${RG} --query properties.provisioningState -o tsv"
