# finops – budget, dědění tagu, export nákladů a kalkulačka

Kód ke kapitole **FinOps** a k **Mini-labu 8** (zadání v [`labs/08-finops.md`](../labs/08-finops.md)).

## Co je ve složce

| Soubor | Co dělá |
|---|---|
| `terraform/main.tf` | Terraform (azurerm `~> 5.0`): přiřazení vestavěné politiky **Inherit a tag from the resource group if missing** se system-assigned identitou a rolí Contributor, action group `ag-finops-sXX` s e-mailem a měsíční budget `budget-finops-sXX` na resource group (Actual 50 %, Actual 100 % s action group, Forecasted 100 %) |
| `terraform/export.tf` | volitelně (`create_export = true`) storage account a denní export nákladů resource group ve formátu FOCUS (Parquet) |
| `terraform/variables.tf`, `versions.tf`, `providers.tf`, `outputs.tf` | proměnné (`suffix`, `email`, `amount`, `create_budget`, `create_export`), verze a provider; stav je lokální |
| `budget/simulace.py`, `budget/ukazka-denni-naklady.csv` | náhrada budgetu pro nové předplatné: nad **smyšlenými** denními náklady vypíše, kdy který práh pošle upozornění |
| `policy/inherit-costcenter-rg.json` | vlastní obdoba téže politiky (Modify, role Tag Contributor) pro Policy as Code |
| `policy/require-costcenter-rg.json` | zákaz resource group bez tagu `CostCenter` (Deny, parametrizovatelný efekt) |
| `export/showback.py` | showback z exportu FOCUS: náklady podle `CostCenter`, rozpočítání platformy, podíl nákladů s tagem, Effective Savings Rate |
| `export/sample-focus.csv` | **smyšlená** ukázková data ve formátu FOCUS, aby šel skript vyzkoušet hned |
| `export/dotazy.kql` | dotazy KQL pro FinOps hubs (Data Explorer nebo Fabric) |
| `kalkulacka/ri-vs-sp.py` | ceny VM z Azure Retail Prices API: PAYG, Savings Plan, rezervace, Spot, bod zvratu |
| `kalkulacka/README.md` | výpočet ze slidů krok za krokem, včetně modelové flotily AcmeSoft |

## Jak spustit (Cloud Shell, Bash)

```bash
cd ~/azure2-kurz/finops
RG=rg-finops-s01
az group create -n $RG -l westeurope --tags CostCenter=CC-ESHOP Owner=eshop@acmesoft.example \
  Environment=dev Application=eshop DataClass=internal
# dědění tagu, action group a budget (Plan: 4 to add)
cd terraform
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
terraform init
terraform plan -var suffix=s01 -var email=vas.email@example.com -out=tfplan
terraform apply tfplan
# volitelně export (provider registrujte jednou za předplatné)
az provider register --namespace Microsoft.CostManagementExports
terraform apply -var suffix=s01 -var email=vas.email@example.com -var create_export=true
cd ..
# showback a kalkulačka
python3 export/showback.py export/sample-focus.csv
python3 budget/simulace.py
python3 kalkulacka/ri-vs-sp.py Standard_D4s_v5
```

## Co se vytvoří a kolik to stojí

- Budget a přiřazení politiky jsou zdarma, několik e-mailů z action group stojí zanedbatelně.
- Storage account exportu stojí jednotky centů měsíčně; exporty samotné se neplatí.
- Kalkulačka a showback jen čtou veřejné API a lokální soubor.

## Poznámky

- Budget začíná 1. dnem aktuálního měsíce (`formatdate` nad `timestamp()`, další plány datum nemění díky `ignore_changes`)
  a platí do `end_date`.
- U nového předplatného může trvat až 48 hodin, než jde založit budget a export a než se objeví data. Do té doby nasaďte
  Terraform s `-var create_budget=false` (vznikne politika a action group) a pracujte s ukázkovými daty (`simulace.py`, `showback.py`).
- Export FOCUS a dědění tagů v Cost Management podporují jen některé typy smluv (EA, MCA); u jiných předplatných
  použijte export typu Cost and usage details (actual).
- Ve sdíleném předplatném vše přiřazujte jen na svou resource group.

## Úklid

```bash
bash ~/azure2-kurz/labs/08-finops/uklid.sh s01              # vypíše, co by smazal
bash ~/azure2-kurz/labs/08-finops/uklid.sh s01 --provest    # opravdu smaže
```

Skript maže jen `rg-finops-s01`, budget a export na ní a místní stav Terraformu. Budgetu lektora na předplatném se nedotkne.
Terraform dokáže totéž příkazem `terraform destroy` se stejnými `-var`, resource group ale založil `az group create`, a proto zůstane.
