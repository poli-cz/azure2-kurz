#!/usr/bin/env bash
# Společné funkce skriptů overeni.sh a uklid.sh. Sám o sobě se nespouští, načítají ho skripty cvičení.
# Funguje v Cloud Shellu i pod /bin/bash 3.2 na Macu.
#
#   bash labs/<cvičení>/overeni.sh s01                 jen čte, u každého bodu zadání vypíše OK nebo CHYBA
#   bash labs/<cvičení>/uklid.sh   s01                 vypíše, co by smazal, nic nemění
#   bash labs/<cvičení>/uklid.sh   s01 --provest       opravdu maže zdroje cvičení
#   volitelně --sub AZURE-TRAIN-01                     jiné předplatné než to právě vybrané v az CLI

LAB_OK=0; LAB_CHYB=0; LAB_PROVEST=0; SUF=""; LAB_SUB=""

# lab_start "Název cvičení" "$@"   načte příponu účastníka, předplatné a režim
lab_start() {
  local nazev="$1"; shift
  while [ $# -gt 0 ]; do
    case "$1" in
      --provest) LAB_PROVEST=1 ;;
      --sub) if [ $# -lt 2 ]; then echo "Za --sub patří název předplatného." >&2; exit 2; fi; LAB_SUB="$2"; shift ;;
      s[0-9][0-9]) SUF="$1" ;;
      *) echo "Neznámý parametr: $1 (očekávám příponu, například s01)" >&2; exit 2 ;;
    esac
    shift
  done
  if [ -z "$SUF" ]; then echo "Chybí přípona účastníka, například: bash $0 s01" >&2; exit 2; fi
  if [ -n "$LAB_SUB" ]; then az account set --subscription "$LAB_SUB" || exit 2; fi
  SUB_ID=$(az account show --query id -o tsv 2>/dev/null)
  if [ -z "$SUB_ID" ]; then echo "Nejste přihlášení. V Cloud Shellu obnovte okno, jinde spusťte az login." >&2; exit 2; fi
  SUB_NAME=$(az account show --query name -o tsv 2>/dev/null)
  export SUB_ID SUB_NAME SUF
  echo "== $nazev | účastník $SUF | předplatné $SUB_NAME"
}

ok()    { LAB_OK=$((LAB_OK + 1)); printf 'OK     %s\n' "$1"; }
chyba() { LAB_CHYB=$((LAB_CHYB + 1)); printf 'CHYBA  %s\n' "$1"; if [ -n "${2:-}" ]; then printf '       co zkusit: %s\n' "$2"; fi; }
info()  { printf '       %s\n' "$1"; }

# over_rovno "bod zadání" "skutečnost" "očekávaná hodnota" "co zkusit"   (na velikosti písmen nezáleží)
over_rovno() {
  local a b
  a=$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]'); b=$(printf '%s' "$3" | tr '[:upper:]' '[:lower:]')
  if [ "$a" = "$b" ]; then ok "$1"; else chyba "$1 (zjištěno: ${2:-nic}, má být: $3)" "${4:-}"; fi
}
# over_neprazdne "bod zadání" "skutečnost" "co zkusit"
over_neprazdne() { if [ -n "$2" ] && [ "$2" != "null" ]; then ok "$1"; else chyba "$1" "${3:-}"; fi; }
# over_aspon "bod zadání" "počet" "minimum" "co zkusit"
over_aspon() {
  local n="${2:-0}"; case "$n" in ''|*[!0-9]*) n=0 ;; esac
  if [ "$n" -ge "$3" ]; then ok "$1"; else chyba "$1 (zjištěno: $n, má být aspoň $3)" "${4:-}"; fi
}

lab_souhrn() {
  echo "-- $LAB_OK v pořádku, $LAB_CHYB k opravě"
  [ "$LAB_CHYB" -eq 0 ]
}

# smaz "popis" příkaz…   v dry-run jen vypíše, s --provest spustí
smaz() {
  local popis="$1"; shift
  if [ "$LAB_PROVEST" -eq 1 ]; then
    printf 'MAŽU   %s\n' "$popis"; "$@" || chyba "$popis se nepodařilo smazat"
  else
    printf 'SMAZAL BYCH  %s\n   ' "$popis"; printf ' %s' "$@"; echo
  fi
}
# smaz_rg název   smaže resource group, jen pokud existuje; v dry-run vypíše její obsah
smaz_rg() {
  if [ "$(az group exists -n "$1" 2>/dev/null)" != "true" ]; then info "resource group $1 neexistuje, není co mazat"; return 0; fi
  if [ "$LAB_PROVEST" -eq 0 ]; then az resource list -g "$1" --query "[].{nazev:name, typ:type}" -o table; fi
  smaz "resource group $1 se vším uvnitř" az group delete -n "$1" --yes --no-wait
}
uklid_souhrn() {
  if [ "$LAB_PROVEST" -eq 0 ]; then echo "-- dry-run, nic se nesmazalo. Ostrý běh: přidejte --provest"
  else echo "-- hotovo, resource groups se mažou na pozadí několik minut"; fi
}
