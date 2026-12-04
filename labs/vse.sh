#!/usr/bin/env bash
# Všechna cvičení v Azure jedním během, pro lektora na zkoušku prostředí před kurzem.
#
#   LAB_EMAIL=vas.email@example.com bash labs/vse.sh nasadit s01     postaví hotová řešení labů (asi hodina)
#   bash labs/vse.sh overit s01                                      spustí overeni.sh všech labů (jen čte)
#   bash labs/vse.sh uklidit s01                                     vypíše, co by úklid smazal
#   bash labs/vse.sh uklidit s01 --provest                           opravdu uklidí, od posledního labu k prvnímu
#
# Jen některé laby: LABY="03 05" bash labs/vse.sh nasadit s01. Lab, který selže, běh nezastaví. Výpis každého labu
# zůstane ve složce ~/azure2-vystupy. Sentinel a alerty mají zpoždění, overit proto pouštějte aspoň 30 minut po nasazení.
set -uo pipefail
cd "$(dirname "$0")" || exit 2
CO="${1:-}"; SUF="${2:-}"
case "$SUF" in s[0-9][0-9]) ;; *) CO="" ;; esac
case "$CO" in
  nasadit) SKRIPT=nasad.sh; PORADI="02 03 05 07 08 09 06" ;;
  overit)  SKRIPT=overeni.sh; PORADI="00 02 03 04 05 06 07 08 09" ;;
  uklidit) SKRIPT=uklid.sh; PORADI="10 09 08 07 06 05 04 03 02" ;;
  *) sed -n 2,11p vse.sh; exit 2 ;;
esac
if [ "$CO" = nasadit ] && [ -z "${LAB_EMAIL:-}" ]; then echo "Chybí e-mail pro upozornění, spusťte s LAB_EMAIL=vas.email@example.com" >&2; exit 2; fi
shift 2
V="$HOME/azure2-vystupy"; mkdir -p "$V"; SOUHRN=""; SPATNE=0
for n in ${LABY:-$PORADI}; do
  for s in "$n"-*/"$SKRIPT"; do
    [ -f "$s" ] || continue
    echo; echo "########## $s"
    if bash "$s" "$SUF" "$@" 2>&1 | tee "$V/$n-$CO.txt"; then r="OK   "; else r="CHYBA"; SPATNE=$((SPATNE + 1)); fi
    SOUHRN="$SOUHRN
$r  $s  (výpis $V/$n-$CO.txt)"
  done
done
echo; echo "########## souhrn$SOUHRN"
[ "$SPATNE" -eq 0 ]
