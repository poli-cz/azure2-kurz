# sentinel – Microsoft Sentinel pro Workshop 2 (kapitola Bezpečnost)

Kód k [Workshopu 2](../labs/05-workshop2-sentinel.md) a k [Mini-labu 4 Defender for Cloud](../labs/04-defender.md).
Detekce nebezpečné změny sítě (NSG pravidlo otevírá port 22 nebo 3389 z internetu) nad Activity logem,
incident, automation rule a playbook, který k incidentu přidá komentář.

## Co tu je

| Soubor | Co to je |
|---|---|
| `kql/nsg-open-mgmt-port.kql` | dotaz analytického pravidla Workshopu 2 (AzureActivity, NSG pravidlo s portem 22/3389 ze zdroje Internet, `*` nebo `0.0.0.0/0`) |
| `kql/owner-role-assignment.kql` | doplňkové pravidlo: přiřazení privilegované role (Owner, User Access Administrator, RBAC Administrator) |
| `kql/nsg-zmeny-hunting.kql` | hunting dotaz na všechny změny NSG pravidel, pro ladění |
| `kql/kontrola-retezce.kql` | kontrola, že pravidlo vytvořilo alert a incident s tagem |
| `kql/azureactivity-kontrola.kql` | kontrola, že konektor Azure Activity posílá data |
| `kql/dfc-recommendations.kql` | Azure Resource Graph: nezdravá doporučení Defender for Cloud (Mini-lab 4) |
| `bicep/main.bicep` + `main.bicepparam` | vše pro workshop: workspace `law-sentinel-<suffix>`, zapnutí Sentinelu, pravidlo, playbook, role Microsoft Sentinel Responder, automation rule |
| `bicep/rule-nsg.bicep` | jen analytické pravidlo (Microsoft.SecurityInsights/alertRules, kind Scheduled), dotaz načte z `kql/` |
| `bicep/playbook.bicep` | jen playbook: Logic App (Consumption) se spouštěčem Microsoft Sentinel incident a akcí Add comment to incident (V3), připojení přes managed identity |
| `bicep/activity-log.bicep` | diagnostic setting předplatného: Activity log do workspace (alternativa ke konektoru přes Azure Policy) |
| `arm/playbook-incident-comment.json` | ARM šablona playbooku (vygenerovaná z `playbook.bicep`), pro **Deploy a custom template** v portálu |
| `arm/rule-nsg-open-mgmt-port.json` | ARM šablona pravidla (vygenerovaná z `rule-nsg.bicep`) |

## Jak spustit

V Cloud Shellu (Bash), z kořene repa, pro účastníka 01:

```bash
bash labs/05-workshop2-sentinel/nasad.sh s01      # všechno jedním během, včetně rolí a testovací změny NSG
bash labs/05-workshop2-sentinel/overeni.sh s01    # kontrola po 10 až 25 minutách
```

Jednotlivé kroky ručně:

```bash
az group create -n rg-sentinel-s01 -l westeurope
# object ID service principalu Azure Security Insights, bez něj nastavte Playbook permissions v portálu
SID=$(az ad sp show --id 98785600-1bb7-4fb9-b9fa-19afe2c8a360 --query id -o tsv)
az deployment group create -g rg-sentinel-s01 -f sentinel/bicep/main.bicep -p suffix=s01 sentinelPrincipalId=$SID
WS=$(az monitor log-analytics workspace show -g rg-sentinel-s01 -n law-sentinel-s01 --query id -o tsv)
az deployment sub create -l westeurope -f sentinel/bicep/activity-log.bicep -p workspaceId=$WS settingName=az2-activity-s01
```

První nasazení může u automation rule skončit chybou oprávnění, než se role propíše. Po minutě ho spusťte znovu.

ARM šablony nasadíte i bez Cloud Shellu: portál › **Deploy a custom template** › **Build your own template in the editor** › **Load file**.
Šablony v `arm/` se generují z Bicep:

```bash
az bicep build --file sentinel/bicep/playbook.bicep --outfile sentinel/arm/playbook-incident-comment.json
az bicep build --file sentinel/bicep/rule-nsg.bicep --outfile sentinel/arm/rule-nsg-open-mgmt-port.json
```

## Co se vytvoří

- Log Analytics workspace `law-sentinel-s01` (PerGB2018, retence 90 dní) se zapnutým Microsoft Sentinelem,
- analytické pravidlo **AZ2 – NSG otevírá port správy z internetu** (Scheduled, každých 5 minut, lookback 30 minut, incident se seskupením podle entit),
- Logic App `logic-az2-incident-comment-s01` s system-assigned managed identity a API připojení `azuresentinel-…`,
- přiřazení role **Microsoft Sentinel Responder** identitě playbooku na resource group,
- automation rule **AZ2 – tag a komentář k incidentu NSG** (při vytvoření incidentu z pravidla přidá tag `az2-nsg-mgmt-port` a spustí playbook),
- s `activity-log.bicep` diagnostic setting předplatného `az2-activity-s01`.

## Kolik to stojí

- Microsoft Sentinel: prvních 31 dní zdarma do 10 GB denně (nejvýš 20 workspaces v tenantu). Tabulka `AzureActivity` je v Sentinelu zdarma i potom.
  Analytická úroveň mimo zkušební období stojí 5,59 USD za GB (pay-as-you-go, West Europe, Azure Retail Prices API, listopad 2026).
- Logic App Consumption: platí se za provedené akce, jeden běh playbooku stojí zlomky centu.
- NSG bez VM: zdarma.

## Jak uklidit

Workspace používá i Mini-lab 7, úklid proto spusťte až po něm:

```bash
bash labs/05-workshop2-sentinel/uklid.sh s01              # vypíše, co by smazal
bash labs/05-workshop2-sentinel/uklid.sh s01 --provest
```

Diagnostic setting a přiřazení politiky leží na předplatném. Smazání resource group je neodstraní, skript je maže zvlášť.

## Zdroje

- Microsoft Learn: Create scheduled analytics rules, Near-real-time rules, Automate threat response with playbooks,
  Authenticate playbooks to Microsoft Sentinel, Automation rules, Plan costs and understand pricing and billing (Sentinel).
- Šablony ARM: `Microsoft.SecurityInsights/alertRules@2025-09-01`, `automationRules@2025-09-01`, `onboardingStates@2025-09-01`.
- Dotaz na NSG vychází z hunting dotazu „Port opened for an Azure Resource“ (řešení Azure Activity v repu Azure/Azure-Sentinel), který čte obsah pravidla z `responseBody`.
- Vzor playbooku: oficiální šablony v repu Azure/Azure-Sentinel (řešení SentinelSOARessentials).
