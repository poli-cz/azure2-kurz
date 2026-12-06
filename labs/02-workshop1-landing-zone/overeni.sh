#!/usr/bin/env bash
# Ověří Workshop 1 (labs/02-workshop1-landing-zone.md) bod po bodu podle „Hotovo, když“. Jen čte, nic nemění.
#   bash labs/02-workshop1-landing-zone/overeni.sh s01
#   bash labs/02-workshop1-landing-zone/overeni.sh s01 --sub AZURE-TRAIN-01
# Sdílené předplatné pozná sám podle přiřazení acme-baseline-sXX na vaší resource group.
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Workshop 1" "$@"

ROOT="AZ2-$SUF"; P="az2-$SUF"
MGP="/providers/Microsoft.Management/managementGroups"
RG_TEST="rg-ws1-test-weu-$SUF"; RG_NOTAG="rg-ws1-notag-weu-$SUF"; RG_OLD="rg-ws1-old-weu-$SUF"

# deny_pip resource-group   kolik pravidel by v ní teď zakázalo veřejnou IP (dotaz na Azure Policy, IP nevznikne)
deny_pip() {
  az rest --method post \
    --url "https://management.azure.com/subscriptions/$SUB_ID/resourceGroups/$1/providers/Microsoft.PolicyInsights/checkPolicyRestrictions?api-version=2024-10-01" \
    --body '{"resourceDetails":{"apiVersion":"2024-05-01","resourceContent":{"type":"Microsoft.Network/publicIPAddresses","name":"pip-overeni","location":"westeurope","sku":{"name":"Standard"},"properties":{"publicIPAllocationMethod":"Static"}}}}' \
    --query "length(contentEvaluationResult.policyEvaluations[?evaluationResult=='NonCompliant' && effectDetails.policyEffect=='Deny'])" \
    -o tsv 2>/dev/null
}
# vyjimka název-přiřazení   ověří výjimku Waiver s datem na testovací resource group (na názvu výjimky nezáleží, portál ho tvoří sám)
vyjimka() {
  over_rovno "výjimka z přiřazení $1 má kategorii Waiver" \
    "$(az policy exemption list --resource-group "$RG_TEST" --query "[?ends_with(policyAssignmentId, '/$1')].exemptionCategory | [0]" -o tsv 2>/dev/null)" \
    "Waiver" "část D2, výjimku založte na $RG_TEST a přiřazení $1"
  over_neprazdne "výjimka má datum vypršení" \
    "$(az policy exemption list --resource-group "$RG_TEST" --query "[?ends_with(policyAssignmentId, '/$1')].expiresOn | [0]" -o tsv 2>/dev/null)" \
    "doplňte datum vypršení, jinak je výjimka trvalá"
}
tag_nsg() {
  over_rovno "nsg-test-$SUF zdědil CostCenter z resource group" \
    "$(az network nsg show --resource-group "$RG_TEST" --name "nsg-test-$SUF" --query tags.CostCenter -o tsv 2>/dev/null)" \
    "CC-PLATFORM" "část C4; pokud NSG vznikl dřív než přiřazení, smažte ho a založte znovu"
}

SDILENE=$(az policy assignment show --name "acme-baseline-$SUF" --resource-group "$RG_TEST" --query name -o tsv 2>/dev/null)
if [ -n "$SDILENE" ]; then
  info "našel jsem přiřazení na resource group, kontroluji variantu pro sdílené předplatné"
  ok "iniciativa je přiřazená na $RG_TEST"
  over_aspon "veřejnou IP v $RG_TEST hlídá pravidlo Deny" "$(deny_pip "$RG_TEST")" 1 \
    "počkejte pět minut od nasazení; s platnou výjimkou D2 může být nula a je to v pořádku"
  tag_nsg
  vyjimka "acme-baseline-$SUF"
  lab_souhrn
  exit $?
fi

# 1) hierarchie: skupina | očekávaný rodič
for r in "platform|$ROOT" "landingzones|$ROOT" "corp|$P-landingzones" "online|$P-landingzones" "sandbox|$ROOT" "decommissioned|$ROOT"; do
  mg="$P-${r%%|*}"; rodic="${r##*|}"
  over_rovno "$mg leží pod $rodic" \
    "$(az account management-group show --name "$mg" --no-register --query details.parent.name -o tsv 2>/dev/null)" \
    "$rodic" "část A2, skupinu založte nebo přesuňte pod $rodic"
done

# 2) předplatné v Corp
over_neprazdne "předplatné $SUB_NAME je v $P-corp" \
  "$(az account management-group show --name "$P-corp" --expand --no-register --query "children[?contains(id, '$SUB_ID')].name" -o tsv 2>/dev/null)" \
  "část A3; ověřte také, že máte vybrané své předplatné (az account show)"

# 3) přiřazení pravidel a role pro identitu
over_rovno "AcmeSoft baseline je přiřazená na $ROOT a vynucuje se" \
  "$(az policy assignment show --name acme-baseline --scope "$MGP/$ROOT" --query enforcementMode -o tsv 2>/dev/null)" \
  "Default" "část B3, az policy assignment create (nebo varianta Terraform, terraform apply v landing-zone/pravidla)"
over_rovno "baseline povoluje jen West Europe a North Europe" \
  "$(az policy assignment show --name acme-baseline --scope "$MGP/$ROOT" --query "join(' ', sort(parameters.allowedLocations.value))" -o tsv 2>/dev/null)" \
  "northeurope westeurope" "opravte parametr allowedLocations v kroku B3 (az policy assignment update -p …)"
MI=$(az policy assignment show --name acme-baseline --scope "$MGP/$ROOT" --query identity.principalId -o tsv 2>/dev/null)
over_aspon "identita přiřazení má role Tag Contributor a Contributor" \
  "$(az role assignment list --scope "$MGP/$ROOT" --fill-principal-name false --query "length([?principalId=='${MI:-zadna}'])" -o tsv 2>/dev/null)" 2 \
  "bez rolí nejde náprava (D1); dopřidělte role příkazem az role assignment create z kroku B3, viz Pasti"
REZIM=$(az policy assignment show --name corp-deny-pip --scope "$MGP/$P-corp" --query enforcementMode -o tsv 2>/dev/null)
over_neprazdne "zákaz veřejných IP je přiřazený na $P-corp" "$REZIM" "část B4, az policy assignment create --name corp-deny-pip"

# 4) testy
if [ "$REZIM" = "DoNotEnforce" ]; then
  info "corp-deny-pip je přepnutý na DoNotEnforce (úklid pro další cvičení), test zákazu přeskakuji"
else
  over_aspon "veřejnou IP v $RG_NOTAG by Azure Policy odmítla" "$(deny_pip "$RG_NOTAG")" 1 \
    "resource group z C3 musí existovat, předplatné musí být v Corp a přiřazení starší než pět minut"
fi
over_rovno "$RG_NOTAG dostala CostCenter" "$(az group show --name "$RG_NOTAG" --query tags.CostCenter -o tsv 2>/dev/null)" \
  "CC-UNASSIGNED" "část C3; pokud skupina vznikla dřív než přiřazení, smažte ji a založte znovu"
tag_nsg
over_rovno "$RG_OLD má po nápravě CostCenter" "$(az group show --name "$RG_OLD" --query tags.CostCenter -o tsv 2>/dev/null)" \
  "CC-UNASSIGNED" "část D1; stav úlohy: az policy remediation show --name rem-costcenter-$SUF --query provisioningState"
STAV=$(az policy state list --resource-group "$RG_OLD" --query "[].[policyDefinitionReferenceId, complianceState]" -o tsv 2>/dev/null | grep -i '^rgCostCenter' | head -1 | cut -f2)
over_rovno "Compliance hlásí $RG_OLD jako Compliant" "$STAV" "Compliant" \
  "spusťte az policy state trigger-scan --no-wait (celé předplatné, asi 8 minut) a zkuste to potom"
vyjimka corp-deny-pip

lab_souhrn
