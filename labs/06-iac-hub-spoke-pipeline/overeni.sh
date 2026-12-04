#!/usr/bin/env bash
# Lab 06: ověří body „Hotovo, když“, které jsou vidět v Azure. Jen čte, nic nemění.
# Část bez GitHubu (síť z Bicep) se kontroluje vždy, pipeline jen tehdy, když už existuje identita pro GitHub.
#   bash labs/06-iac-hub-spoke-pipeline/overeni.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Lab 06 Hub-spoke z kódu a pipeline" "$@"
HUB_RG="rg-hub-prod-weu-$SUF"; ESHOP_RG="rg-eshop-prod-weu-$SUF"; IAC_RG="rg-iac-prod-weu-$SUF"
MI="mi-github-hubspoke-weu-$SUF"

echo "Bez GitHubu, část A: síť z Bicep"
over_rovno "nasazení hub-spoke-$SUF skončilo úspěšně" \
  "$(az deployment sub show -n "hub-spoke-$SUF" --query properties.provisioningState -o tsv 2>/dev/null)" "Succeeded" \
  "Spusťte nasad.sh $SUF nebo az deployment sub create podle části A, chybu ukáže portál: Subscriptions > Deployments."
for v in "hub-prod hub-weu" "erp-prod erp-prod-weu" "eshop-prod eshop-prod-weu" "data-prod data-prod-weu"; do
  rg="rg-${v%% *}-weu-$SUF"; vnet="vnet-${v#* }-$SUF"
  over_neprazdne "síť $vnet existuje" "$(az network vnet show -g "$rg" -n "$vnet" --query id -o tsv 2>/dev/null)" \
    "Zkontrolujte suffix v main.bicepparam, musí být $SUF."
done
over_rovno "hub má tři peeringy ve stavu Connected" \
  "$(az network vnet peering list -g "$HUB_RG" --vnet-name "vnet-hub-weu-$SUF" --query "length([?peeringState=='Connected'])" -o tsv 2>/dev/null)" "3" \
  "Stav Initiated znamená, že chybí druhý směr. Nasazení z části A zopakujte."
over_neprazdne "resource group hubu má tag CostCenter" \
  "$(az group show -n "$HUB_RG" --query tags.CostCenter -o tsv 2>/dev/null)" "Tagy doplňuje main.bicep, nasazení zopakujte."

PRINCIPAL_ID=$(az identity show -g "$IAC_RG" -n "$MI" --query principalId -o tsv 2>/dev/null)
if [ -n "$PRINCIPAL_ID" ]; then
  echo "Pipeline, část C: identita pro GitHub"
  over_rovno "identita $MI má tři federovaná přihlášení z GitHubu" \
    "$(az identity federated-credential list -g "$IAC_RG" --identity-name "$MI" --query "length([?issuer=='https://token.actions.githubusercontent.com'])" -o tsv 2>/dev/null)" "3" \
    "Spusťte znovu pipelines/github-actions/setup-oidc.sh $SUF <účet>/<repo>."
  az identity federated-credential list -g "$IAC_RG" --identity-name "$MI" --query "[].subject" -o tsv 2>/dev/null | while read -r s; do info "$s"; done
  over_aspon "identita má roli Contributor" \
    "$(az role assignment list --all --query "length([?principalId=='$PRINCIPAL_ID' && roleDefinitionName=='Contributor'])" -o tsv 2>/dev/null)" 1 \
    "Přiřaďte roli Contributor na předplatné, ve sdíleném předplatném na svou resource group."
  over_rovno "účet úložiště pro stav nepovoluje sdílené klíče" \
    "$(az storage account list -g "$IAC_RG" --query "[0].allowSharedKeyAccess" -o tsv 2>/dev/null)" "false" \
    "Spusťte znovu setup-oidc.sh."

  echo "Pipeline, část D: změna nasazená z pipeline"
  over_aspon "v historii je úspěšné nasazení z GitHub Actions (hub-spoke-<číslo běhu>)" \
    "$(az deployment sub list --query "length([?starts_with(name, 'hub-spoke-') && name!='hub-spoke-$SUF' && properties.provisioningState=='Succeeded'])" -o tsv 2>/dev/null)" 1 \
    "Na GitHubu otevřete Actions > běh na main > Review deployments > Approve and deploy."
  over_rovno "síť e-shopu obsahuje podsíť snet-web" \
    "$(az network vnet subnet show -g "$ESHOP_RG" --vnet-name "vnet-eshop-prod-weu-$SUF" -n snet-web --query name -o tsv 2>/dev/null)" "snet-web" \
    "Podsíť přidává pull request v části D, po merge ještě schvalte nasazení."
else
  echo "Pipeline, části C a D: přeskočeno"
  info "identita $MI neexistuje, pipeline jste ještě nezačali (nebo ji uklidili)"
fi

echo "Co skript neuvidí (zkontrolujte sami)"
info "conftest nad vaším plánem končí 0 failures (část B)"
info "na GitHubu v Settings > Secrets and variables > Actions je prázdná záložka Secrets"
lab_souhrn
