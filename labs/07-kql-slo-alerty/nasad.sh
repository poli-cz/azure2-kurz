#!/usr/bin/env bash
# Mini-lab 7, hotové řešení jedním během: action group, log search alert, okno údržby a první test smazáním resource group.
# Hodí se, když vám dojde čas, nebo lektorovi na zkoušku. Alert hlídá mazání provedené účtem, pod kterým jste přihlášení.
#   LAB_EMAIL=vas.email@example.com bash labs/07-kql-slo-alerty/nasad.sh s01
#   LAB_RG=rg-sentinel-s02 LAB_WS=law-sentinel-s02 LAB_EMAIL=… bash labs/07-kql-slo-alerty/nasad.sh s01     sdílený workspace
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 7, hotové řešení" "$@"

RG="${LAB_RG:-rg-sentinel-$SUF}"; WS="${LAB_WS:-law-sentinel-$SUF}"
KOREN="$(cd "$(dirname "$0")/../.." && pwd)"
if [ -z "${LAB_EMAIL:-}" ]; then echo "Chybí e-mail: LAB_EMAIL=vas.email@example.com bash $0 $SUF" >&2; exit 2; fi
UCET=$(az account show --query user.name -o tsv)

echo "1/2 action group, alert a processing rules v $RG (alert hlídá účet $UCET)"
az deployment group create -g "$RG" -n "lab07-$SUF" -f "$KOREN/observability/bicep/main.bicep" \
  -p suffix="$SUF" emailAddress="$LAB_EMAIL" workspaceName="$WS" callerPrefix="$UCET" -o none || { echo "Nasazení selhalo, existuje workspace $WS?" >&2; exit 1; }

echo "2/2 první test, založení a smazání rg-test-$SUF"
az group create -n "rg-test-$SUF" -l westeurope -o none \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal || exit 1
az group delete -n "rg-test-$SUF" --yes || exit 1

echo "Hotovo. E-mail čekejte za 5 až 25 minut, okno údržby začne za 35 minut. Potom rg-test-$SUF znovu založte a smažte (krok 11 zadání) a spusťte overeni.sh."
