#!/usr/bin/env bash
# Ověří přípravu (lab 00). Jen čte. Spuštění: bash labs/00-priprava/overeni.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Lab 00 – příprava" "$@"
N="${SUF#s}"; MG="AZ2-$SUF"

UCET=$(az account show --query user.name -o tsv 2>/dev/null)
case "$UCET" in
  "student$N@"*) ok "přihlášený účet $UCET" ;;
  *) chyba "přihlášený účet $UCET neodpovídá příponě $SUF" "přihlaste se v anonymním okně účtem student$N" ;;
esac
case "$SUB_NAME" in
  AZURE-TRAIN-*) ok "vybrané předplatné $SUB_NAME" ;;
  *) chyba "vybrané předplatné je $SUB_NAME" "az account set --subscription AZURE-TRAIN-$N" ;;
esac
over_neprazdne "vidíte management group $MG" \
  "$(az account management-group show --name "$MG" --query id -o tsv 2>/dev/null)" \
  "obnovte stránku portálu, práva se projeví do několika minut; jinak se ozvěte lektorovi"
over_neprazdne "máte na $MG roli Owner s podmínkou" \
  "$(az role assignment list --assignee "$UCET" --scope "/providers/Microsoft.Management/managementGroups/$MG" \
      --query "[?roleDefinitionName=='Owner' && condition!=null] | [0].id" -o tsv 2>/dev/null)" \
  "roli přiděluje lektor"
for nastroj in az git terraform; do
  over_neprazdne "nástroj $nastroj je k dispozici" "$(command -v "$nastroj")" "použijte Cloud Shell v režimu Bash"
done
lab_souhrn
