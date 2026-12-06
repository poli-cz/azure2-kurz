#!/usr/bin/env bash
# Ověří Mini-lab 2 (labs/02-minilab2-sablona-prirazeni.md). Jen čte, nic nemění.
#   bash labs/02-minilab2-sablona-prirazeni/overeni.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 2, šablona a přiřazení" "$@"
SCOPE="/subscriptions/$SUB_ID"; A="owner-tag-$SUF"

over_neprazdne "šablona acme-rg-costcenter-modify leží na AZ2-$SUF" \
  "$(az policy definition show --name acme-rg-costcenter-modify --management-group "AZ2-$SUF" --query id -o tsv 2>/dev/null)" \
  "krok 1, az policy definition create --management-group AZ2-$SUF; AuthorizationFailed znamená jinou příponu"
over_rovno "přiřazení $A na předplatném má identitu" \
  "$(az policy assignment show --name "$A" --scope "$SCOPE" --query identity.type -o tsv 2>/dev/null)" \
  "SystemAssigned" "krok 2, az policy assignment create s --mi-system-assigned"
over_rovno "přiřazení doplňuje tag Owner" \
  "$(az policy assignment show --name "$A" --scope "$SCOPE" --query parameters.tagName.value -o tsv 2>/dev/null)" \
  "Owner" "krok 2, parametr -p '{\"tagName\":{\"value\":\"Owner\"},…}'"
MI=$(az policy assignment show --name "$A" --scope "$SCOPE" --query identity.principalId -o tsv 2>/dev/null)
over_aspon "identita přiřazení má roli Tag Contributor" \
  "$(az role assignment list --scope "$SCOPE" --fill-principal-name false --query "length([?principalId=='${MI:-zadna}' && roleDefinitionName=='Tag Contributor'])" -o tsv 2>/dev/null)" 1 \
  "krok 2, --identity-scope a --role \"Tag Contributor\"; přiřazení smažte a založte znovu"
over_rovno "rg-test-$SUF dostala tag Owner sama" \
  "$(az group show -n "rg-test-$SUF" --query tags.Owner -o tsv 2>/dev/null)" "erp@acmesoft.example" \
  "krok 3; pokud skupina vznikla dřív než přiřazení, pusťte az group create znovu"
over_rovno "rg-old-$SUF má tag Owner po nápravě" \
  "$(az group show -n "rg-old-$SUF" --query tags.Owner -o tsv 2>/dev/null)" "erp@acmesoft.example" \
  "krok 4, stav úlohy: az policy remediation show --name rem-owner-$SUF -g rg-old-$SUF --query provisioningState; náprava trvá asi 15 minut"
lab_souhrn
