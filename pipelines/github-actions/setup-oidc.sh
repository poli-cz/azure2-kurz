#!/bin/bash
# Příprava přihlášení GitHub Actions do Azure bez tajemství (spusťte v Cloud Shellu, Bash). Skript lze spustit opakovaně.
# Vytvoří: resource group, user-assigned managed identity, tři federovaná přihlášení (PR, main, environment production),
# role pro identitu a účet úložiště pro Terraform state (přístup jen přes Entra ID).
#   ./setup-oidc.sh s01 <github-uzivatel>/<repo>
#   ./setup-oidc.sh s01 <github-uzivatel>/<repo> rg-s01-shared     # sdílené předplatné: role jen na vaši RG
#
# Repo vytvořené po 15. 7. 2026 (i fork) posílá v tokenu subject s čísly účtu a repa:
#   repo:<účet>@<id účtu>/<repo>@<id repa>:environment:production
# Čísla skript zjistí z GitHubu. Když GitHub neodpoví (limit dotazů, soukromé repo), otevřete v prohlížeči
# https://api.github.com/repos/<účet>/<repo> a předejte je: GITHUB_OWNER_ID=… GITHUB_REPO_ID=… ./setup-oidc.sh …
set -euo pipefail
SFX="${1:?přípona, např. s01}"; REPO="${2:?github repo ve tvaru uzivatel/repo}"; SHARED_RG="${3:-}"
LOC=westeurope
RG="rg-iac-prod-weu-$SFX"
MI="mi-github-hubspoke-weu-$SFX"
SA="sttfstateweu$SFX"
SUB=$(az account show --query id -o tsv)
TAGS=(CostCenter=CC-PLATFORM Owner=platforma@acmesoft.example Environment=prod Application=internal DataClass=internal)

# 1. Subject: přesně ten tvar, který GitHub pošle v tokenu
if [ -n "${GITHUB_OWNER_ID:-}" ] && [ -n "${GITHUB_REPO_ID:-}" ]; then
  PREFIX="repo:${REPO%%/*}@$GITHUB_OWNER_ID/${REPO#*/}@$GITHUB_REPO_ID"
else
  JSON=$(gh api "repos/$REPO" 2>/dev/null || curl -fsS "https://api.github.com/repos/$REPO") || {
    echo "CHYBA: GitHub nevrátil údaje o repu $REPO. Zkontrolujte název, nebo předejte GITHUB_OWNER_ID a GITHUB_REPO_ID (viz začátek skriptu)." >&2; exit 1; }
  PREFIX=$(printf '%s' "$JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin); o = d["owner"]
new = d["created_at"] >= "2026-07-15"
print("repo:%s@%s/%s@%s" % (o["login"], o["id"], d["name"], d["id"]) if new else "repo:" + d["full_name"])')
fi
echo "Subject z GitHubu začíná: $PREFIX"

# 2. Identita a federovaná přihlášení (po jednom, souběžné vytváření končí chybou 409)
az group create -n "$RG" -l "$LOC" --tags "${TAGS[@]}" -o none
az identity create -g "$RG" -n "$MI" -l "$LOC" --tags "${TAGS[@]}" -o none
CLIENT_ID=$(az identity show -g "$RG" -n "$MI" --query clientId -o tsv)
PRINCIPAL_ID=$(az identity show -g "$RG" -n "$MI" --query principalId -o tsv)
for fc in "pr|pull_request" "main|ref:refs/heads/main" "production|environment:production"; do
  az identity federated-credential create -g "$RG" --identity-name "$MI" --name "github-${fc%%|*}" \
    --issuer https://token.actions.githubusercontent.com --subject "$PREFIX:${fc#*|}" \
    --audiences api://AzureADTokenExchange -o none
done

# 3. Role: Contributor na předplatné (Bicep nasazuje na úrovni předplatného), ve sdíleném předplatném jen na vaši RG
SCOPE="/subscriptions/$SUB"; [ -n "$SHARED_RG" ] && SCOPE="/subscriptions/$SUB/resourceGroups/$SHARED_RG"
az role assignment create --assignee-object-id "$PRINCIPAL_ID" --assignee-principal-type ServicePrincipal \
  --role Contributor --scope "$SCOPE" -o none

# 4. Účet úložiště pro Terraform state: bez klíčů, bez anonymního přístupu, s verzemi blobů.
#    Název musí být jedinečný v celém Azure. Když je obsazený, přidá se začátek ID předplatného.
HAVE=$(az storage account list -g "$RG" --query "[0].name" -o tsv)
if [ -n "$HAVE" ]; then SA="$HAVE"
elif [ "$(az storage account check-name -n "$SA" --query nameAvailable -o tsv)" = "false" ]; then SA="$SA${SUB:0:4}"; fi
az storage account create -g "$RG" -n "$SA" -l "$LOC" --sku Standard_GRS --kind StorageV2 \
  --min-tls-version TLS1_2 --allow-blob-public-access false --allow-shared-key-access false \
  --tags "${TAGS[@]}" -o none
az storage account blob-service-properties update -g "$RG" -n "$SA" --enable-versioning true \
  --enable-delete-retention true --delete-retention-days 30 -o none
SA_ID=$(az storage account show -g "$RG" -n "$SA" --query id -o tsv)
ME=$(az ad signed-in-user show --query id -o tsv)
for p in "$PRINCIPAL_ID:ServicePrincipal" "$ME:User"; do
  az role assignment create --assignee-object-id "${p%%:*}" --assignee-principal-type "${p#*:}" \
    --role "Storage Blob Data Contributor" --scope "$SA_ID" -o none
done
echo "Čekám, až se nová role projeví (nejvýš 5 minut)…"
HOTOVO=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if az storage container create --account-name "$SA" -n tfstate --auth-mode login -o none 2>/dev/null; then HOTOVO=1; break; fi
  sleep "${CEKANI:-30}"
done
[ $HOTOVO = 1 ] || echo "POZOR: kontejner tfstate se nepodařilo vytvořit. Za pár minut spusťte skript znovu (potřebuje ho jen Terraform pipeline)."

cat <<OUT

Hotovo. Do GitHubu (Settings > Secrets and variables > Actions > Variables) zadejte:
  AZURE_CLIENT_ID       = $CLIENT_ID
  AZURE_TENANT_ID       = $(az account show --query tenantId -o tsv)
  AZURE_SUBSCRIPTION_ID = $SUB
  TFSTATE_RG            = $RG
  TFSTATE_SA            = $SA
A vytvořte environment "production" s Required reviewers (Settings > Environments).
OUT
