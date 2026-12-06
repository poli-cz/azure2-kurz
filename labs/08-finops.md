# Mini-lab 8 – Náklady pod kontrolou

**Čas:** 20 minut (Den 2, kapitola FinOps). **Cena:** do 1 Kč. Budget, export i Azure Policy jsou zdarma, prvních 1 000 e-mailů
měsíčně z action group také. Uložený gigabajt v blobu stojí 0,0196 USD za měsíc, tedy necelou korunu (Azure Retail
Prices API, West Europe, 11/2026), a účet z tohoto cvičení je prázdný.

Kód k cvičení je ve složce [`finops/`](../finops/README.md). Ve všech názvech nahraďte `s01` svou příponou.

## Předpoklady

| Co | Požadavek |
|---|---|
| Role | Owner na předplatném nebo na své resource group (kvůli přiřazení politiky s managed identity). Contributor sám nestačí. |
| Resource providery | `Microsoft.Insights`, `Microsoft.Storage`, `Microsoft.Consumption`, `Microsoft.PolicyInsights`; jen pro export navíc `Microsoft.CostManagementExports` (registruje je lektor předem) |
| Region a kvóty | West Europe, žádná VM, žádná kvóta vCPU |
| Stáří předplatného | Budget a export nemusí jít u nového předplatného založit až 48 hodin. Do té doby použijte [náhradní postup](#náhradní-postup-bez-budgetu-a-bez-dat). |
| E-mail | adresa, kterou během kurzu čtete; účet `studentXX` nemusí mít poštovní schránku |
| Terminál | Cloud Shell (Bash), repo kurzu v `~/azure2-kurz` ([příprava](00-priprava.md)) |

Kontrola providerů, každý řádek má skončit `Registered`:

```bash
for p in Microsoft.Insights Microsoft.Storage Microsoft.Consumption Microsoft.PolicyInsights Microsoft.CostManagementExports; do
  echo "$p $(az provider show -n $p --query registrationState -o tsv)"
done
```

## Výchozí stav

- Máte své předplatné `AZURE-TRAIN-XX` (nebo sdílené `AZURE-TRAIN-01`), region West Europe.
- Na předplatném může být budget lektora. **Neměňte ho a nemažte.** Vytvoříte si vlastní na své resource group.
- V Cloud Shellu máte naklonované repo kurzu (`labs/00-priprava.md`), tedy `~/azure2-kurz`.
- Iniciativa AcmeSoft baseline z Workshopu 1 dědí tag `CostCenter`. Cvičení proto dědí jiný tag, `Application`, aby bylo
  vidět, že funguje vaše nové přiřazení.

## Cíl

AcmeSoft chce vidět náklady po týmech a dozvědět se o překročení rozpočtu dřív, než přijde faktura. Na konci:

1. resource group `rg-finops-s01` nese povinné tagy AcmeSoft (`CostCenter`, `Owner`, `Environment`, `Application`, `DataClass`);
2. zdroj založený bez tagů dostane `Application` automaticky z resource group;
3. skupinu hlídá budget `budget-finops-s01` se třemi prahy a action group `ag-finops-s01`;
4. víte, kde v portálu najít náklady podle tagu a doporučení Advisor Cost;
5. spočítáte z aktuálního ceníku, kdy se vyplatí rezervace a kdy Savings Plan.

## Časový plán

| Minuty | Co děláte |
|---|---|
| 0–3 | proměnné, resource group s tagy a přiřazení politiky dědění tagu |
| 3–8 | action group a budget se třemi prahy |
| 8–12 | storage account bez tagu a kontrola dědění |
| 12–16 | náklady podle tagu a doporučení Advisor Cost |
| 16–20 | kalkulačka rezervace a Savings Plan |

## Kroky

Vše se zadává v Cloud Shellu (Bash). Portál slouží jen ke kontrole výsledku, řádky „V portálu uvidíte“.

### 0. Proměnné

```bash
source ~/azure2-kurz/labs/promenne.sh s01   # SUF, LOC a přepnutí na vaše předplatné
RG=rg-finops-$SUF
MAIL=vas.email@example.com       # adresa, kterou během kurzu čtete
```

Když Cloud Shell mezitím vyprší, zadejte tyto tři řádky znovu.

### 1. Resource group s tagy

```bash
az group create -n $RG -l $LOC --tags CostCenter=CC-ESHOP \
  Owner=eshop@acmesoft.example Environment=dev Application=eshop DataClass=internal
RGID=$(az group show -n $RG --query id -o tsv)
```

Výstup končí `"provisioningState": "Succeeded"`.

### 2. Dědění tagu z resource group

```bash
az policy assignment create --name inherit-app-$SUF --scope $RGID \
  --policy ea3f2387-9b95-492a-a190-fcdc54f7b070 \
  --params '{"tagName":{"value":"Application"}}' \
  --mi-system-assigned --location $LOC --role Contributor --identity-scope $RGID
```

1. `ea3f2387-…` je vestavěná politika **Inherit a tag from the resource group if missing** (efekt Modify).
2. `--params` určuje, který tag se dědí, tady `Application`.
3. `--mi-system-assigned` založí přiřazení vlastní identitu. Tag na zdroj zapisuje ona, vaše oprávnění politika nepoužije.
4. `--role Contributor --identity-scope` dá identitě roli na vaši resource group, jinak by tag zapsat nesměla.

V portálu uvidíte **Policy › Assignments** přiřazení `inherit-app-s01` a v **rg-finops-s01 › Access control (IAM) ›
Role assignments** roli Contributor pro jeho identitu.

### 3. Action group a budget

```bash
AG=$(az monitor action-group create -g $RG -n ag-finops-$SUF --short-name finops$SUF \
  --action email vlastnik $MAIL --query id -o tsv)
cat > budget.json <<EOF
{"properties":{"category":"Cost","amount":10,"timeGrain":"Monthly",
 "timePeriod":{"startDate":"$(date +%Y-%m-01)T00:00:00Z"},
 "notifications":{
  "actual50":{"enabled":true,"operator":"GreaterThanOrEqualTo","threshold":50,"thresholdType":"Actual","contactEmails":["$MAIL"]},
  "actual100":{"enabled":true,"operator":"GreaterThanOrEqualTo","threshold":100,"thresholdType":"Actual","contactEmails":["$MAIL"],"contactGroups":["$AG"]},
  "forecast100":{"enabled":true,"operator":"GreaterThanOrEqualTo","threshold":100,"thresholdType":"Forecasted","contactEmails":["$MAIL"]}}}}
EOF
az rest --method put --body @budget.json \
  --url "https://management.azure.com$RGID/providers/Microsoft.Consumption/budgets/budget-finops-$SUF?api-version=2024-08-01"
```

1. Action group `ag-finops-s01` posílá e-mail na vaši adresu, `--query id` uloží její ID do `AG`.
2. Budget 10 v měně, ve které je předplatné účtované, měsíční, začíná 1. dnem tohoto měsíce.
3. Tři prahy: Actual 50 %, Actual 100 % s action group a **Forecasted** 100 % podle prognózy.
4. Příkaz `az consumption budget create-with-rg` práh Forecasted neumí, proto budget zakládá `az rest` přímo přes
   API `Microsoft.Consumption/budgets` (verze 2024-08-01, popsaná na Microsoft Learn v Budgets – Create Or Update).

V portálu uvidíte **rg-finops-s01 › Cost Management › Budgets** budget `budget-finops-s01` se třemi podmínkami a
v **Monitor › Alerts › Action groups** skupinu `ag-finops-s01`.

Když `az rest` vrátí chybu, že Cost Management ještě není dostupný, je předplatné příliš nové. Action group nechte a
místo budgetu udělejte [náhradní postup](#náhradní-postup-bez-budgetu-a-bez-dat).

### 4. Zdroj bez tagu

Počkejte asi pět minut od přiřazení politiky (nové přiřazení nezačne platit hned), pak:

```bash
az storage account create -n stfinops$SUF -g $RG -l $LOC --sku Standard_LRS
az storage account show -n stfinops$SUF -g $RG --query tags
```

Očekávaný výstup obsahuje `"Application": "eshop"`, ačkoli jste žádný tag nezadali. Když platí iniciativa z Workshopu 1,
uvidíte navíc `"CostCenter": "CC-ESHOP"`. Název storage accountu musí být jedinečný v celém Azure; při chybě
`StorageAccountAlreadyTaken` přidejte na konec pár písmen.

V portálu uvidíte **stfinopss01 › Tags** s tagem `Application`, který jste nezadali.

### 5. Náklady podle tagu a Advisor

```bash
az advisor recommendation list --category Cost -o table
az consumption usage list --start-date $(date +%Y-%m-01) --end-date $(date +%F) \
  --query "[?tags.Application=='eshop'].{zdroj:instanceName, cena:pretaxCost}" -o table
```

1. Doporučení Advisor v kategorii Cost. U nového předplatného bývá seznam prázdný.
2. Spotřeba od začátku měsíce, jen zdroje s tagem `Application=eshop`. Data přicházejí se zpožděním 8–24 hodin,
   prázdný výstup je u nového předplatného v pořádku. Na týmy se pak podívejte v ukázkových datech v náhradním postupu.

V portálu uvidíte **Cost Management › Cost analysis**, pohled **Accumulated costs**, **Group by** Tag `Application`,
a **Advisor › Recommendations › Cost**.

### 6. Kalkulačka

```bash
cd ~/azure2-kurz/finops/kalkulacka
python3 ri-vs-sp.py Standard_D4s_v5
python3 ri-vs-sp.py Standard_D2s_v5 --hours 264 --count 6
```

První příkaz vypíše tabulku šesti cen a dva řádky „Bod zvratu rezervace“. Druhý počítá šest vývojových VM, které běží
264 hodin měsíčně.

Zapište si, od kolika procent hodin běhu se vyplatí rezervace na 1 rok a proč se vývojovým VM nevyplatí.

## Náhradní postup bez budgetu a bez dat

Použijte ho, když předplatné vzniklo před méně než 48 hodinami nebo je Cost analysis prázdná. Obojí běží jen v Cloud
Shellu nad smyšlenými daty z repa a do Azure nic neposílá.

**Budget.** Action group založte prvním příkazem z kroku 3, budget vynechte:

```bash
cd ~/azure2-kurz/finops
python3 budget/simulace.py
```

Simulace projde 30 dní nákladů vývoje e-shopu s budgetem 450 USD. Od 12. dne běží navíc zapomenutá VM:

```
Den  utraceno  prognóza  upozornění
 13       183       467  Forecasted 100 %
 15       245       581  Actual 50 %
 22       462       710  Actual 100 %
Konec měsíce: utraceno 710, tedy 158 % budgetu. Budget nic nezastavil.
```

Odpovězte si, kolik dní získáte prognózním prahem (`Forecasted`) a kdo by za tu dobu měl VM vypnout.

**Náklady po týmech.** Místo Cost analysis sečtěte ukázkový export za jeden den:

```bash
python3 export/showback.py export/sample-focus.csv
```

```
Středisko            přímé   podíl platformy      celkem
CC-ESHOP             55.65             70.39      126.04
CC-ERP               38.01             48.08       86.09
CC-DATA              26.74             33.82       60.56
CC-MOBILE             1.20              1.52        2.72
(bez tagu)            2.76                          2.76
```

Najděte v `export/sample-focus.csv`, který zdroj je „bez tagu“ a komu podle resource group patří.

**Budget doplňte později.** Až předplatné dosáhne 48 hodin, založte budget podle kroku 3.

## Export nákladů (Pro zájemce)

Příkaz `az costmanagement export create` formát FOCUS neumí, denní export ve formátu FOCUS (Parquet) proto zakládá
Terraform ze souboru `finops/terraform/export.tf`. Potřebuje provider `Microsoft.CostManagementExports`, předplatné
starší 48 hodin a smlouvu EA nebo MCA. První soubor se objeví až druhý den, na kurzu se proto pracuje s ukázkovým souborem.

```bash
cd ~/azure2-kurz/finops/terraform
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
terraform init
terraform apply -var suffix=$SUF -var email=$MAIL -var create_budget=false -var create_export=true
```

Plan přidá tři zdroje: storage account `stfinopsexps01`, kontejner `cost-exports` a export `focus-daily-s01`. Celý
`finops/terraform` popisuje i kroky 2 a 3 jako kód. Použijte ho na čistou skupinu, ne vedle příkazů az, jinak narazí
na zdroje se stejným názvem.

## Hotovo, když

- `az storage account show -n stfinopss01 --query tags` vrátí `"Application": "eshop"`, ačkoli jste tag nezadali;
- v **Budgets** vidíte `budget-finops-s01` se třemi podmínkami a action group `ag-finops-s01`, nebo u nového předplatného
  vypsala simulace tři upozornění;
- kalkulačka vypíše bod zvratu rezervace (pro D4s v5 v listopadu 2026 to bylo 61,7 % u 1 roku).

Kontrola v Cloud Shellu (jen čte, u každého bodu vypíše OK nebo CHYBA s radou):

```bash
bash ~/azure2-kurz/labs/08-finops/overeni.sh s01
LAB_BEZ_BUDGETU=1 bash ~/azure2-kurz/labs/08-finops/overeni.sh s01     # když jste šli náhradním postupem
```

## Pasti

- **Prázdná Cost analysis.** U nového předplatného mohou data chybět až 48 hodin a obecně přicházejí se zpožděním
  8–24 hodin (u pay-as-you-go až 72 h). Pokračujte ukázkovými daty.
- **Budget nejde založit.** Předplatné je mladší 48 hodin. Dokumentace Microsoftu si v tom odporuje: stránka o budgetech
  uvádí čekání až 48 hodin, stránka o datech nákladů tvrdí, že budget lze založit hned. Zkuste to, při chybě použijte
  náhradní postup.
- **Cost analysis hlásí chybějící oprávnění.** U smlouvy MCA musí správce fakturace povolit zobrazení nákladů uživatelům
  s rolí v předplatném. Nastavení patří lektorovi, vy pokračujte ukázkovými daty.
- **Tag se nedoplnil.** Storage account vznikl dřív, než přiřazení začalo platit. Spusťte nápravu
  `az policy remediation create -n napr-$SUF -g $RG --policy-assignment inherit-app-$SUF`, nebo účet smažte a vytvořte znovu.
- **Budget selže na datu.** Začátek budgetu musí být 1. den měsíce, proto `$(date +%Y-%m-01)`.
- **`az rest` hlásí chybu v JSON.** Soubor `budget.json` vznikl v jiném okně, kde proměnné `MAIL` a `AG` byly prázdné.
  Zadejte proměnné z kroku 0 a první příkaz kroku 3 znovu a soubor vytvořte znovu.
- **Terraform u exportu: `already exists`.** Kroky 2 a 3 jste udělali příkazy az a Terraform je nezná. Pro export
  nechte `-var create_budget=false`, politiku a action group pak Terraform hlásí jako nové: použijte čistou skupinu.
- **E-mail nepřišel.** Upozornění odesílá `azure-noreply@microsoft.com`, podívejte se do spamu. Budget se vyhodnocuje
  jednou za 24 hodin, během cvičení žádný e-mail nečekejte.
- **Kalkulačka hlásí 429.** Retail Prices API omezuje počet dotazů, když ho volá celá třída. Skript to zkusí znovu sám.
- **Sdílené předplatné.** Ve sdíleném předplatném přiřaďte politiku i budget na svou resource group, tak jak je popsáno výše.

## Úklid

```bash
bash ~/azure2-kurz/labs/08-finops/uklid.sh s01              # vypíše, co by smazal
bash ~/azure2-kurz/labs/08-finops/uklid.sh s01 --provest    # opravdu smaže
```

Skript smaže budget a export na `rg-finops-s01`, potom celou skupinu i s přiřazením politiky a action group a nakonec
místní stav Terraformu ve `finops/terraform`. Budgetu lektora na předplatném se nedotkne.

## Řešení

Celé řešení postaví jeden příkaz (asi 7 minut, lze ho pustit opakovaně). Používá stejné příkazy az jako kroky 1–4 a
co na novém předplatném nejde, vypíše a vynechá:

```bash
LAB_EMAIL=vas.email@example.com bash ~/azure2-kurz/labs/08-finops/nasad.sh s01
```

Po krocích jsou to přesně bloky z kroků 0–6. Kontrola budgetu po jeho založení:

```bash
az rest --method get \
  --url "https://management.azure.com$RGID/providers/Microsoft.Consumption/budgets/budget-finops-$SUF?api-version=2024-08-01" \
  --query "properties.notifications.*.[thresholdType, threshold]" -o tsv
# Actual 50, Actual 100, Forecasted 100
```

Očekávaný výstup kalkulačky (ceny 27. 11. 2026, mohou se změnit): pay-as-you-go 167,90 USD, Savings Plan 1 rok
127,60 USD, rezervace 1 rok 103,58 USD, rezervace 3 roky 66,33 USD, Spot 31,03 USD; bod zvratu rezervace 1 rok
61,7 % a 3 roky 39,5 % hodin.

Odpověď na otázku z kroku 6: vývojová VM vypínaná na noc a víkend běží 264 z 730 hodin, tedy 36 %. To je pod bodem
zvratu obou rezervací, takže se jí vyplatí plán vypínání, kdežto rezervace by ji prodražila.
