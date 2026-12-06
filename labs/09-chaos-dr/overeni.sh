#!/usr/bin/env bash
# Mini-lab 9: ověří cíl, povolení pro Chaos Studio, experiment, roli jeho identity a výsledek posledního běhu. Jen čte.
#   bash labs/09-chaos-dr/overeni.sh s01        pusťte jednou během experimentu a jednou po něm
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 9: Chaos Studio" "$@"
RG="rg-chaos-$SUF"; NSG="nsg-app-$SUF"; API="api-version=2024-01-01"
RG_URL="https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$RG/providers"
EXP="$RG_URL/Microsoft.Chaos/experiments/exp-dns-$SUF"
TARGET="$RG_URL/Microsoft.Network/networkSecurityGroups/$NSG/providers/Microsoft.Chaos/targets/Microsoft-NetworkSecurityGroup"
cti() { az rest --method get --url "$1" --query "$2" -o tsv 2>/dev/null; }

echo "-- Cíl a povolení"
over_rovno "provider Microsoft.Chaos je zaregistrovaný" "$(az provider show -n Microsoft.Chaos --query registrationState -o tsv 2>/dev/null)" "Registered" "az provider register -n Microsoft.Chaos a pár minut počkejte"
NSG_ID=$(az network nsg show -g "$RG" -n "$NSG" --query id -o tsv 2>/dev/null)
over_neprazdne "NSG $NSG existuje" "$NSG_ID" "krok 1 zadání"
over_aspon "NSG je přiřazená k subnetu" "$(az network nsg show -g "$RG" -n "$NSG" --query "length(subnets || \`[]\`)" -o tsv 2>/dev/null)" 1 "krok 1 zadání, parametr --network-security-group"
over_aspon "NSG je zapnutá jako target se schopností NSG Security Rule" "$(cti "$TARGET/capabilities?$API" "length(value[?starts_with(name, 'SecurityRule')])")" 1 "krok 2 zadání, az rest PUT na target a capability"

echo "-- Experiment a jeho oprávnění"
PID=$(cti "$EXP?$API" "identity.principalId")
over_neprazdne "experiment exp-dns-$SUF existuje a má identitu" "$PID" "krok 3 zadání"
if [ -n "$PID" ] && [ -n "$NSG_ID" ]; then
  over_aspon "identita experimentu má na NSG přiřazenou roli" "$(az role assignment list --scope "$NSG_ID" --include-inherited --query "length([?principalId=='$PID'])" -o tsv 2>/dev/null)" 1 "krok 4 zadání, role Network Contributor na $NSG"
fi

echo "-- Běh"
STAV=$(cti "$EXP/executions?$API" "sort_by(value, &properties.startedAt)[-1].properties.status")
PRAVIDLO=$(az network nsg rule list -g "$RG" --nsg-name "$NSG" --query "[?access=='Deny' && direction=='Outbound'] | [0].name" -o tsv 2>/dev/null)
case "$(printf '%s' "$STAV" | tr '[:upper:]' '[:lower:]')" in
  success|succeeded|completed)
    ok "poslední běh skončil úspěšně ($STAV)"
    over_rovno "pravidlo po skončení běhu zmizelo" "${PRAVIDLO:-pryč}" "pryč" "počkejte minutu a pusťte skript znovu" ;;
  "") chyba "experiment ještě neběžel" "krok 5 zadání, az rest POST na $EXP/start" ;;
  failed|error|cancelled|canceled)
    chyba "poslední běh skončil stavem $STAV" "v portálu History › Details ukáže důvod. Nejčastěji se ještě nepropsala role, za 5 minut spusťte znovu" ;;
  *) info "experiment právě běží (stav $STAV)"
    over_neprazdne "porucha působí, v NSG je odchozí pravidlo Deny${PRAVIDLO:+ ($PRAVIDLO)}" "$PRAVIDLO" "pravidlo se objeví asi minutu po startu, pusťte skript znovu" ;;
esac
lab_souhrn
