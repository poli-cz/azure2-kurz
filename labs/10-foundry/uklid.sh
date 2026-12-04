#!/usr/bin/env bash
# Lab 10: smaže nasazené modely, projekty, Foundry resource (i ze seznamu smazaných) a resource group rg-foundry-sXX.
#   bash labs/10-foundry/uklid.sh s01               vypíše, co by smazal
#   bash labs/10-foundry/uklid.sh s01 --provest     opravdu maže
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Úklid labu 10" "$@"

RG="rg-foundry-$SUF"
for a in $(az cognitiveservices account list -g "$RG" --query "[].name" -o tsv 2>/dev/null); do
  LOC=$(az cognitiveservices account show -n "$a" -g "$RG" --query location -o tsv)
  for d in $(az cognitiveservices account deployment list -n "$a" -g "$RG" --query "[].name" -o tsv 2>/dev/null); do
    smaz "nasazení modelu $d" az cognitiveservices account deployment delete -n "$a" -g "$RG" --deployment-name "$d"
  done
  for p in $(az cognitiveservices account project list -n "$a" -g "$RG" --query "[].name" -o tsv 2>/dev/null); do
    # jméno projektu se vrací ve tvaru resource/projekt
    smaz "projekt ${p##*/}" az cognitiveservices account project delete -n "$a" -g "$RG" --project-name "${p##*/}"
  done
  smaz "Foundry resource $a" az cognitiveservices account delete -n "$a" -g "$RG"
  smaz "$a ze seznamu smazaných, jméno pak půjde znovu použít" az cognitiveservices account purge -n "$a" -g "$RG" -l "$LOC"
done
smaz_rg "$RG"

uklid_souhrn
