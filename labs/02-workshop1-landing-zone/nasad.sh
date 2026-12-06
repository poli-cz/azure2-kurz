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
LOC=westeurope
MSG_CORP="V Corp landing zone nejsou veřejné IP adresy povolené. Použijte Private Endpoint nebo publikaci přes hub. Výjimku schvaluje platformní tým."

# definice název-v-azure soubor [--management-group X]   vlastní definice z landing-zone/policies (stejné příkazy jako část B1)
definice() {
  local nazev="$1" f="$KOD/policies/$2" rezim=All popis="AcmeSoft: tag CostCenter na resource group (Modify)"; shift 2
  case "$f" in *deny-public-ip) rezim=Indexed; popis="AcmeSoft: zákaz veřejných IP adres (Corp)" ;; esac
  az policy definition create --name "$nazev" "$@" --display-name "$popis" --mode "$rezim" \
    --rules "$f.rules.json" --params "$f.params.json" -o none || konec "definici $nazev se nepodařilo založit"
}
# iniciativa název soubor-definic [--management-group X]   (část B2; v souboru se dosadí {SUF} a {SUB})
iniciativa() {
  local nazev="$1" defs="$2" jmeno="AcmeSoft baseline"; shift 2
  [ "$nazev" = acme-baseline ] || jmeno="AcmeSoft baseline ($SUF, sdílené předplatné)"
  az policy set-definition create --name "$nazev" "$@" --display-name "$jmeno" --params "$KOD/az/baseline-params.json" \
    --definitions "$(sed "s/{SUF}/$SUF/g; s/{SUB}/$SUB_ID/g" "$KOD/az/$defs")" -o none || konec "iniciativu $nazev se nepodařilo založit"
}
# role_identity principal-id scope   identita přiřazení dostane Tag Contributor a Contributor (část B3)
role_identity() {
  local mi="$1" i=1
  [ -n "$mi" ] || konec "přiřazení nemá identitu"
  for role in "Tag Contributor" Contributor; do
    if [ -n "$(az role assignment list --scope "$2" --assignee "$mi" --role "$role" --query "[0].id" -o tsv 2>/dev/null)" ]; then continue; fi
    until az role assignment create --assignee-object-id "$mi" --assignee-principal-type ServicePrincipal --role "$role" --scope "$2" -o none 2>/dev/null; do
      if [ "$i" -ge 10 ]; then konec "roli $role pro identitu přiřazení se nepodařilo přidělit"; fi
      info "identita se ještě nepropsala do Entra ID, čekám ($i/10)"; i=$((i + 1)); sleep "$CEKANI"
    done
  done
}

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
  az group create --name "$RG_TEST" --location "$LOC" -o none \
    --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=test Application=internal DataClass=internal || konec "resource group $RG_TEST se nepodařilo vytvořit"
  for d in acme-rg-costcenter-modify acme-deny-public-ip; do definice "$d-$SUF" "$d"; done
  iniciativa "acme-baseline-$SUF" sdilene-definitions.json
  if [ -z "$(az policy assignment show --name "acme-baseline-$SUF" --resource-group "$RG_TEST" --query id -o tsv 2>/dev/null)" ]; then
    az policy assignment create --name "acme-baseline-$SUF" --display-name "AcmeSoft baseline ($SUF, resource group)" --resource-group "$RG_TEST" \
      --policy-set-definition "/subscriptions/$SUB_ID/providers/Microsoft.Authorization/policySetDefinitions/acme-baseline-$SUF" \
      -p '{"allowedLocations":{"value":["westeurope","northeurope"]}}' --mi-system-assigned --location "$LOC" -o none \
      || konec "přiřazení se nepodařilo, potřebujete roli Owner s podmínkou na předplatném"
  fi
  role_identity "$(az policy assignment show --name "acme-baseline-$SUF" --resource-group "$RG_TEST" --query identity.principalId -o tsv)" "/subscriptions/$SUB_ID/resourceGroups/$RG_TEST"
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
for r in "platform|$ROOT" "landingzones|$ROOT" "sandbox|$ROOT" "decommissioned|$ROOT" "corp|$P-landingzones" "online|$P-landingzones"; do
  mg="$P-${r%%|*}"
  if [ -n "$(az account management-group show --name "$mg" --no-register --query name -o tsv 2>/dev/null)" ]; then info "$mg už existuje"; continue; fi
  i=1
  until az account management-group create --name "$mg" --display-name "$mg" --parent "${r##*|}" -o none; do
    if [ "$i" -ge 5 ]; then konec "skupinu $mg se nepodařilo založit, viz Pasti v zadání"; fi
    info "nadřazená skupina se ještě nepropsala, čekám ($i/5)"; i=$((i + 1)); sleep "$CEKANI"
  done
done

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
DEFS="$MGP/$ROOT/providers/Microsoft.Authorization/policyDefinitions/"
for d in acme-rg-costcenter-modify acme-deny-public-ip; do definice "$d" "$d" --management-group "$ROOT"; done
iniciativa acme-baseline baseline-definitions.json --management-group "$ROOT"
if [ -z "$(az policy assignment show --name acme-baseline --scope "$MGP/$ROOT" --query id -o tsv 2>/dev/null)" ]; then
  az policy assignment create --name acme-baseline --display-name "AcmeSoft baseline ($P)" --scope "$MGP/$ROOT" \
    --policy-set-definition "$MGP/$ROOT/providers/Microsoft.Authorization/policySetDefinitions/acme-baseline" \
    -p '{"allowedLocations":{"value":["westeurope","northeurope"]}}' --mi-system-assigned --location "$LOC" \
    --identity-scope "$MGP/$ROOT" --role "Tag Contributor" -o none || konec "přiřazení acme-baseline se nepodařilo"
fi
role_identity "$(az policy assignment show --name acme-baseline --scope "$MGP/$ROOT" --query identity.principalId -o tsv)" "$MGP/$ROOT"
if [ -z "$(az policy assignment show --name corp-deny-pip --scope "$MGP/$P-corp" --query id -o tsv 2>/dev/null)" ]; then
  i=1
  until az policy assignment create --name corp-deny-pip --display-name "Corp – zákaz veřejných IP" --scope "$MGP/$P-corp" \
      --policy "${DEFS}acme-deny-public-ip" -o none; do
    if [ "$i" -ge 8 ]; then konec "přiřazení corp-deny-pip se nepodařilo"; fi
    info "skupina $P-corp se ještě nepropsala, čekám ($i/8)"; i=$((i + 1)); sleep "$CEKANI"
  done
  az policy assignment non-compliance-message create --name corp-deny-pip --scope "$MGP/$P-corp" --message "$MSG_CORP" -o none
fi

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
# sken celého předplatného, sken jedné resource group nevyhodnotí skupinu samotnou
az policy state trigger-scan --no-wait
echo "-- hotovo. Za 10 minut spusťte: bash labs/02-workshop1-landing-zone/overeni.sh $SUF"
echo "   Zákaz veřejných IP začne na přesunutém předplatném platit nejpozději za 30 minut, do té doby u něj může být CHYBA."
