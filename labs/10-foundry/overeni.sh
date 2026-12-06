#!/usr/bin/env bash
# Lab 10: ověří Foundry resource, projekt, nasazený model, vaši roli a agenta. Jen čte, modelu se neptá.
#   bash labs/10-foundry/overeni.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Lab 10: Asistent podpory ve Foundry" "$@"

RG="rg-foundry-$SUF"
echo "-- Foundry a projekt"
ACC=$(az cognitiveservices account list -g "$RG" --query "[?kind=='AIServices'].name | [0]" -o tsv 2>/dev/null)
over_neprazdne "Foundry resource v $RG existuje" "$ACC" "krok 2 zadání"
if [ -n "$ACC" ]; then
  over_rovno "region je West Europe" \
    "$(az cognitiveservices account show -n "$ACC" -g "$RG" --query location -o tsv 2>/dev/null)" "westeurope" \
    "region nejde změnit, projekt založte znovu s volbou Advanced options"
  EP=$(az cognitiveservices account project show -n "$ACC" -g "$RG" --project-name proj-asistent \
    --query 'properties.endpoints."AI Foundry API"' -o tsv 2>/dev/null)
  over_neprazdne "projekt proj-asistent existuje" "$EP" "krok 2 zadání, jméno projektu musí být přesně proj-asistent"

  echo "-- Model"
  over_rovno "nasazení gpt-6-luna-dz zpracovává data v EU" \
    "$(az cognitiveservices account deployment show -n "$ACC" -g "$RG" --deployment-name gpt-6-luna-dz --query sku.name -o tsv 2>/dev/null)" \
    "DataZoneStandard" "krok 3 zadání, Deployment type má být Data Zone Standard"

  echo "-- Role a agent"
  SCOPE=$(az cognitiveservices account show -n "$ACC" -g "$RG" --query id -o tsv 2>/dev/null)
  JA=$(az ad signed-in-user show --query id -o tsv 2>/dev/null)
  over_aspon "máte na Foundry roli Foundry User" \
    "$(az role assignment list --assignee "$JA" --scope "$SCOPE" --include-inherited --query "length([?ends_with(roleDefinitionId, '53ca6127-db72-4b80-b1b0-d745d6d5456d')])" -o tsv 2>/dev/null)" 1 \
    "krok 4 zadání, role Owner předplatného na práci s agentem nestačí"
  PMI=$(az cognitiveservices account project show -n "$ACC" -g "$RG" --project-name proj-asistent --query identity.principalId -o tsv 2>/dev/null)
  over_aspon "identita projektu má na Foundry roli Foundry User" \
    "$(az role assignment list --assignee "$PMI" --scope "$SCOPE" --query "length([?ends_with(roleDefinitionId, '53ca6127-db72-4b80-b1b0-d745d6d5456d')])" -o tsv 2>/dev/null)" 1 \
    "krok 4 zadání, druhý příkaz az role assignment create (projekt založený v portálu ji má sám)"
  if [ -n "$EP" ]; then
    over_neprazdne "agent asistent-eshop-$SUF existuje" \
      "$(az rest --method get --resource https://ai.azure.com --url "$EP/agents?api-version=v1" --query "data[?name=='asistent-eshop-$SUF'].name | [0]" -o tsv 2>/dev/null)" \
      "krok 5 zadání; čerstvá role se projeví až za několik minut"
  fi
fi

info "odpovědi agenta skript nekontroluje, vyzkoušejte je v kroku 6"
lab_souhrn
