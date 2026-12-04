# Runbook incidentu – šablona (AcmeSoft)

Runbook je krátký návod pro člověka, který má službu ve tři ráno na starosti, i když ji sám nestaví.
Jeden runbook patří k jednomu alertu nebo k jedné skupině alertů. Odkaz na něj dejte do popisu
(Description) alert rule, ať ho on-call uvidí přímo v notifikaci.

Zkopírujte šablonu do repa týmu jako `runbooks/<sluzba>-<alert>.md` a vyplňte vše v `<...>`.

---

## <Služba>: <název alertu>

| Položka | Hodnota |
|---|---|
| Alert rule | `<název pravidla, například alr-eshop-burn-fast>` |
| Severity | `<Sev0 až Sev4>` |
| SLO, kterého se týká | `<například e-shop 99,95 % úspěšných požadavků za 30 dní>` |
| Vlastník runbooku | `<tým a e-mail>` |
| Eskalace | `<kdo další, za jak dlouho, jakým kanálem>` |
| Poslední ověření runbooku | `<datum, kdo ho prošel nanečisto>` |

### 1. Potvrďte převzetí (do 5 minut)

1. V Azure portálu otevřete **Monitor > Alerts**, alert vyberte a nastavte **User response** na **Acknowledged**.
2. Do kanálu incidentů v Teams napište: „Řeším `<alert>`, další zpráva do 15 minut.“
3. Při Sev0 určete vedoucího incidentu (incident commander), který komunikuje, zatímco vy hledáte příčinu.

### 2. Posuďte dopad (do 10 minut)

- Workbook **SLO `<služba>`**: aktuální SLI, burn rate za 1 h a 6 h, zbytek error budgetu.
- Dotaz pro ruční kontrolu (`observability/slo-eshop-apprequests.kql` s oknem `ago(1h)`).
- Rozhodněte: jde o celou službu, jednu funkci, nebo jednu skupinu zákazníků?

### 3. Najděte místo poruchy

1. Application Insights > **Investigate > Application map**: která komponenta je červená, která závislost je pomalá.
2. **Investigate > Failures**, záložka Operations nebo Dependencies, **Drill into** a **End-to-end transaction details**.
3. **Activity log** předplatného a historie pipeline: co se za poslední 2 hodiny nasadilo nebo změnilo?
4. **Service Health** a **Resource health**: nejde o výpadek platformy Azure?

### 4. Zmírněte dopad (oprava kódu počká na den)

| Situace | Krok | Příkaz nebo cesta v portálu |
|---|---|---|
| Chyba po nasazení | rollback na předchozí verzi | `<například swap slotu: az webapp deployment slot swap ...>` |
| Přetížení | škálování | `<az webapp update / autoscale>` |
| Výpadek závislosti | přepnutí na zálohu nebo degradovaný režim | `<feature flag, Front Door origin>` |
| Výpadek regionu | DR postup | odkaz na DR runbook (kapitola DR a odolnost, složka `dr/`) |

### 5. Ověřte obnovu

- SLI je zpět nad cílem alespoň 15 minut.
- Alert přešel do stavu **Resolved** (u stateful pravidla) a nové alerty nechodí.
- Do kanálu incidentů napište čas obnovy a krátké shrnutí.

### 6. Uzavřete

- Do incidentu zapište časovou osu (začátek, detekce, převzetí, diagnóza, zmírnění, obnova).
- Pro Sev0 a Sev1 založte postmortem podle `observability/postmortem.md` do dvou pracovních dnů.
- Pokud runbook nesedí na realitu, opravte ho hned teď.

### Známé pasti

- `<například: po swapu slotu se 2 minuty zahřívá cache, burn rate ještě chvíli roste>`
- `<například: alert z Activity logu chodí s několikaminutovým zpožděním>`
