# Společné proměnné všech cvičení AZURE2. Nespouštějte ho přes bash, načtěte ho do svého Cloud Shellu:
#
#   source ~/azure2-kurz/labs/promenne.sh s01
#
# Po každém otevření Cloud Shellu znovu (Cloud Shell proměnné po odpojení zapomene). Nic nezakládá, jen čte
# a přepne az na vaše předplatné AZURE-TRAIN-XX. Proměnné jen pro jedno cvičení nastavuje zadání toho cvičení.

if [ -z "${BASH_VERSION:-}" ]; then echo "Načtěte ho v Bashi: source ~/azure2-kurz/labs/promenne.sh s01"; return 2 2>/dev/null || exit 2; fi
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  echo "Skript se načítá, ne spouští: source ~/azure2-kurz/labs/promenne.sh s01"; exit 2
fi

_p_suf="${1:-}"
if [ -z "$_p_suf" ]; then
  read -r -p "Vaše číslo účastníka (například 01): " _p_suf
fi
case "$_p_suf" in
  s[0-9][0-9]) ;;
  [0-9][0-9]) _p_suf="s$_p_suf" ;;
  *) echo "Neznámá přípona '$_p_suf'. Použití: source ~/azure2-kurz/labs/promenne.sh s01"; unset _p_suf; return 2 ;;
esac

# repo kurzu: složka nad labs/, kde leží tento soubor
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUF="$_p_suf"                                  # přípona ke všem názvům, například s01
N="${SUF#s}"                                   # číslo účastníka, například 01
SUB="AZURE-TRAIN-$N"                           # vaše předplatné
LOC=westeurope                                 # region všech cvičení (DR a obnova North Europe)
ROOT="AZ2-$SUF"                                # vaše management group
P="az2-$SUF"                                   # začátek názvů vašich skupin z Workshopu 1 (az2-s01-corp …)
MG=/providers/Microsoft.Management/managementGroups
LZ="$REPO/landing-zone"                        # JSON s pravidly pro Workshop 1 a Mini-lab 2
# povinné tagy AcmeSoft pro testovací skupiny: TAGY pro --tags $TAGY, TAGS pro --tags "${TAGS[@]}"
TAGY="CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal"
read -r -a TAGS <<< "$TAGY"
unset _p_suf

if az account set --subscription "$SUB" 2>/dev/null; then
  SUB_ID=$(az account show --query id -o tsv)
  TENANT=$(az account show --query tenantId -o tsv)
  UCET=$(az account show --query user.name -o tsv)
else
  SUB_ID=""; TENANT=""; UCET=""
  echo "POZOR: předplatné $SUB nevidíte. Ověřte číslo účastníka a az account list -o table (Mini-lab 0)."
fi
# workspace Sentinelu z Workshopu 2, používá ho i Mini-lab 7; dokud neexistuje, zůstanou WS_ID a WSID prázdné
LAW="law-sentinel-$SUF"
WS_ID=""; WSID=""
if [ -n "$SUB_ID" ]; then
  WS_ID=$(az monitor log-analytics workspace show -g "rg-sentinel-$SUF" -n "$LAW" --query id -o tsv 2>/dev/null)
  WSID=$(az monitor log-analytics workspace show -g "rg-sentinel-$SUF" -n "$LAW" --query customerId -o tsv 2>/dev/null)
fi
export SUF N SUB SUB_ID TENANT UCET LOC ROOT P MG LZ REPO TAGY LAW WS_ID WSID

cd "$REPO" || true
echo "== proměnné AZURE2 pro $SUF (jste ve složce $REPO)"
for _p_v in SUF N SUB SUB_ID TENANT UCET LOC ROOT P MG LZ TAGY LAW WS_ID WSID; do
  printf '  %-7s %s\n' "$_p_v" "${!_p_v:-(prázdné)}"
done
printf '  %-7s %s\n' TAGS "(${#TAGS[@]} tagů, pro --tags \"\${TAGS[@]}\")"
[ -n "$WSID" ] || echo "  WS_ID a WSID jsou prázdné, dokud ve Workshopu 2 nevznikne workspace $LAW. Pak načtěte soubor znovu."
unset _p_v
