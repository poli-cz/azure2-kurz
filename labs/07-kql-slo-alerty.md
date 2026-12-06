# Mini-lab 7 – KQL, SLO a alerty

**Čas:** 30 minut (Den 2, kapitola Provoz, observabilita a SLO) a 5 minut na druhý test o půl hodiny později.
**Cena:** do 1 Kč. Log search alert s frekvencí 5 minut stojí 1,50 USD měsíčně a účtuje se poměrně, čtyři hodiny
existence jsou tedy necelý cent (asi 20 haléřů). Dotazy nad tabulkami s plánem Analytics jsou v ceně příjmu dat, tabulka
`AzureActivity` se neplatí a prvních 1 000 e-mailů měsíčně je za 0 USD (Azure Retail Prices API, West Europe, 11/2026).

Kód k cvičení: dotazy ve složce [`kql/`](../kql/README.md), SLO dotazy a Terraform ve složce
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
| 12–20 | Část B: KQL příkazem `az monitor log-analytics query` (funkce na `datatable`, anomálie) |
| 20–27 | Část C: SLI, error budget a burn rate na syntetických datech |
| 27–30 | Kontrola prvního testu |
| později | Část D: druhý test v okně údržby (nejdřív 35 minut po kroku 3) |

## Kroky

Všechny kroky jsou příkazy pro Cloud Shell (Bash). Portál otevřete jen na kontrolu, co příkaz udělal.

### Proměnné a rozšíření

```bash
source ~/azure2-kurz/labs/promenne.sh s01   # SUF, UCET, TAGY a přechod do ~/azure2-kurz
RG=rg-sentinel-$SUF                       # resource group workspace z Workshopu 2
WS=law-sentinel-$SUF
EMAIL=vas.email@example.com               # adresa, kterou během kurzu čtete
WS_ID=$(az monitor log-analytics workspace show -g $RG -n $WS --query id -o tsv)
WSID=$(az monitor log-analytics workspace show -g $RG -n $WS --query customerId -o tsv)
RG_ID=$(az group show -n $RG --query id -o tsv)
az extension add -n scheduled-query
az extension add -n alertsmanagement
az extension add -n log-analytics
```

Blok spusťte znovu po každém otevření Cloud Shellu. `WS_ID` je ID prostředku (pro alert), `WSID` je ID workspace
pro dotazy, `TAGY` (z `promenne.sh`) jsou povinné tagy AcmeSoft. Ve sdíleném předplatném nastavte `RG` a `WS` na workspace
kolegy. Rozšíření (log search alerty, processing rules, dotazy) az nainstaluje jednou za session
Cloud Shellu, při opakování jen ohlásí, že už jsou nainstalovaná.

### Část A – alert a první test

1. Action group s e-mailem a společným schématem zprávy:

   ```bash
   AG_ID=$(az monitor action-group create -g $RG -n ag-ops-$SUF --short-name ops-$SUF \
     --action email oncall $EMAIL usecommonalertschema --query id -o tsv); echo $AG_ID
   ```

   `AG_ID` je ID action group, alert ho v kroku 2 potřebuje celé (samotný název odmítne chybou `LinkedInvalidPropertyId`).
   Na adresu přijde e-mail o přidání do action group. V portálu uvidíte **Monitor > Alerts > Action groups** a `ag-ops-s01`.
2. Log search alert nad dotazem [`kql/07-alert-delete.kql`](../kql/07-alert-delete.kql). Příkaz sám nahradí
   `student01@` vaším účtem a vynechá komentáře:

   ```bash
   KQL=$(grep -v '^//' kql/07-alert-delete.kql | sed "s/student01@/${UCET%%@*}@/" | tr '\n' ' ')
   az monitor scheduled-query create -g $RG -n alr-delete-$SUF --scopes "$WS_ID" \
     --condition "count 'Q1' > 0" --condition-query Q1="$KQL" \
     --window-size 30m --evaluation-frequency 5m \
     --severity 3 --auto-mitigate false --action-groups "$AG_ID"
   ```

   `count 'Q1' > 0` znamená „aspoň jeden řádek“. `--auto-mitigate false` vypne automatické vyřešení, aby alert
   vystřelil i při druhém testu. V portálu uvidíte **Monitor > Alerts > Alert rules** a `alr-delete-s01`.

   Proč 30 minut, když pravidlo běží každých 5? Activity log se zpožďuje až o 20 minut a užší okno by událost minulo.
   Řádek `ingestion_time() > ago(6m)` v dotazu zařídí, že stejnou událost pravidlo neohlásí při každém běhu znovu.
3. Okno údržby od 35 minut do tří hodin od teď (čas v UTC), jen pro tento alert:

   ```bash
   OD=$(date -u -d '+35 min' '+%Y-%m-%d %H:%M:%S'); DO=$(date -u -d '+3 hours' '+%Y-%m-%d %H:%M:%S')
   az monitor alert-processing-rule create -g $RG -n apr-udrzba-$SUF \
     --scopes "$RG_ID" --rule-type RemoveAllActionGroups \
     --filter-alert-rule-name Equals alr-delete-$SUF \
     --schedule-start-datetime "$OD" --schedule-end-datetime "$DO" --schedule-time-zone UTC
   ```

   Bez filtru na název pravidla byste ztlumili i ostatní alerty v resource group. Pravidlo už neupravujte, každá změna
   znovu spustí až 30 minut čekání. V portálu uvidíte **Monitor > Alerts > Alert processing rules** a `apr-udrzba-s01`.
4. První test, založíte a smažete prázdnou resource group:

   ```bash
   az group create -n rg-test-$SUF -l westeurope -o table --tags $TAGY
   az group delete -n rg-test-$SUF --yes
   ```

   Druhý příkaz skončí bez výstupu. Alert a e-mail čekejte za 5 až 25 minut, zatím pokračujte částí B.

### Část B – KQL

5. Dotaz s `let` a `datatable` spustíte nad workspace:

   ```bash
   az monitor log-analytics query -w $WSID --analytics-query "$(cat kql/02-let-datatable-funkce.kql)" -o table
   ```

   Očekávaný výstup (az přidá sloupec `TableName`):

   | AppRoleName | Celkem | Spatne | SLI |
   |---|---|---|---|
   | eshop-api | 5 | 2 | 60 |
   | erp-api | 2 | 1 | 50 |

   Další dotazy pouštějte zkratkou `q`, kterou si teď nadefinujete:

   ```bash
   q() { az monitor log-analytics query -w $WSID --analytics-query "$(cat "$1")" -o table; }
   ```

   Změňte práh na 2000 ms a spusťte znovu. Co se stalo se SLI `eshop-api` a proč?

   ```bash
   az monitor log-analytics query -w $WSID -o table \
     --analytics-query "$(sed 's/prahMs = 1000/prahMs = 2000/' kql/02-let-datatable-funkce.kql)"
   ```
6. Spusťte `q kql/10-anomalie-syntetika.kql` ([dotaz](../kql/10-anomalie-syntetika.kql)). Očekávaný výstup jsou dva řádky:
   18. 11. s 20 GB (`Anomalie` 1) a 26. 11. se 4 GB (`Anomalie` -1). Proč je 4 GB ve čtvrtek anomálie a v sobotu ne?
7. Na skutečných datech zkuste `q kql/08-ingest-podle-tabulek.kql` ([dotaz](../kql/08-ingest-podle-tabulek.kql)). Uvidíte, které
   tabulky do vašeho workspace tečou a za které se platí. Dotaz
   [`kql/06-usage-anomalie.kql`](../kql/06-usage-anomalie.kql) bude v novém workspace prázdný, použijte ho ve firmě.

### Část C – SLI, error budget a burn rate

8. Zkontrolujte první test z kroku 4. V portálu uvidíte **Monitor > Alerts** s alertem `alr-delete-s01`, e-mail je ve
   schránce. Pokud ještě nedorazil, pokračujte.
9. Spusťte [`observability/slo-sli-errorbudget.kql`](../observability/slo-sli-errorbudget.kql):

   ```bash
   q observability/slo-sli-errorbudget.kql
   ```

   Data generuje operátor `range`, 40 000 požadavků po minutě, 12 z nich neúspěšných. Očekávaný výstup:

   | Celkem | Spatne | SLI | Povoleno | SpotrebaPct |
   |---|---|---|---|---|
   | 40000 | 12 | 99.97 | 20 | 60 |

10. Spusťte `q observability/slo-burnrate-syntetika.kql` ([dotaz](../observability/slo-burnrate-syntetika.kql)). Nejhorší
    hodina má burn rate 133.3, další dvě 33.3. Spočítejte, za kolik hodin by nejhorší tempo spotřebovalo celý měsíční
    rozpočet (720 / 133,3).

### Část D – druhý test v okně údržby

11. Až začne okno údržby (35 minut po kroku 3, například na konci kapitoly FinOps), zopakujte příkazy z kroku 4.
    V portálu uvidíte za 5 až 25 minut v **Monitor > Alerts** nový alert, e-mail nepřijde.
12. Celý lab ověříte skriptem, který jen čte:

    ```bash
    cd ~/azure2-kurz
    bash labs/07-kql-slo-alerty/overeni.sh s01
    ```

    U každého bodu vypíše `OK`, nebo `CHYBA` s radou. Před druhým testem hlásí poslední bod `CHYBA`, to je v pořádku.

### Hotové řešení jedním během

Kroky 1 až 4 pustí stejnými příkazy skript (účet si zjistí sám):

```bash
LAB_EMAIL=vas.email@example.com bash labs/07-kql-slo-alerty/nasad.sh s01
```

Pro zájemce je stejné nastavení i jako kód v [`observability/terraform`](../observability/terraform/main.tf)
(`terraform init` a `terraform apply -var suffix=s01 -var email_address=…`). Na cvičení ho nepouštějte vedle příkazů
az, vznikly by stejné zdroje dvakrát.

## Hotovo, když

- dotaz `slo-sli-errorbudget.kql` vrátí `SLI` 99.97 a `SpotrebaPct` 60;
- po smazání `rg-test-s01` je v **Monitor > Alerts** alert `alr-delete-s01` a přišel e-mail z `ag-ops-s01`;
- v okně údržby `apr-udrzba-s01` se alert po druhém testu v **Alerts** objeví, ale e-mail nepřijde;
- `overeni.sh` končí řádkem `0 k opravě`.

## Pasti

- **Alert nepřišel ani po 25 minutách:** spusťte `az monitor log-analytics query -w $WSID --analytics-query "AzureActivity | where TimeGenerated > ago(1h) | take 10" -o table`.
  Prázdný výsledek znamená, že Activity log do workspace neteče (chybí diagnostic setting předplatného z Workshopu 2).
- **Dotaz v alertu nic nenajde:** `Caller` u účtu je celé přihlašovací jméno (`student01@<váš tenant>.onmicrosoft.com`).
  Zkontrolujte prefix v dotazu. Při ručním zkoušení smažte řádek s `ingestion_time()`.
- **Přišly dva e-maily ke stejnému smazání:** dva běhy pravidla zachytily stejný záznam (minuta rezervy v dotazu). Je to v pořádku.
- **E-mail přišel i v okně údržby:** processing rule ještě nezačala platit (až 30 minut po vytvoření nebo poslední
  změně), okno ještě nezačalo, nebo filtr na název pravidla neodpovídá. Alert patří workspace, rozsah pravidla proto
  musí obsahovat resource group workspace. Smazaná resource group na rozsah vliv nemá.
- **Druhý test nevytvořil alert:** pravidlo vzniklo bez `--auto-mitigate false` a první alert ještě není vyřešený.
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

**Část A a D.** Příkazy z kroků 1 až 4 jsou celé řešení, stejné pouští `nasad.sh`. Jako kód je totéž
v [`observability/terraform/main.tf`](../observability/terraform/main.tf).
