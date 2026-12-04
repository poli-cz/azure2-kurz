# Postmortem bez obviňování – šablona (AcmeSoft)

Postmortem píše tým po každém incidentu Sev0 a Sev1 (a po každém, ze kterého se chce poučit) do dvou pracovních
dnů. Popisuje systém, procesy a rozhodnutí, nikdy osoby. Otázka nezní „kdo to udělal“, ale „co v systému
dovolilo, aby se to stalo, a co to příště zachytí dřív“.

---

## Postmortem <INC-RRRR-MMDD>: <služba>, <jedna věta o dopadu>

| Položka | Hodnota |
|---|---|
| Datum a čas incidentu | `<od – do, časové pásmo>` |
| Severity | `<Sev0 / Sev1>` |
| Autor a účastníci | `<týmy a role>` |
| Stav | `<koncept / zkontrolováno / uzavřeno>` |

### Shrnutí

<3–5 vět pro vedení: co nefungovalo, jak dlouho, koho se to týkalo, jak to skončilo.>

### Dopad

- Zasažení zákazníci nebo funkce: `<...>`
- Délka: `<minuty>`; SLI v době incidentu: `<%>`
- Spotřeba error budgetu: `<% měsíčního rozpočtu, výpočet z observability/slo-eshop-apprequests.kql>`
- Smluvní dopad (SLA, regulovaný zákazník): `<ano/ne, co je potřeba oznámit>`

### Časová osa

| Čas | Událost | Zdroj |
|---|---|---|
| `<hh:mm>` | první příznak | `<metrika, log>` |
| `<hh:mm>` | alert vystřelil | `<alert rule>` |
| `<hh:mm>` | on-call potvrdil | `<Alerts, Teams>` |
| `<hh:mm>` | diagnóza | `<Application map, dotaz>` |
| `<hh:mm>` | zmírnění | `<rollback, škálování>` |
| `<hh:mm>` | obnova ověřena | `<SLI>` |

### Příčina a spouštěč

- Spouštěč: `<například nasazení verze 2.14 ERP API>`
- Příčina v systému: `<například chybějící index, pipeline bez výkonového testu>`
- Proč to nezachytily existující kontroly: `<...>`

### Co fungovalo

- `<například burn-rate alert, runbook s rollbackem>`

### Co nefungovalo nebo chybělo

- `<například alert pro ERP API chyběl, Teams workflow nemělo spoluvlastníka>`

### Úkoly

| Úkol | Typ (prevence / detekce / zmírnění) | Vlastník | Termín |
|---|---|---|---|
| `<výkonový test dotazů v pipeline>` | prevence | `<tým ERP>` | `<datum>` |
| `<SLO a burn-rate alert pro ERP API>` | detekce | `<platformní tým>` | `<datum>` |

### Poučení pro ostatní týmy

<1–3 věty, které stojí za sdílení v celé firmě.>
