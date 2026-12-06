#!/usr/bin/env bash
# Úklid Workshopu 2. Spouštějte až po Mini-labu 7, který pracuje ve stejném workspace.
#   bash labs/05-workshop2-sentinel/uklid.sh s01              vypíše, co by smazal
#   bash labs/05-workshop2-sentinel/uklid.sh s01 --provest    maže
# Pořadí je důležité. Nastavení, které posílá Activity log do workspace, leží na předplatném. Smazání resource group
# se ho netýká a osiřelé by blokovalo jedno z pěti míst, proto se maže zvlášť a před workspace.
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Úklid Workshopu 2" "$@"
. "$(dirname "$0")/spolecne.sh"

echo
echo "POZOR  Workspace $LAW používá i Mini-lab 7 (KQL, SLO a alerty). Když ho ještě nemáte hotový, teď nemažte."
lab7=$(az resource list -g "$RG" --query "[?name=='ag-ops-$SUF' || name=='alr-delete-$SUF' || name=='apr-udrzba-$SUF'].name" -o tsv 2>/dev/null | tr '\n' ' ')
if [ -n "$lab7" ]; then info "v $RG jsou i zdroje Mini-labu 7, smažou se také: $lab7"; fi
if [ "$LAB_PROVEST" -eq 1 ] && [ -t 0 ]; then
  printf 'Máte Mini-lab 7 hotový a chcete vše smazat? Napište ano: '; read -r odpoved
  if [ "$odpoved" != "ano" ]; then echo "Nic se nesmazalo."; exit 0; fi
fi
echo

# 1. diagnostic settings na předplatném (jen ty, které míří do workspace tohoto labu)
nastaveni=$(activity_nastaveni)
if [ -z "$nastaveni" ]; then info "na předplatném není diagnostic setting do $LAW"; fi

# 2. přiřazení politiky z průvodce konektoru. Maže se před nastavením, jinak by ho politika mohla založit znovu.
prirazeni=$(az rest --method get --url "/subscriptions/$SUB_ID/providers/Microsoft.Authorization/policyAssignments?api-version=2023-04-01&\$filter=atExactScope()" \
  --query "value[?ends_with(properties.policyDefinitionId, '$POLICY_ACTIVITY') && properties.parameters.logAnalytics.value && ends_with(properties.parameters.logAnalytics.value, '/$LAW')].[name, identity.principalId]" \
  -o tsv 2>/dev/null)
if [ -n "$prirazeni" ]; then
  while read -r nazev identita; do
    smaz "přiřazení politiky $nazev (konektor Azure Activity)" az policy assignment delete -n "$nazev" --scope "/subscriptions/$SUB_ID" </dev/null
    case "$identita" in ''|None) continue ;; esac
    # role, které průvodce přidělil identitě přiřazení, by po smazání zůstaly jako „Identity not found“
    role=$(az rest --method get --url "/subscriptions/$SUB_ID/providers/Microsoft.Authorization/roleAssignments?api-version=2022-04-01&\$filter=principalId eq '$identita'" \
      --query "value[].id" -o tsv 2>/dev/null </dev/null)
    for r in $role; do smaz "role identity přiřazení" az role assignment delete --ids "$r" </dev/null; done
  done <<EOF
$prirazeni
EOF
fi
if [ -n "$nastaveni" ]; then
  while read -r n; do
    smaz "diagnostic setting předplatného $n" az monitor diagnostic-settings subscription delete -n "$n" --yes </dev/null
  done <<EOF
$nastaveni
EOF
fi

# 3. workspace natrvalo. Bez --force by 14 dní čekal v soft delete a nový se stejným názvem by obnovil stará data.
if az monitor log-analytics workspace show -g "$RG" -n "$LAW" -o none 2>/dev/null; then
  smaz "workspace $LAW včetně Sentinelu a dat, natrvalo" az monitor log-analytics workspace delete -g "$RG" -n "$LAW" --force true --yes
fi

# 4. zbytek (playbook, připojení, testovací NSG)
smaz_rg "$RG"

# 5. lokální stav Terraformu z nasad.sh (sentinel/terraform), po smazání zdrojů už nic nepopisuje
TF="$(cd "$(dirname "$0")/../../sentinel/terraform" && pwd)"
if [ -f "$TF/terraform.tfstate" ]; then
  smaz "lokální stav Terraformu v sentinel/terraform" rm -f "$TF/terraform.tfstate" "$TF/terraform.tfstate.backup"
fi
uklid_souhrn
