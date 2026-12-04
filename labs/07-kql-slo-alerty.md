# Mini-lab 7 – KQL, SLO a alerty

**Čas:** 30 minut (Den 2, kapitola Provoz, observabilita a SLO) a 5 minut na druhý test o půl hodiny později.
**Cena:** do 1 Kč. Log search alert s frekvencí 5 minut stojí 1,50 USD měsíčně a účtuje se poměrně, čtyři hodiny
existence jsou tedy necelý cent (asi 20 haléřů). Dotazy nad tabulkami s plánem Analytics jsou v ceně příjmu dat, tabulka
`AzureActivity` se neplatí a prvních 1 000 e-mailů měsíčně je za 0 USD (Azure Retail Prices API, West Europe, 11/2026).

Kód k cvičení: dotazy ve složce [`kql/`](../kql/README.md), SLO dotazy a Bicep ve složce
[`observability/`](../observability/README.md). Ve všech názvech nahraďte `s01` svou příponou.

## Cíl

1. Postavíte action group a log search alert, který při smazání prostředku pošle e-mail.
2. Umíte přečíst a spustit dotaz KQL s `let`, `datatable`, `make-series` a `series_decompose_anomalies`.
3. Spočítáte SLI, spotřebu error budgetu a burn rate pro SLO e-shopu 99,95 %.
4. Ověříte, že alert processing rule v okně údržby ztlumí oznámení, alert se ale v portálu objeví.

## Předpoklady

| Co | Požadavek |
|---|---|
| Workspace | `law-sentinel-s01` v `rg-sentinel-s01` z [Workshopu 2](05-workshop2-sentinel.md), do kterého teče Activity log. Když chybí, založí ho `bash labs/05-workshop2-sentinel/nasad.sh s01`. Úklid Workshopu 2 spusťte až po tomto labu. |
| Role | Owner nebo Contributor na resource group `rg-sentinel-s01` a právo založit resource group v předplatném |
| Resource providery | `Microsoft.Insights`, `Microsoft.AlertsManagement`, `Microsoft.OperationalInsights` (registruje je lektor předem) |
| Region a kvóty | West Europe, žádná VM, žádná kvóta vCPU |
| E-mail | adresa, kterou během kurzu čtete; účet `studentXX` nemusí mít poštovní schránku |
| Terminál | Cloud Shell (Bash), repo kurzu v `~/azure2-kurz` ([příprava](00-priprava.md)) |

Kontrola providerů v Cloud Shellu, výstup má být třikrát `Registered`:

```bash
for p in Microsoft.Insights Microsoft.AlertsManagement Microsoft.OperationalInsights; do
  az provider show -n $p --query registrationState -o tsv
done
```

Když provider chybí, zaregistruje ho `az provider register -n Microsoft.AlertsManagement` (trvá několik minut).

**Sdílené předplatné:** Activity log teče jen do workspace jednoho z vás. Alert mu dejte jako Scope, všechny zdroje
zakládejte se svou příponou a v dotazu alertu filtrujte svůj účet. Skripty pak pouštějte s `LAB_RG` a `LAB_WS`
podle vlastníka, například `LAB_RG=rg-sentinel-s02 LAB_WS=law-sentinel-s02 bash labs/07-kql-slo-alerty/overeni.sh s01`.

## Časový plán

Alert stavíte jako první, protože dvě věci běží na pozadí: Activity log dorazí do workspace za 3 až 20 minut a nová
alert processing rule začne platit až do 30 minut. Mezitím pracujete s KQL.

| Minuty | Co děláte |
|---|---|
| 0–12 | Část A: action group, log search alert, processing rule a první test |
| 12–20 | Část B: KQL v Logs (funkce na `datatable`, anomálie) |
| 20–27 | Část C: SLI, error budget a burn rate na syntetických datech |
| 27–30 | Kontrola prvního testu |
| později | Část D: druhý test v okně údržby (nejdřív 35 minut po kroku 3) |

## Kroky

### Část A – alert a první test

1. Portál > **Monitor > Alerts > Action groups > Create**.
   - **Basics:** předplatné vaše, Resource group `rg-sentinel-s01`, Region **Global**,
     Action group name `ag-ops-s01`, Display name `ops-s01`.
   - **Notifications:** Notification type **Email/SMS message/Push/Voice**, Name `oncall`, zaškrtněte **Email**
     a zadejte svou adresu. **Enable the common alert schema** nastavte na **Yes**.
   - **Review + create > Create**. Na adresu přijde e-mail o přidání do action group.
2. **Monitor > Alerts > Create > Alert rule**.
   - **Scope:** vyberte workspace `law-sentinel-s01`.
   - **Condition:** Signal name **Custom log search**. Do pole dotazu vložte
     [`kql/07-alert-delete.kql`](../kql/07-alert-delete.kql), opravte `student01@` na svůj účet a zvolte
     **Continue Editing Alert**. Measure **Table rows**, Aggregation granularity **30 minutes**. Alert logic: Operator
     **Greater than**, Threshold value **0**, Frequency of evaluation **5 minutes**.
   - **Actions:** Select action groups > `ag-ops-s01`.
   - **Details:** Resource group `rg-sentinel-s01`, Severity **3 – Informational**, Alert rule name `alr-delete-s01`,
     Region West Europe, Identity **None** (ponechte výchozí). V **Advanced options** zrušte zaškrtnutí
     **Automatically resolve alerts**, aby alert vystřelil i při druhém testu.
   - **Review + create > Create**.

   Proč 30 minut, když pravidlo běží každých 5? Activity log se zpožďuje až o 20 minut a užší okno by událost minulo.
   Řádek `ingestion_time() > ago(6m)` v dotazu zařídí, že stejnou událost pravidlo neohlásí při každém běhu znovu.
3. **Monitor > Alerts > Alert processing rules > Create**.
   - **Scope:** Select scope > resource group `rg-sentinel-s01`. V **Filters** přidejte **Alert rule name** **Equals**
     `alr-delete-s01`, jinak ztlumíte i ostatní alerty v resource group.
   - **Rule settings:** **Suppress notifications**.
   - **Scheduling:** **At a specific time**, začátek za 35 minut od teď, konec za tři hodiny, časové pásmo
     (UTC+01:00) Prague.
   - **Details:** Resource group `rg-sentinel-s01`, Rule name `apr-udrzba-s01`, **Enable rule upon creation** zaškrtnuté.
   - **Review + create > Create**. Pravidlo už neupravujte, každá změna znovu spustí až 30 minut čekání.
4. První test v Cloud Shellu, založíte a smažete prázdnou resource group:

   ```bash
   az group create -n rg-test-s01 -l westeurope -o table \
     --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal
   az group delete -n rg-test-s01 --yes
   ```

   Druhý příkaz skončí bez výstupu. Alert a e-mail čekejte za 5 až 25 minut, zatím pokračujte částí B.

### Část B – KQL

5. Portál > **Log Analytics workspaces** > `law-sentinel-s01` > **Logs**. Zavřete okno s ukázkovými dotazy a vpravo
   nahoře přepněte **Simple mode** na **KQL mode**. Vložte
   [`kql/02-let-datatable-funkce.kql`](../kql/02-let-datatable-funkce.kql) a zvolte **Run**. Očekávaný výstup:

   | AppRoleName | Celkem | Spatne | SLI |
   |---|---|---|---|
   | eshop-api | 5 | 2 | 60 |
   | erp-api | 2 | 1 | 50 |

   Změňte `prahMs` na `2000` a spusťte znovu. Co se stalo se SLI `eshop-api` a proč?
6. Vložte [`kql/10-anomalie-syntetika.kql`](../kql/10-anomalie-syntetika.kql). Očekávaný výstup jsou dva řádky:
   18. 11. s 20 GB (`Anomalie` 1) a 26. 11. se 4 GB (`Anomalie` -1). Proč je 4 GB ve čtvrtek anomálie a v sobotu ne?
7. Na skutečných datech zkuste [`kql/08-ingest-podle-tabulek.kql`](../kql/08-ingest-podle-tabulek.kql). Uvidíte, které
   tabulky do vašeho workspace tečou a za které se platí. Dotaz
   [`kql/06-usage-anomalie.kql`](../kql/06-usage-anomalie.kql) bude v novém workspace prázdný, použijte ho ve firmě.

### Část C – SLI, error budget a burn rate

8. Otevřete **Monitor > Alerts** a zkontrolujte, jestli už první test z kroku 4 dorazil. Pokud ne, pokračujte.
9. V **Logs** spusťte [`observability/slo-sli-errorbudget.kql`](../observability/slo-sli-errorbudget.kql). Data
   generuje operátor `range`, 40 000 požadavků po minutě, 12 z nich neúspěšných. Očekávaný výstup:

   | Celkem | Spatne | SLI | Povoleno | SpotrebaPct |
   |---|---|---|---|---|
   | 40000 | 12 | 99.97 | 20 | 60 |

10. Spusťte [`observability/slo-burnrate-syntetika.kql`](../observability/slo-burnrate-syntetika.kql). Nejhorší hodina
    má burn rate 133.3, další dvě 33.3. Spočítejte, za kolik hodin by nejhorší tempo spotřebovalo celý měsíční
    rozpočet (720 / 133,3).

### Část D – druhý test v okně údržby

11. Až začne okno údržby (35 minut po kroku 3, například na konci kapitoly FinOps), zopakujte příkazy z kroku 4.
    Alert se za 5 až 25 minut v **Monitor > Alerts** objeví, e-mail nepřijde.
12. Celý lab ověříte skriptem, který jen čte:

    ```bash
    cd ~/azure2-kurz
    bash labs/07-kql-slo-alerty/overeni.sh s01
    ```

    U každého bodu vypíše `OK`, nebo `CHYBA` s radou. Před druhým testem hlásí poslední bod `CHYBA`, to je v pořádku.

### Alternativa v Cloud Shellu

Kroky 1 až 3 nasadí jeden příkaz (asi minuta). Okno údržby se nastaví samo na 35 minut po nasazení:

```bash
cd ~/azure2-kurz
az deployment group create -g rg-sentinel-s01 -f observability/bicep/main.bicep \
  -p suffix=s01 emailAddress=vas.email@example.com --query properties.provisioningState -o tsv
```

Výstup je `Succeeded`. Alert hlídá účet odvozený z přípony (`s01` → `student01@`). Pod jiným účtem přidejte
`callerPrefix=<začátek vašeho přihlašovacího jména>`, zjistíte ho příkazem `az account show --query user.name -o tsv`.

Celé cvičení včetně prvního testu pustí jedním během skript (účet si zjistí sám):

```bash
LAB_EMAIL=vas.email@example.com bash labs/07-kql-slo-alerty/nasad.sh s01
```

## Hotovo, když

- dotaz `slo-sli-errorbudget.kql` vrátí `SLI` 99.97 a `SpotrebaPct` 60;
- po smazání `rg-test-s01` je v **Monitor > Alerts** alert `alr-delete-s01` a přišel e-mail z `ag-ops-s01`;
- v okně údržby `apr-udrzba-s01` se alert po druhém testu v **Alerts** objeví, ale e-mail nepřijde;
- `overeni.sh` končí řádkem `0 k opravě`.

## Pasti

- **Alert nepřišel ani po 25 minutách:** v Logs spusťte `AzureActivity | where TimeGenerated > ago(1h) | take 10`.
  Prázdný výsledek znamená, že Activity log do workspace neteče (chybí diagnostic setting předplatného z Workshopu 2).
- **Dotaz v alertu nic nenajde:** `Caller` u účtu je celé přihlašovací jméno (`student01@<váš tenant>.onmicrosoft.com`).
  Zkontrolujte prefix v dotazu. Při ručním zkoušení smažte řádek s `ingestion_time()`.
- **Přišly dva e-maily ke stejnému smazání:** dva běhy pravidla zachytily stejný záznam (minuta rezervy v dotazu). Je to v pořádku.
- **E-mail přišel i v okně údržby:** processing rule ještě nezačala platit (až 30 minut po vytvoření nebo poslední
  změně), okno ještě nezačalo, nebo filtr na název pravidla neodpovídá. Alert patří workspace, rozsah pravidla proto
  musí obsahovat resource group workspace. Smazaná resource group na rozsah vliv nemá.
- **Druhý test nevytvořil alert:** pravidlo má zapnuté **Automatically resolve alerts** a první alert ještě není vyřešený.
- **SLI vyšlo jinak:** v kopírovaném dotazu chybí závorky u `between (30000 .. 30003)` nebo se změnil počet řádků v `range`.
- **Nejde vytvořit processing rule:** není registrovaný provider `Microsoft.AlertsManagement` (viz Předpoklady).

## Úklid

```bash
cd ~/azure2-kurz
bash labs/07-kql-slo-alerty/uklid.sh s01             # vypíše, co by smazal
bash labs/07-kql-slo-alerty/uklid.sh s01 --provest   # smaže alert, processing rules, action group a rg-test-s01
```

Workspace a Sentinel skript nechá na místě. Na konci kurzu je smaže úklid Workshopu 2.

## Řešení

**Část B.** Výsledek `02-let-datatable-funkce.kql`: `eshop-api` Celkem 5, Spatne 2 (kód 500 a pomalý požadavek
1450 ms), SLI 60; `erp-api` Celkem 2, Spatne 1 (kód 504), SLI 50. Kód 404 je chyba klienta a do SLI se nepočítá.
Po změně `prahMs` na 2000 přestane být požadavek s 1450 ms špatný a SLI `eshop-api` vzroste na 80.

Anomálie porovnává den s očekávanou hodnotou pro stejný den v týdnu (sloupec `Ocekavano`, ve čtvrtek asi 10 GB).
V sobotu se 4 GB čekají, ve čtvrtek znamenají, že část služeb přestala posílat logy.

**Část C.** 40 000 požadavků, SLO 99,95 % povoluje 0,05 % špatných, tedy 20. Skutečně špatných je 12
(8 jednotlivých chyb `i % 4999 == 0` a 4 chyby výpadku 30000 až 30003). SLI = 39 988 / 40 000 = 99,97 %,
spotřeba rozpočtu 12 / 20 = 60 %, zbývá 40 %.

Burn rate: v hodině s výpadkem selhaly 4 z 60 požadavků, tedy 6,67 %. Povoleno je 0,05 %, burn rate je
6,67 / 0,05 = 133,3. Takové tempo by měsíční rozpočet (720 hodin) vyčerpalo za 720 / 133,3 = 5,4 hodiny.
Hodiny s jednou chybou mají burn rate 1 / 60 / 0,0005 = 33,3. Obě hodnoty jsou nad prahem rychlého alertu 14,4,
protože při 60 požadavcích za hodinu je i jedna chyba 1,67 %. U služeb s malým provozem proto k podmínce přidejte
nejmenší počet chyb, jinak vás vzbudí jediný neúspěšný požadavek.

**Část A a D.** Stejné nastavení popisuje [`observability/bicep/main.bicep`](../observability/bicep/main.bicep), nasadíte ho příkazem
z oddílu Alternativa v Cloud Shellu. Samotnou action group založí i příkaz:

```bash
az monitor action-group create -g rg-sentinel-s01 -n ag-ops-s01 --short-name ops-s01 \
  --action email oncall vas.email@example.com usecommonalertschema
```
