# finops – budget, dědění tagu, export nákladů a kalkulačka

Kód ke kapitole **FinOps** a k **Mini-labu 8** (zadání v [`labs/08-finops.md`](../labs/08-finops.md)).

## Co je ve složce

| Soubor | Co dělá |
|---|---|
| `budget/main.bicep`, `budget/main.bicepparam` | action group `ag-finops-sXX` s e-mailem a měsíční budget `budget-finops-sXX` na resource group (Actual 50 %, Actual 100 % s action group, Forecasted 100 %) |
| `budget/simulace.py`, `budget/ukazka-denni-naklady.csv` | náhrada budgetu pro nové předplatné: nad **smyšlenými** denními náklady vypíše, kdy který práh pošle upozornění |
| `policy/assign-inherit-tag.bicep` | přiřazení vestavěné politiky **Inherit a tag from the resource group if missing** na resource group, se system-assigned identitou a rolí Contributor |
| `policy/inherit-costcenter-rg.json` | vlastní obdoba téže politiky (Modify, role Tag Contributor) pro Policy as Code |
| `policy/require-costcenter-rg.json` | zákaz resource group bez tagu `CostCenter` (Deny, parametrizovatelný efekt) |
| `export/export.bicep` | storage account a denní export nákladů ve formátu FOCUS (CSV nebo Parquet) |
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
# dědění tagu
az deployment group create -g $RG -f policy/assign-inherit-tag.bicep -p suffix=s01
# action group a budget
az deployment group create -g $RG -f budget/main.bicep -p suffix=s01 email=vas.email@example.com amount=10
# volitelně export (poskytovatel registrujte jednou za předplatné)
az provider register --namespace Microsoft.CostManagementExports
az deployment group create -g $RG -f export/export.bicep -p suffix=s01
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

- Budget začíná 1. dnem aktuálního měsíce (`utcNow('yyyy-MM-01')`) a sám se smaže po `endDate`.
- U nového předplatného může trvat až 48 hodin, než jde založit budget a export a než se objeví data. Do té doby nasaďte
  šablonu s `-p createBudget=false` (vznikne jen action group) a pracujte s ukázkovými daty (`simulace.py`, `showback.py`).
- Export FOCUS a dědění tagů v Cost Management podporují jen některé typy smluv (EA, MCA); u jiných předplatných
  použijte export typu Cost and usage details (actual).
- Ve sdíleném předplatném vše přiřazujte jen na svou resource group.

## Úklid

```bash
bash ~/azure2-kurz/labs/08-finops/uklid.sh s01              # vypíše, co by smazal
bash ~/azure2-kurz/labs/08-finops/uklid.sh s01 --provest    # opravdu smaže
```

Skript maže jen `rg-finops-s01` a budget a export na ní. Budgetu lektora na předplatném se nedotkne.
