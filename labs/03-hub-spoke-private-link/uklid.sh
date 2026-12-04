#!/usr/bin/env bash
# Úklid mini-labu 3. Bez --provest jen vypíše, co by smazal.
#   bash labs/03-hub-spoke-private-link/uklid.sh s01
#   bash labs/03-hub-spoke-private-link/uklid.sh s01 --provest
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Úklid mini-labu 3" "$@"

# všechny zdroje labu leží v jedné resource group
smaz_rg "rg-net-lab-$SUF"
ST_FILE="$(dirname "$0")/../../hub-spoke/cli/.st-$SUF"
if [ -f "$ST_FILE" ]; then smaz "uložený název storage accountu" rm -f "$ST_FILE"; fi
uklid_souhrn
