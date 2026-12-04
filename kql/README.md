# kql – knihovna dotazů KQL ke kapitole 07

Dotazy pro Log Analytics (Azure Monitor Logs). Názvy tabulek a sloupců odpovídají referenci tabulek Azure Monitor
(workspace-based Application Insights: `AppRequests`, `AppDependencies`, `AppExceptions`; Activity log: `AzureActivity`;
spotřeba workspace: `Usage`). Klasické rozhraní Application Insights používá jiné názvy (`requests`, `timestamp`,
`duration`), tyto dotazy jsou pro workspace.

| Soubor | Co ukazuje | Potřebná data |
|---|---|---|
| `01-pozadavky-prehled.kql` | where, summarize, bin, percentile, render | Application Insights |
| `02-let-datatable-funkce.kql` | let, datatable, tabulková funkce, invoke | žádná (datatable) |
| `03-join-zavislosti.kql` | join kind=inner přes OperationId | Application Insights |
| `04-parse-mvexpand.kql` | parse, mv-expand | žádná (datatable) |
| `05-make-series-pozadavky.kql` | make-series, series_decompose_anomalies | Application Insights |
| `06-usage-anomalie.kql` | anomálie objemu placených dat po tabulkách (mini-lab) | workspace s placenými daty za 21 dní (`Usage`) |
| `07-alert-delete.kql` | dotaz pro log search alert (mini-lab) | Activity log ve workspace |
| `08-ingest-podle-tabulek.kql` | kolik GB stojí každá tabulka | každý workspace |
| `09-trasa-objednavky.kql` | celá distribuovaná trasa jedné operace | Application Insights |
| `10-anomalie-syntetika.kql` | anomálie s týdenním rytmem, odstávka v pracovní den (mini-lab) | žádná (range) |

## Jak spustit

Azure portál > váš Log Analytics workspace > **Logs**, přepněte z režimu Simple do **KQL mode**, vložte obsah
souboru a zvolte **Run**. Časový rozsah v dotazu má přednost před výběrem Time range v portálu.

Dotazy nic nevytvářejí. Platí se jen dotazy nad tabulkami s plánem Basic nebo Auxiliary (0,0065 USD za prohledaný
GB, West Europe, 11/2026); tabulky v těchto dotazech mají výchozí plán Analytics, kde je dotaz v ceně.

## Úklid

Není potřeba. Pokud si dotaz uložíte jako funkci (Save > Save as function), smažete ji v **Logs > Functions**.
