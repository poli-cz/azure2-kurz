# pipelines – nasazení hub-spoke z gitu s kontrolou a schválením

Pipeline pro Terraform v [`../hub-spoke/terraform/`](../hub-spoke/terraform/) ve dvou systémech. Obě dělají totéž:
**kontrola kódu → náhled změn (`terraform plan`) → kontrola pravidel → schválení člověkem → `terraform apply` schváleného plánu**.
Do Azure se přihlašují bez tajemství přes **workload identity federation** (OIDC).

| Soubor | Systém | Kroky |
|---|---|---|
| `github-actions/hub-spoke-terraform.yml` | GitHub Actions | fmt, validate, Checkov, `terraform plan`, conftest nad plánem, `apply` uloženého plánu v environment `production` |
| `github-actions/setup-oidc.sh` | Cloud Shell | managed identity, 3 federovaná přihlášení, role, účet úložiště pro Terraform state |
| `azure-devops/azure-pipelines-terraform.yml` | Azure Pipelines | stejné kroky, service connection s workload identity federation, environment `acmesoft-prod` s Approvals |

## Jak to funguje (GitHub Actions)

1. `setup-oidc.sh` vytvoří user-assigned managed identity `mi-github-hubspoke-weu-s01` a na ní tři federovaná
   přihlášení (federated credentials). Každé odpovídá jednomu „subject“ tokenu z GitHubu:
   `repo:<uživatel>@<id>/<repo>@<id>:pull_request`, `…:ref:refs/heads/main` a `…:environment:production`. Čísla účtu a repa
   mají repa vytvořená po 15. 7. 2026, skript je zjistí z GitHubu sám.
2. Workflow má `permissions: id-token: write`, GitHub mu vydá krátkodobý token a provider azurerm (`ARM_USE_OIDC=true`)
   ho v Entra ID vymění za přístupový token identity. V GitHubu jsou jen identifikátory v proměnných (Variables), žádné heslo ani klíč.
3. Úloha nasazení běží v environment `production` s **Required reviewers**, čeká tedy na schválení.
   Terraform aplikuje přesně ten plán, který prošel kontrolou (`terraform apply tfplan`). Stav leží v Azure Storage
   a při běhu ho Terraform zamkne, dva běhy se proto nepřepíšou.

Federovaných přihlášení smí mít jedna identita nejvýš 20 a subject se musí shodovat přesně (bez zástupných znaků).

## Jak spustit

Postup krok za krokem je v [labs/06-iac-hub-spoke-pipeline.md](../labs/06-iac-hub-spoke-pipeline.md). Zkráceně:

```bash
./pipelines/github-actions/setup-oidc.sh s01 <github-uzivatel>/<repo>
# do GitHubu: proměnné AZURE_CLIENT_ID, AZURE_TENANT_ID, AZURE_SUBSCRIPTION_ID, TFSTATE_RG, TFSTATE_SA
# environment "production" s Required reviewers, workflow zkopírovat do .github/workflows/
```

## Kolik to stojí

GitHub Actions jsou pro veřejná repa na standardních runnerech zdarma, soukromá repa mají měsíční kvótu minut
podle plánu. Managed identita a federovaná přihlášení jsou zdarma. Účet úložiště pro stav stojí centy měsíčně
(Hot GRS 0,0392 USD za GB a měsíc, West Europe, listopad 2026). Cenu nasazených zdrojů viz [`../hub-spoke/`](../hub-spoke/).

## Úklid

```bash
az group delete -n rg-iac-prod-weu-s01 --yes      # identita, federovaná přihlášení, účet se stavem
az role assignment list --all --query "[?principalType=='ServicePrincipal' && principalName=='']" -o table   # přiřazení po smazané identitě (v portálu „Identity not found“) smažte
```
