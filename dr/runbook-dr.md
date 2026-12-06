# DR runbook – AcmeSoft (šablona)

Runbook pro havárii regionu West Europe. Vyplňte jména, kontakty a odkazy; prázdná pole jsou v `<špičatých závorkách>`.
Runbook píše a udržuje tým, který ho spouští. Po každém cvičení ho aktualizujte (oddíl 9).

| Položka | Hodnota |
|---|---|
| Verze a datum | `<1.0, datum>` |
| Vlastník | platformní tým AcmeSoft |
| Primární region | West Europe |
| Region obnovy | North Europe (hub `vnet-hub-neu`, 10.100.0.0/22) |
| Poslední test | `<datum, odkaz na protokol>` |

## 1. Rozsah a cíle

| Aplikace | Cílové SLO | RTO | RPO | Mechanismus obnovy |
|---|---|---|---|---|
| E-shop | 99,95 % | 1 h | 5 min | zóny ve West Europe; warm standby v North Europe; Azure SQL failover group (customer-managed); Front Door s prioritou originů |
| ERP | 99,9 % | 4 h | 1 h | Azure Site Recovery do North Europe, recovery plan se třemi skupinami |
| Data | 99,9 % | 8 h | 1 h | úložiště GZRS, customer-managed failover účtu |
| Interní nástroje | 99 % | 24 h | 24 h | Azure Backup, obnova z geo-redundantního trezoru (Cross Region Restore), Enhanced policy se zálohou každé 4 hodiny, aby se RPO 24 h vešlo i s kopírováním do páru |

## 2. Role

| Role | Kdo | Zástupce | Úkol |
|---|---|---|---|
| Incident commander | `<jméno>` | `<jméno>` | vyhlašuje DR, řídí postup, rozhoduje o failbacku |
| Platforma (síť, identita) | `<jméno>` | `<jméno>` | Front Door, DNS, hub North Europe, přístupy |
| Data | `<jméno>` | `<jméno>` | Azure SQL, úložiště, ověření RPO |
| Aplikace e-shop | `<jméno>` | `<jméno>` | škálování warm standby, smoke test |
| Aplikace ERP | `<jméno>` | `<jméno>` | recovery plan Site Recovery, kontrola ERP |
| Komunikace | `<jméno>` | `<jméno>` | interní kanál, stavová stránka, hlášení regulovanému zákazníkovi |

Kontakty mimo firemní e-mail a Teams (ty mohou být při havárii nedostupné): `<telefonní seznam, kde je uložen>`.
Přístup při výpadku identity: break-glass účty, `<kde je postup>`.

## 3. Kritéria vyhlášení DR

DR se vyhlašuje, když platí aspoň jedno:

- Azure Service Health hlásí výpadek regionu West Europe pro službu, na které aplikace stojí, a odhad obnovy je delší
  než zbývající RTO;
- e-shop je nedostupný déle než 15 minut a příčina není v aplikaci (Resource Health, test dostupnosti z více míst);
- `<další kritérium>`.

Rozhodnutí zapište do incidentu s časem. Od tohoto okamžiku běží čas pro porovnání s RTO.

## 4. Postup failoveru (pořadí: data, aplikace, provoz)

| Krok | Kdo | Akce | Kontrola | Cílový čas |
|---|---|---|---|---|
| 4.1 | Data | Azure SQL: **SQL servers** > primární server > **Failover groups** > skupina > **Failover** | role serverů se prohodí, read-write listener odpovídá | 2 min |
| 4.2 | Data | U úložiště ověřte **Last Sync Time**, rozhodněte o failoveru účtu (**Data management** > **Redundancy** > **Prepare for Customer-Managed failover**) | čas posledního zápisu proti Last Sync Time | 10 min |
| 4.3 | ERP | **Recovery Services vault** > **Recovery Plans** > plán ERP > **Failover**, bod **Latest processed** | skupiny 1–3 doběhly, runbooky bez chyby | 60 min |
| 4.4 | E-shop | škálování App Service plan v North Europe na produkční počet instancí | počet instancí, health check zelený | 10 min |
| 4.5 | Platforma | Front Door: origin West Europe **Disabled** (nebo jen ověřit automatické přepnutí) | provoz jde do North Europe | 5 min |
| 4.6 | Platforma | DNS a connection stringy, které nejdou přes listener nebo Front Door | `<seznam záznamů>` | 10 min |
| 4.7 | ERP | po recovery planu nasaďte z Terraformu rozhraní pro e-shop `app-erp-api` v North Europe | e-shop přečte stav skladu | 20 min |
| 4.8 | E-shop | až po zkušební objednávce nasaďte z Terraformu čtyři VM vyhledávání zboží | hledání vrací výsledky, do té doby katalog běží bez něj | 60 min |

## 5. Ověření

- Smoke test e-shopu: přihlášení, košík, objednávka s testovací platbou, e-mail o objednávce.
- ERP: přihlášení, čtení posledních dokladů, zápis testovacího dokladu.
- RPO: poslední objednávka v databázi proti poslední objednávce v logu aplikace; u úložiště Last Sync Time.
- Zapište skutečné časy všech kroků do incidentu.

## 6. Komunikace

| Komu | Kdy | Kanál | Šablona |
|---|---|---|---|
| Vedení AcmeSoft | při vyhlášení a každých 30 minut | telefon, `<kanál>` | `<odkaz>` |
| Zákazníci e-shopu | do 15 minut od vyhlášení | stavová stránka | `<odkaz>` |
| Regulovaný zákazník | `<lhůta podle smlouvy>` | `<kanál podle smlouvy>` | `<odkaz>` |

## 7. Failback

Failback je samostatný plán, spouští se až po stabilizaci West Europe a po rozhodnutí incident commandera:

1. Site Recovery: po **Commit** spusťte **Re-protect** (replikace North Europe → West Europe), po synchronizaci plánovaný
   failover zpět a znovu Re-protect.
2. Azure SQL: plánovaný failover failover group zpět na West Europe (bez ztráty dat).
3. Úložiště: po unplanned failoveru je účet LRS v North Europe; zapněte znovu geo-redundanci a po synchronizaci
   proveďte planned failover zpět.
4. Front Door: origin West Europe znovu **Enabled**, warm standby zpět na menší kapacitu.

## 8. Po incidentu

- Postmortem bez obviňování do 5 pracovních dnů.
- Porovnání naměřených časů s RTO a RPO, úkoly do backlogu.

## 9. Historie změn

| Datum | Změna | Kdo |
|---|---|---|
| `<datum>` | první verze | `<jméno>` |
