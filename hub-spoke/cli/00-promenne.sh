#!/usr/bin/env bash
# Společné proměnné mini-labu 3. Načtěte je v každém okně Cloud Shellu:
#   source 00-promenne.sh s01
# Argument je vaše přípona (číslo účtu), výchozí je s01.
SUFFIX="${1:-${SUFFIX:-s01}}"
LOC="westeurope"
RG="rg-net-lab-${SUFFIX}"
HUB="vnet-hub-weu-${SUFFIX}"
ERP="vnet-erp-prod-weu-${SUFFIX}"
ESHOP="vnet-eshop-prod-weu-${SUFFIX}"
VM_ERP="vm-erp-${SUFFIX}"
VM_ESHOP="vm-eshop-${SUFFIX}"
ZONE="privatelink.blob.core.windows.net"
TAGS=(CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal)
# Název storage accountu musí být v Azure jedinečný. Když už účet v resource group existuje (i z portálu), použije se jeho
# název, jinak se jednou vygeneruje a uloží do souboru .st-<přípona>.
ST_FILE="$(dirname "${BASH_SOURCE[0]}")/.st-${SUFFIX}"
ST="$(az storage account list -g "$RG" --query "[?starts_with(name, 'stlab')].name | [0]" -o tsv 2>/dev/null || true)"
if [ -n "$ST" ]; then echo "$ST" > "$ST_FILE"
elif [ ! -s "$ST_FILE" ]; then echo "stlab${SUFFIX}$(openssl rand -hex 3)" > "$ST_FILE"; fi
ST="$(cat "$ST_FILE")"
export SUFFIX LOC RG HUB ERP ESHOP VM_ERP VM_ESHOP ZONE ST
echo "přípona ${SUFFIX}, resource group ${RG}, storage account ${ST}"
