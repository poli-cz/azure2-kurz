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
| 0–3 | resource group s tagy a přiřazení politiky dědění tagu |
| 3–8 | action group a budget (portál nebo Bicep) |
| 8–12 | storage account bez tagu a kontrola dědění |
| 12–16 | Cost analysis podle tagu a Advisor Cost |
| 16–20 | kalkulačka rezervace a Savings Plan v Cloud Shellu |

## Kroky

### 1. Resource group s tagy (Cloud Shell)

```bash
S=s01                    # vaše přípona
RG=rg-finops-$S
az group create -n $RG -l westeurope --tags CostCenter=CC-ESHOP \
  Owner=eshop@acmesoft.example Environment=dev Application=eshop DataClass=internal
```

Výstup končí `"provisioningState": "Succeeded"`. Když Cloud Shell mezitím vyprší, první dva řádky zadejte znovu.

### 2. Dědění tagu z resource group (portál)

1. Otevřete **Policy**, v menu **Authoring, Assignments**, nahoře **Assign policy**.
2. **Scope**: vaše předplatné a resource group `rg-finops-s01`.
3. **Policy definition**: vyhledejte **Inherit a tag from the resource group if missing**.
4. **Assignment name**: `inherit-app-s01`.
5. Záložka **Parameters**: zrušte zaškrtnutí *Only show parameters that need input or review*, **Tag Name** = `Application`.
6. Záložka **Remediation**: zaškrtněte **Create a Managed Identity**, typ **System assigned managed identity**,
   region **West Europe**. Portál identitě přidělí potřebnou roli.
7. **Review + create**, **Create**.

Alternativa v Cloud Shellu:

```bash
az deployment group create -g $RG -f ~/azure2-kurz/finops/policy/assign-inherit-tag.bicep -p suffix=$S
```

Politika s efektem Modify potřebuje vlastní identitu, protože tag na zdroj zapisuje ona a vaše oprávnění k tomu nepoužije.

### 3. Action group a budget

V portálu:

1. **Monitor**, **Alerts**, nahoře **Action groups**, **Create**. Resource group `rg-finops-s01`, Region **Global**,
   Action group name `ag-finops-s01`, Display name `finops-s01`. Záložka **Notifications**: typ
   **Email/SMS message/Push/Voice**, název `vlastnik`, zaškrtněte **Email** a zadejte svou adresu. **Review + create**.
2. Otevřete resource group `rg-finops-s01`, v menu **Cost Management, Budgets**, **Add**.
3. **Name** `budget-finops-s01`, **Reset period** Monthly, **Amount** `10` (v měně, ve které je předplatné účtované).
   **Next**.
4. **Alert conditions**: Actual 50 %, Actual 100 % s action group `ag-finops-s01`, Forecasted 100 %.
   **Alert recipients (email)**: vaše adresa. **Create**.

Když portál místo formuláře ohlásí, že Cost Management ještě není dostupný, je předplatné příliš nové. Action group
nechte a místo budgetu udělejte [náhradní postup](#náhradní-postup-bez-budgetu-a-bez-dat).

Alternativa v Cloud Shellu:

```bash
cd ~/azure2-kurz/finops
az deployment group create -g $RG -f budget/main.bicep -p suffix=$S email=vas.email@example.com amount=10
```

### 4. Zdroj bez tagu

Počkejte asi pět minut od přiřazení politiky (nové přiřazení nezačne platit hned), pak:

```bash
az storage account create -n stfinops$S -g $RG -l westeurope --sku Standard_LRS
az storage account show -n stfinops$S -g $RG --query tags
```

Očekávaný výstup obsahuje `"Application": "eshop"`, ačkoli jste žádný tag nezadali. Když platí iniciativa z Workshopu 1,
uvidíte navíc `"CostCenter": "CC-ESHOP"`. Název storage accountu musí být
jedinečný v celém Azure; při chybě `StorageAccountAlreadyTaken` přidejte na konec pár písmen.

### 5. Cost analysis a Advisor

1. **Cost Management**, **Cost analysis**, scope vaše předplatné. Otevřete upravitelný pohled **Accumulated costs**
   a v **Group by** zvolte **Tag**, `Application`. Náklady z dneška tu ještě nebudou a prázdný graf je u nového
   předplatného v pořádku. Dotaz na týmy si pak odpovězte z ukázkových dat v náhradním postupu.
2. **Advisor**, v menu **Recommendations, Cost**. Projděte, jaká doporučení Advisor dává (u nového předplatného
   může být seznam prázdný).
3. Volitelně: **Cost Management**, **Cost alerts**, **Add**, Alert type **Anomaly** pro své předplatné.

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

**Budget.** Action group založte jako v kroku 3, nebo šablonou bez budgetu:

```bash
cd ~/azure2-kurz/finops
az deployment group create -g $RG -f budget/main.bicep -p suffix=$S email=vas.email@example.com createBudget=false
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

**Budget doplňte později.** Až předplatné dosáhne 48 hodin, pusťte stejnou šablonu bez `createBudget=false`.

## Export nákladů (Pro zájemce)

Denní export ve formátu FOCUS založí šablona. Potřebuje provider `Microsoft.CostManagementExports`, předplatné starší
48 hodin a smlouvu EA nebo MCA. První soubor se objeví až druhý den, na kurzu se proto pracuje s ukázkovým souborem.

```bash
az deployment group create -g $RG -f ~/azure2-kurz/finops/export/export.bicep -p suffix=$S
```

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
- **Tag se nedoplnil.** Storage account vznikl dřív, než přiřazení začalo platit. Spusťte v **Policy, Remediation**
  úlohu nápravy pro `inherit-app-s01`, nebo účet smažte a vytvořte znovu.
- **Budget v Bicep selže na datu.** Začátek budgetu musí být 1. den měsíce; šablona ho počítá sama.
- **E-mail nepřišel.** Upozornění odesílá `azure-noreply@microsoft.com`, podívejte se do spamu. Budget se vyhodnocuje
  jednou za 24 hodin, během cvičení žádný e-mail nečekejte.
- **Kalkulačka hlásí 429.** Retail Prices API omezuje počet dotazů, když ho volá celá třída. Skript to zkusí znovu sám.
- **Sdílené předplatné.** Ve sdíleném předplatném přiřaďte politiku i budget na svou resource group, tak jak je popsáno výše.

## Úklid

```bash
bash ~/azure2-kurz/labs/08-finops/uklid.sh s01              # vypíše, co by smazal
bash ~/azure2-kurz/labs/08-finops/uklid.sh s01 --provest    # opravdu smaže
```

Skript smaže budget a export na `rg-finops-s01` a potom celou skupinu i s přiřazením politiky a action group. Budgetu
lektora na předplatném se nedotkne.

## Řešení

Celé řešení postaví jeden příkaz (asi 8 minut, lze ho pustit opakovaně). Co na novém předplatném nejde, vypíše a vynechá:

```bash
LAB_EMAIL=vas.email@example.com bash ~/azure2-kurz/labs/08-finops/nasad.sh s01
```

Totéž po krocích:

```bash
RG=rg-finops-s01; S=s01
az group create -n $RG -l westeurope --tags CostCenter=CC-ESHOP \
  Owner=eshop@acmesoft.example Environment=dev Application=eshop DataClass=internal
RGID=$(az group show -n $RG --query id -o tsv)

# dědění tagu: vestavěná politika Inherit a tag from the resource group if missing
az policy assignment create --name inherit-app-$S --scope $RGID \
  --policy ea3f2387-9b95-492a-a190-fcdc54f7b070 \
  --params '{"tagName":{"value":"Application"}}' \
  --mi-system-assigned --location westeurope --role Contributor --identity-scope $RGID

# action group a budget
az deployment group create -g $RG -f ~/azure2-kurz/finops/budget/main.bicep \
  -p suffix=$S email=vas.email@example.com amount=10

# po pěti minutách zdroj bez tagu
az storage account create -n stfinops$S -g $RG -l westeurope --sku Standard_LRS
az storage account show -n stfinops$S -g $RG --query tags
# {"Application": "eshop"}

# kontrola budgetu
az consumption budget list --resource-group $RG -o table

# kalkulačka
python3 ~/azure2-kurz/finops/kalkulacka/ri-vs-sp.py Standard_D4s_v5
```

Očekávaný výstup kalkulačky (ceny 27. 11. 2026, mohou se změnit): pay-as-you-go 167,90 USD, Savings Plan 1 rok
127,60 USD, rezervace 1 rok 103,58 USD, rezervace 3 roky 66,33 USD, Spot 31,03 USD; bod zvratu rezervace 1 rok
61,7 % a 3 roky 39,5 % hodin.

Odpověď na otázku z kroku 6: vývojová VM vypínaná na noc a víkend běží 264 z 730 hodin, tedy 36 %. To je pod bodem
zvratu obou rezervací, takže se jí vyplatí plán vypínání, kdežto rezervace by ji prodražila.
