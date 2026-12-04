# observability – SLO dotazy, alerty jako kód, runbook a postmortem

Materiály ke kapitole „Provoz, observabilita a SLO“ a k Mini-labu 7 ([`labs/07-kql-slo-alerty.md`](../labs/07-kql-slo-alerty.md)).
Knihovna obecných dotazů KQL je ve složce [`kql/`](../kql/README.md).

## Co tu je

| Soubor | Co to je |
|---|---|
| `slo-sli-errorbudget.kql` | SLI a spotřeba error budgetu na syntetických datech (běží v každém workspace, mini-lab) |
| `slo-burnrate-syntetika.kql` | burn rate po hodinách na stejných syntetických datech (mini-lab) |
| `slo-eshop-apprequests.kql` | SLI e-shopu za 30 dní nad tabulkou `AppRequests` (Application Insights) |
| `slo-eshop-burnrate-alert.kql` | dotaz pro log search alert rychlého spalování (okno 1 h, burn rate 14,4) |
| `bicep/main.bicep` | action group, log search alert nad `AzureActivity` a dvě alert processing rules |
| `runbook-incident.md` | šablona runbooku incidentu |
| `runbooks/eshop-burn-fast.md` | vyplněný runbook k alertu `alr-eshop-burn-fast` ze slidu Runbook v noci |
| `postmortem.md` | šablona postmortemu bez obviňování |

## Jak spustit Bicep

Předpoklad: resource group `rg-sentinel-s01` s workspace `law-sentinel-s01` z Workshopu 2 a s napojeným
Activity logem (`sentinel/bicep/activity-log.bicep`). Všechno založí jeden příkaz z kořene repa:

```bash
az deployment group create -g rg-sentinel-s01 -f observability/bicep/main.bicep \
  -p suffix=s01 emailAddress=vas.email@example.com
```

Pracujete pod jiným účtem než `student01`? Přidejte `callerPrefix=<začátek vašeho přihlašovacího jména>`, jinak alert
vaše mazání nezachytí. Okno údržby začne 35 minut po nasazení a skončí za tři hodiny. Druhé nasazení ho posune.

## Co se vytvoří

- action group `ag-ops-s01` s e-mailem (common alert schema zapnuté),
- log search alert `alr-delete-s01` (každých 5 minut, Sev3) na úspěšné smazání prostředku vaším účtem,
- alert processing rule `apr-udrzba-s01` (suppression v okně údržby, jen pro alerty pravidla `alr-delete-s01`; po vytvoření
  nebo změně začne platit až do 30 minut, okno proto začíná 35 minut po nasazení),
- alert processing rule `apr-sev01-s01` (alertům Sev0 a Sev1 v resource group přidá `ag-ops-s01`).

## Kolik to stojí

Ceny Azure Retail Prices API, West Europe, ověřeno 27. 11. 2026 (USD, pay-as-you-go):

- log search alert s frekvencí 5 minut 1,50 USD měsíčně, účtuje se poměrně za dobu existence pravidla,
- e-mailové notifikace: prvních 1 000 měsíčně za 0 USD,
- action group a alert processing rules bez poplatku,
- dotazy nad tabulkami s plánem Analytics jsou v ceně ingestu.

## Úklid

```bash
bash labs/07-kql-slo-alerty/uklid.sh s01             # vypíše, co by smazal
bash labs/07-kql-slo-alerty/uklid.sh s01 --provest   # smaže pravidlo, obě processing rules a action group
```

Workspace skript nechá na místě.

Celou `rg-sentinel-s01` smažte na konci kurzu, až ji nebude potřebovat žádné další cvičení.
