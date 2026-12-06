#!/usr/bin/env bash
# Uklidí Workshop 1 (labs/02-workshop1-landing-zone.md). Bez --provest jen vypíše, co by udělal.
#   bash labs/02-workshop1-landing-zone/uklid.sh s01 --jen-testy             po workshopu: jen testovací resource groups
#   bash labs/02-workshop1-landing-zone/uklid.sh s01                         po kurzu: i pravidla a hierarchie (výpis)
#   bash labs/02-workshop1-landing-zone/uklid.sh s01 --provest               totéž naostro
#
# Pojistky skriptu: maže jen objekty vyjmenované níže podle přesného názvu s vaší příponou. Skupiny AZ2-sXX, AZ2
# ani pravidla lektora (az2-pojistka, az2-regiony) v něm nejsou. Předplatné nikdy neruší, jen ho vrátí do AZ2-sXX.
# Maže přes az podle názvu (stejně objekty z kroků az, z Terraformu i naklikané v portálu); u varianty Terraform smaže na konci i místní stav.
. "$(dirname "$0")/../lib/lab.sh"

JEN_TESTY=0; PARAM=()
for a in "$@"; do
  if [ "$a" = "--jen-testy" ]; then JEN_TESTY=1; else PARAM[${#PARAM[@]}]="$a"; fi
done
lab_start "Workshop 1, úklid" "${PARAM[@]}"

ROOT="AZ2-$SUF"; P="az2-$SUF"
MGP="/providers/Microsoft.Management/managementGroups"
RG_TEST="rg-ws1-test-weu-$SUF"

# krok "popis" příkaz…   změna, která nic nemaže (přesun předplatného)
krok() {
  local popis="$1"; shift
  if [ "$LAB_PROVEST" -eq 1 ]; then printf 'DĚLÁM  %s\n' "$popis"; "$@" || chyba "$popis se nepovedl"
  else printf 'UDĚLAL BYCH  %s\n   ' "$popis"; printf ' %s' "$@"; echo; fi
}
# smaz_prirazeni název scope   přiřazení politiky; nejdřív role jeho managed identity, jinak po ní zůstanou osiřelé
smaz_prirazeni() {
  local nazev="$1" scope="$2" mi id pred="$LAB_CHYB"
  if [ -z "$(az policy assignment show --name "$nazev" --scope "$scope" --query id -o tsv 2>/dev/null)" ]; then
    info "přiřazení $nazev na ${scope##*/} neexistuje"; return 0
  fi
  mi=$(az policy assignment show --name "$nazev" --scope "$scope" --query identity.principalId -o tsv 2>/dev/null)
  if [ -n "$mi" ]; then
    for id in $(az role assignment list --scope "$scope" --fill-principal-name false --query "[?principalId=='$mi'].id" -o tsv); do
      smaz "role identity přiřazení $nazev" az role assignment delete --ids "$id"
    done
  fi
  if [ "$LAB_CHYB" -gt "$pred" ]; then info "přiřazení $nazev nechávám, dokud má jeho identita role"; return 1; fi
  smaz "přiřazení politiky $nazev na ${scope##*/}" az policy assignment delete --name "$nazev" --scope "$scope"
}
# smaz_mg přípona-názvu   jen šest skupin workshopu; Azure odmítne smazat skupinu, ve které něco zbylo
smaz_mg() {
  local mg="$P-$1" i
  case "$1" in corp|online|landingzones|platform|sandbox|decommissioned) ;; *) chyba "skupinu $mg tento úklid nemaže"; return 1 ;; esac
  if [ -z "$(az account management-group show --name "$mg" --no-register --query name -o tsv 2>/dev/null)" ]; then
    info "management group $mg neexistuje"; return 0
  fi
  if [ "$LAB_PROVEST" -eq 0 ]; then smaz "management group $mg" az account management-group delete --name "$mg"; return 0; fi
  printf 'MAŽU   management group %s\n' "$mg"
  for i in 1 2 3 4 5; do
    if az account management-group delete --name "$mg" --only-show-errors -o none; then return 0; fi
    info "pokus $i nevyšel, hierarchie se po přesunu propisuje se zpožděním, zkusím to za 20 s"; sleep 20
  done
  chyba "management group $mg se nepodařilo smazat" "spusťte úklid znovu za 30 minut, do té doby platí mezipaměť hierarchie"
}
# smaz_definice parametr-umístění…   iniciativa a definice; $1 je přípona názvu (jen sdílená varianta)
smaz_definice() {
  local s="$1" d; shift
  if [ -n "$(az policy set-definition show --name "acme-baseline$s" "$@" --query name -o tsv 2>/dev/null)" ]; then
    smaz "iniciativa acme-baseline$s" az policy set-definition delete --name "acme-baseline$s" "$@"
  fi
  for d in acme-rg-costcenter-modify acme-deny-public-ip; do
    if [ -n "$(az policy definition show --name "$d$s" "$@" --query name -o tsv 2>/dev/null)" ]; then
      smaz "definice $d$s" az policy definition delete --name "$d$s" "$@"
    fi
  done
}

echo "1) testovací resource groups"
if [ -n "$(az policy exemption show --name "ex-pip-ws1-$SUF" --resource-group "$RG_TEST" --query name -o tsv 2>/dev/null)" ]; then
  smaz "výjimka ex-pip-ws1-$SUF" az policy exemption delete --name "ex-pip-ws1-$SUF" --resource-group "$RG_TEST"
fi
if [ "$(az group exists -n "$RG_TEST")" = "true" ]; then
  # sdílená varianta: přiřazení na resource group musí pryč dřív než iniciativa
  smaz_prirazeni "acme-baseline-$SUF" "/subscriptions/$SUB_ID/resourceGroups/$RG_TEST"
fi
for rg in "$RG_TEST" "rg-ws1-notag-weu-$SUF" "rg-ws1-old-weu-$SUF" "rg-ws1-us-$SUF"; do smaz_rg "$rg"; done
if [ -n "$(az policy remediation show --name "rem-costcenter-$SUF" --query name -o tsv 2>/dev/null)" ]; then
  smaz "záznam nápravy rem-costcenter-$SUF" az policy remediation delete --name "rem-costcenter-$SUF" -o none
fi
if [ "$JEN_TESTY" -eq 1 ]; then
  info "hierarchie a pravidla zůstávají, další cvičení na ně navazují"; uklid_souhrn; exit 0
fi

echo "2) definice ze sdílené varianty (uložené na předplatném s příponou $SUF)"
smaz_definice "-$SUF" --subscription "$SUB_ID"

echo "3) předplatné zpět do $ROOT"
if [ -z "$(az account management-group show --name "$ROOT" --no-register --query name -o tsv 2>/dev/null)" ]; then
  chyba "nevidím management group $ROOT, hierarchii proto nechávám být" "ověřte příponu a přihlášení"
  uklid_souhrn; exit 1
fi
PRED="$LAB_CHYB"
for c in corp online landingzones platform sandbox decommissioned; do
  for sub in $(az account management-group show --name "$P-$c" --expand --no-register --query "children[?contains(id, '/subscriptions/')].name" -o tsv 2>/dev/null); do
    krok "přesun předplatného $sub z $P-$c do $ROOT" az account management-group subscription add --name "$ROOT" --subscription "$sub"
  done
done

if [ "$LAB_CHYB" -gt "$PRED" ]; then
  info "předplatné se nevrátilo do $ROOT, pravidla a skupiny proto zatím zůstávají"
  info "v portálu ho přesuňte ručně (Management groups > $ROOT > Add subscription) a spusťte úklid znovu"
  uklid_souhrn; exit 1
fi

echo "4) pravidla na vaší hierarchii"
smaz_prirazeni corp-deny-pip "$MGP/$P-corp"
smaz_prirazeni acme-baseline "$MGP/$ROOT"
smaz_definice "" --management-group "$ROOT"

echo "5) management groups od nejnižší úrovně"
for c in corp online landingzones platform sandbox decommissioned; do smaz_mg "$c"; done

echo "6) místní stav Terraformu z varianty Policy as Code (landing-zone/hierarchie, pravidla)"
KOD="$(cd "$(dirname "$0")/../../landing-zone" && pwd)"
for d in hierarchie pravidla; do
  for f in "$KOD/$d"/terraform.tfstate "$KOD/$d"/terraform.tfstate.backup "$KOD/$d"/ws1.tfplan; do
    if [ -f "$f" ]; then
      if [ "$LAB_PROVEST" -eq 1 ] && [ "$LAB_CHYB" -eq 0 ]; then printf 'MAŽU   %s\n' "${f#$KOD/}"; rm -f "$f"
      elif [ "$LAB_PROVEST" -eq 1 ]; then info "${f#$KOD/} nechávám, úklid v Azure neskončil bez chyb"
      else printf 'SMAZAL BYCH  %s\n' "${f#$KOD/}"; fi
    fi
  done
done

uklid_souhrn
[ "$LAB_CHYB" -eq 0 ]
