#!/usr/bin/env bash
# Mini-lab 4: ověří, že Defender for Cloud hodnotí předplatné a že jsou placené plány vypnuté. Jen čte.
#   bash labs/04-defender/overeni.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 4, Defender for Cloud" "$@"
SUB="/subscriptions/$SUB_ID"

stav=$(az provider show -n Microsoft.Security --query registrationState -o tsv 2>/dev/null)
over_rovno "provider Microsoft.Security je registrovaný" "$stav" "Registered" \
  "az provider register -n Microsoft.Security, první hodnocení pak trvá hodiny, zatím pracujte s ukázkou v řešení"

skore=$(az rest --method get --url "$SUB/providers/Microsoft.Security/secureScores/ascScore?api-version=2020-01-01" \
  --query "properties.score.percentage" -o tsv 2>/dev/null)
over_neprazdne "předplatné má secure score" "$skore" \
  "skóre se objeví do 24 hodin po registraci provideru, do té doby si zapište tři doporučení bez skóre"
if [ -n "$skore" ]; then info "secure score jako podíl z 1: $skore"; fi

dotaz="securityresources | where type == 'microsoft.security/assessments' | where tostring(properties.status.code) == 'Unhealthy' | summarize pocet = count()"
pocet=$(az rest --method post --url "/providers/Microsoft.ResourceGraph/resources?api-version=2021-03-01" \
  --body "{\"subscriptions\":[\"$SUB_ID\"],\"query\":\"$dotaz\"}" --query "data[0].pocet" -o tsv 2>/dev/null)
over_aspon "Resource Graph vrací nezdravá doporučení" "$pocet" 1 \
  "nové předplatné ještě nemá výsledky, krok 3 zadání zkuste za hodinu"
if [ -n "$pocet" ]; then info "nezdravých posouzení: $pocet (portál je ukazuje seskupená, proto je jich tam méně)"; fi

# FoundationalCspm a Discovery jsou bezplatné a mají vždy úroveň Standard, ostatní plány se Standard se platí
plany=$(az rest --method get --url "$SUB/providers/Microsoft.Security/pricings?api-version=2024-01-01" --query "length(value)" -o tsv 2>/dev/null)
if [ -z "$plany" ]; then
  chyba "stav plánů Defender se nepodařilo přečíst" "krok 2 zadání, az rest na Microsoft.Security/pricings, v portálu Environment settings › Defender plans"
else
  placene=$(az rest --method get --url "$SUB/providers/Microsoft.Security/pricings?api-version=2024-01-01" \
    --query "value[?properties.pricingTier=='Standard' && name!='FoundationalCspm' && name!='Discovery'].name" -o tsv 2>/dev/null | tr '\n' ' ')
  if [ -z "$placene" ]; then ok "všechny placené plány Defender jsou Off"
  else chyba "zapnuté placené plány: $placene" "bash labs/04-defender/uklid.sh $SUF vypíše, jak je vrátit na Off"; fi
fi
info "ručně zkontrolujte, že máte zapsané secure score a tři nálezy s postupem nápravy"
lab_souhrn
