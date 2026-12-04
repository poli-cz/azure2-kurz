# E-shop: rychlé spalování rozpočtu chyb

Vyplněná ukázka podle šablony [`runbook-incident.md`](../runbook-incident.md). AcmeSoft je smyšlená firma.

| Položka | Hodnota |
|---|---|
| Alert rule | `alr-eshop-burn-fast`, dotaz [`slo-eshop-burnrate-alert.kql`](../slo-eshop-burnrate-alert.kql) |
| Severity | Sev1 |
| SLO | e-shop 99,95 % dobrých požadavků za 30 dní, práh burn rate 14,4 za hodinu |
| Vlastník | tým e-shopu, eshop@acmesoft.example |
| Eskalace | po 10 minutách záložní kolega, po 20 minutách vedoucí provozu (PagerDuty) |

## 1. Převezměte alert do 5 minut

**Monitor > Alerts**, u alertu nastavte **User response** na **Acknowledged**. Do Teams napište „Řeším alr-eshop-burn-fast, další zpráva do 15 minut“.

## 2. Posuďte dopad

Dotaz [`kql/01-pozadavky-prehled.kql`](../../kql/01-pozadavky-prehled.kql) ukáže, kdy chyby začaly. Dotaz [`kql/03-join-zavislosti.kql`](../../kql/03-join-zavislosti.kql) ukáže, která závislost selhává.

## 3. Zjistěte, co se za poslední dvě hodiny změnilo

```bash
az monitor activity-log list -g rg-eshop-prod-weu --offset 2h \
  --query "[].{cas:eventTimestamp, akce:operationName.value}" -o table
az monitor activity-log list -g rg-erp-prod-weu --offset 2h \
  --query "[].{cas:eventTimestamp, akce:operationName.value}" -o table
```

## 4. Zmírněte dopad

| Situace | Krok |
|---|---|
| Chyba přišla s nasazením rozhraní ERP | vraťte předchozí verzi příkazem níže |
| Chyba přišla s nasazením e-shopu | vraťte předchozí verzi e-shopu přes jeho slot staging |
| Nic se neměnilo | **Service Health** a **Resource health**, pak eskalace |

```bash
# předchozí verze zůstala ve slotu staging
az webapp deployment slot swap -g rg-erp-prod-weu \
  -n app-erp-api-prod-weu --slot staging --target-slot production
```

## 5. Ověřte obnovu

Chybovost je 15 minut nulová a alert přešel do stavu **Resolved**. Napište čas obnovy do Teams.

## 6. Uzavřete

Do dvou pracovních dnů založte postmortem podle [`postmortem.md`](../postmortem.md). Když některý krok neseděl, opravte ho hned.
