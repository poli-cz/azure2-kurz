#!/usr/bin/env bash
# Názvy a cesty Workshopu 2, načítají je overeni.sh, uklid.sh a nasad.sh. Sám o sobě se nespouští.
# shellcheck disable=SC2034
RG="rg-sentinel-$SUF"
LAW="law-sentinel-$SUF"
PB="logic-az2-incident-comment-$SUF"
NSG="nsg-test-$SUF"
RG_ID="/subscriptions/$SUB_ID/resourceGroups/$RG"
WS_ID="$RG_ID/providers/Microsoft.OperationalInsights/workspaces/$LAW"
SI="$WS_ID/providers/Microsoft.SecurityInsights"
SI_API="api-version=2025-09-01"
# GUID vestavěných rolí (Microsoft Learn, Azure built-in roles)
ROLE_RESPONDER="3e150937-b8fe-4cfb-8069-0eaf05ecd056"
ROLE_AUTOMATION="f4c81013-99ee-4d62-a7ee-b3f1f648599a"
# vestavěná politika, kterou přiřazuje průvodce konektoru Azure Activity
POLICY_ACTIVITY="2465583e-4e78-4c15-b6be-a36cbc7c8b0f"

# název diagnostic settings předplatného, které posílají Activity log do workspace tohoto labu
activity_nastaveni() {
  az rest --method get --url "/subscriptions/$SUB_ID/providers/Microsoft.Insights/diagnosticSettings?api-version=2021-05-01-preview" \
    --query "value[?properties.workspaceId && ends_with(properties.workspaceId, '/$LAW')].name" -o tsv 2>/dev/null
}
