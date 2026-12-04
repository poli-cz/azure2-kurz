#!/usr/bin/env bash
# Postaví celý Workshop 1 z kódu jedním během (hotové řešení). Hodí se, když vám ve workshopu dojde čas, nebo lektorovi na zkoušku.
#   bash labs/02-workshop1-landing-zone/nasad.sh s01 --sub AZURE-TRAIN-01
#   LAB_SDILENE=1 bash labs/02-workshop1-landing-zone/nasad.sh s01 --sub AZURE-TRAIN-01      sdílené předplatné (nic se nepřesouvá)
# Na nic se neptá a jde pustit opakovaně. Přesune jen předplatné, které už leží pod vaší AZ2-sXX, jiné odmítne.
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Workshop 1, hotové řešení" "$@"

KOD="$(cd "$(dirname "$0")/../../landing-zone" && pwd)"
ROOT="AZ2-$SUF"; P="az2-$SUF"
MGP="/providers/Microsoft.Management/managementGroups"
RG_TEST="rg-ws1-test-weu-$SUF"; RG_NOTAG="rg-ws1-notag-weu-$SUF"; RG_OLD="rg-ws1-old-weu-$SUF"
CEKANI="${LAB_CEKANI:-30}"      # sekundy mezi pokusy
konec() { echo "CHYBA  $1" >&2; exit 1; }

# v_mg skupina   vypíše ID předplatného, když leží přímo v ní
v_mg() { az account management-group show --name "$1" --expand --no-register --query "children[?contains(id, '$SUB_ID')].name" -o tsv 2>/dev/null; }
tag_rg() { az group show --name "$1" --query tags.CostCenter -o tsv 2>/dev/null; }
nsg_s_tagem() {
  local i=1 t
  while :; do
    az network nsg create --resource-group "$RG_TEST" --name "nsg-test-$SUF" --location westeurope -o none || konec "NSG se nepodařilo vytvořit"
    t=$(az network nsg show --resource-group "$RG_TEST" --name "nsg-test-$SUF" --query tags.CostCenter -o tsv)
    if [ -n "$t" ]; then return 0; fi
    if [ "$i" -ge 30 ]; then konec "NSG ani po $i pokusech nezdědil CostCenter, zkontrolujte přiřazení iniciativy"; fi
    info "pravidlo ještě neplatí, čekám ($i/30)"; i=$((i + 1)); sleep "$CEKANI"
  done
}
# vyjimka id-přiřazení [další parametry]
vyjimka() {
  local prirazeni="$1"; shift
  if [ -n "$(az policy exemption show --name "ex-pip-ws1-$SUF" --resource-group "$RG_TEST" --query name -o tsv 2>/dev/null)" ]; then info "výjimka už existuje"; return 0; fi
  az policy exemption create --name "ex-pip-ws1-$SUF" --resource-group "$RG_TEST" --policy-assignment "$prirazeni" "$@" \
    --exemption-category Waiver --expires-on 2026-12-08T16:00:00Z --display-name "Dočasná výjimka pro test veřejné IP" \
    --description "Workshop 1, schválil platformní tým" -o none || konec "výjimku se nepodařilo založit"
}

if [ "${LAB_SDILENE:-0}" = "1" ]; then
  case "$SUB_NAME" in AZURE-TRAIN*) ;; *) konec "$SUB_NAME není tréninkové předplatné AZURE-TRAIN-XX" ;; esac
  echo "1/3 definice na předplatném a iniciativa na $RG_TEST"
  az deployment sub create --location westeurope --name "ws1-shared-$SUF" --template-file "$KOD/shared/rg-variant.bicep" \
    --parameters suffix="$SUF" -o none || konec "nasazení selhalo, potřebujete roli Owner s podmínkou na předplatném"
  echo "2/3 NSG, který zdědí CostCenter (čeká, až pravidlo začne platit, asi 5 minut)"
  nsg_s_tagem
  echo "3/3 výjimka na veřejnou IP"
  vyjimka "$(az policy assignment show --name "acme-baseline-$SUF" --resource-group "$RG_TEST" --query id -o tsv)" \
    --policy-definition-reference-ids denyPublicIp
  echo "-- hotovo. Hned teď má smysl: bash labs/02-workshop1-landing-zone/overeni.sh $SUF"
  exit 0
fi

# pojistka: skript nesmí přesunout cizí ani produkční předplatné
if [ -n "$(v_mg "$P-corp")" ]; then PRESUN=0
elif [ -n "$(v_mg "$ROOT")" ]; then PRESUN=1
else konec "předplatné $SUB_NAME neleží pod $ROOT. Vyberte své přes --sub, u sdíleného předplatného nastavte LAB_SDILENE=1"; fi

echo "1/7 resource group bez tagů z doby před pravidly, $RG_OLD"
if [ "$(az group exists -n "$RG_OLD")" = "true" ]; then info "už existuje"
else az group create --name "$RG_OLD" --location westeurope -o none || konec "resource group se nepodařilo vytvořit"; fi

echo "2/7 hierarchie management groups pod $ROOT"
az deployment mg create --management-group-id "$ROOT" --location westeurope --name "ws1-hierarchy-$SUF" \
  --template-file "$KOD/01-hierarchy.bicep" --parameters suffix="$SUF" -o none || konec "hierarchie se nepodařila, viz Pasti v zadání"

echo "3/7 předplatné $SUB_NAME do $P-corp"
if [ "$PRESUN" -eq 0 ]; then info "už tam je"
else
  i=1
  until az account management-group subscription add --name "$P-corp" --subscription "$SUB_ID" -o none; do
    if [ "$i" -ge 5 ]; then konec "předplatné se nepodařilo přesunout"; fi
    info "nová skupina se ještě nepropsala, čekám ($i/5)"; i=$((i + 1)); sleep "$CEKANI"
  done
fi

echo "4/7 definice, iniciativa, přiřazení a role pro identitu"
i=1; pokus=1
until CHYBOVY=$(az deployment mg create --management-group-id "$ROOT" --location westeurope --name "ws1-policies-$SUF" \
  --template-file "$KOD/02-policies.bicep" --parameters suffix="$SUF" pokus="$pokus" --only-show-errors -o none 2>&1); do
  if [ "$i" -ge 8 ]; then printf '%s\n' "$CHYBOVY" >&2; konec "pravidla se nepodařilo nasadit"; fi
  case "$CHYBOVY" in
    *RoleAssignmentUpdateNotPermitted*) pokus=$((pokus + 1)); info "zůstaly role staré identity, zakládám nové (pokus=$pokus)" ;;
    *) info "skupina $P-corp se ještě nepropsala nebo identita nevznikla, čekám ($i/8)"; sleep "$CEKANI" ;;
  esac
  i=$((i + 1))
done

echo "5/7 testovací skupiny a NSG (čeká, až pravidla začnou platit, asi 5 minut)"
i=1
while [ -z "$(tag_rg "$RG_NOTAG")" ]; do
  # opakované založení bez tagů je změna, Modify při ní tag doplní, jakmile přiřazení platí
  az group create --name "$RG_NOTAG" --location westeurope -o none || konec "resource group $RG_NOTAG se nepodařilo vytvořit"
  if [ -n "$(tag_rg "$RG_NOTAG")" ]; then break; fi
  if [ "$i" -ge 30 ]; then konec "tag se ani po $i pokusech nedoplnil, zkontrolujte přiřazení acme-baseline"; fi
  info "pravidla ještě neplatí, čekám ($i/30)"; i=$((i + 1)); sleep "$CEKANI"
done
az group create --name "$RG_TEST" --location westeurope -o none \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=test Application=internal DataClass=internal || konec "resource group $RG_TEST se nepodařilo vytvořit"
nsg_s_tagem

echo "6/7 náprava $RG_OLD"
if [ -n "$(tag_rg "$RG_OLD")" ]; then info "tag už má"
else
  BASELINE=$(az policy assignment show --name acme-baseline --scope "$MGP/$ROOT" --query id -o tsv)
  i=1
  while [ -z "$(tag_rg "$RG_OLD")" ]; do
    case "$(az policy remediation show --name "rem-costcenter-$SUF" --query provisioningState -o tsv 2>/dev/null)" in
      ""|Succeeded|Failed|Canceled|Complete)
        # hotová úloha, po které tag chybí (role identity se tehdy ještě nepropsala), se nahradí novou
        az policy remediation delete --name "rem-costcenter-$SUF" -o none 2>/dev/null
        az policy remediation create --name "rem-costcenter-$SUF" --policy-assignment "$BASELINE" \
          --definition-reference-id rgCostCenter --resource-discovery-mode ReEvaluateCompliance -o none || info "úlohu se zatím nepodařilo založit" ;;
    esac
    if [ "$i" -ge 30 ]; then konec "náprava nedoběhla, stav ukáže Policy > Remediation > Remediation tasks"; fi
    info "úloha nápravy běží, čekám ($i/30)"; i=$((i + 1)); sleep "$CEKANI"
  done
fi

echo "7/7 výjimka na veřejnou IP a přepočet Compliance"
vyjimka "$(az policy assignment show --name corp-deny-pip --scope "$MGP/$P-corp" --query id -o tsv)"
az policy state trigger-scan --resource-group "$RG_OLD" --no-wait
az policy state trigger-scan --resource-group "$RG_TEST" --no-wait
echo "-- hotovo. Za 10 minut spusťte: bash labs/02-workshop1-landing-zone/overeni.sh $SUF"
echo "   Zákaz veřejných IP začne na přesunutém předplatném platit nejpozději za 30 minut, do té doby u něj může být CHYBA."
