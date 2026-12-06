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
| `az/pravidlo-nsg.json` | tělo analytického pravidla pro `az rest` (Scheduled, dotaz z `kql/nsg-open-mgmt-port.kql` v poli `query`, ID `bf168646-…`) |
| `az/activity-logs.json` | kategorie Activity logu pro `az monitor diagnostic-settings subscription create --logs` |
| `az/pripojeni.json` | API připojení `azuresentinel-…` s managed identity (`parameterValueType: Alternative`) |
| `az/playbook.json` | Logic App se spouštěčem Microsoft Sentinel incident a akcí Add comment to incident (V3), system-assigned identita |
| `az/automation-rule.json` | automation rule: tag `az2-nsg-mgmt-port` a spuštění playbooku (ID `d2de1e2a-…`) |
| `terraform/main.tf` | workspace `law-sentinel-<suffix>`, zapnutí Sentinelu, Activity log předplatného (diagnostic setting), analytické pravidlo (dotaz čte z `kql/nsg-open-mgmt-port.kql`), role a automation rule |
| `terraform/playbook.tf` | playbook: Logic App (Consumption) se spouštěčem Microsoft Sentinel incident a akcí Add comment to incident (V3), API připojení přes managed identity (`azapi`) |
| `terraform/variables.tf` | `suffix`, `create_workspace` (false = workspace z portálu), `activity_log`, `sentinel_principal_id`, tagy |
| `terraform/versions.tf`, `providers.tf`, `outputs.tf` | providery `azurerm` (~> 5.0) a `azapi` (~> 2.0), stav lokálně v této složce |

## Jak spustit

Hlavní cesta jsou příkazy az po krocích v [zadání Workshopu 2](../labs/05-workshop2-sentinel.md). Soubory `az/*.json`
obsahují zástupné řetězce `__SUB__`, `__SUF__` a `__TENANT__`, které zadání doplní funkcí `telo` (příkaz `sed`).
Celý postup jedním během, v Cloud Shellu (Bash) z kořene repa, pro účastníka 01:

```bash
bash labs/05-workshop2-sentinel/nasad.sh s01      # stejné příkazy az jako zadání, včetně rolí a testovací změny NSG
bash labs/05-workshop2-sentinel/overeni.sh s01    # kontrola po 10 až 25 minutách
```

Když změníte dotaz v `kql/nsg-open-mgmt-port.kql`, přeneste ho i do pole `query` v `az/pravidlo-nsg.json`.
Terraform ho čte ze souboru `.kql` sám.

Varianta jako kód, Terraformem (resource group musí existovat, ve workspace postaveném příkazy az skončí chybou
„already exists“, proto jiná přípona):

```bash
az group create -n rg-sentinel-s01tf -l westeurope
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
# object ID service principalu Azure Security Insights, bez něj nastavte Playbook permissions v portálu
SID=$(az ad sp show --id 98785600-1bb7-4fb9-b9fa-19afe2c8a360 --query id -o tsv)
terraform -chdir=sentinel/terraform init
terraform -chdir=sentinel/terraform apply -var suffix=s01tf -var sentinel_principal_id=$SID
```

První `apply` může u automation rule skončit chybou oprávnění, než se role propíše. Po minutě ho spusťte znovu.
Existující workspace použijete s `-var create_workspace=false`. Když už Activity log do workspace teče
(průvodce konektoru Azure Activity), přidejte `-var activity_log=false`, předplatné má jen pět diagnostic settings.

Proč dvě knihovny: `azurerm` má prostředky pro Sentinel (`azurerm_sentinel_*`), API připojení s managed identity
(`parameterValueType: Alternative`) ale neumí, proto jsou Logic App a připojení přes `azapi` s ARM definicí.

## Co se vytvoří

- Log Analytics workspace `law-sentinel-s01` (PerGB2018, retence 90 dní) se zapnutým Microsoft Sentinelem,
- analytické pravidlo **AZ2 – NSG otevírá port správy z internetu** (Scheduled, každých 5 minut, lookback 30 minut, incident se seskupením podle entit),
- Logic App `logic-az2-incident-comment-s01` s system-assigned managed identity a API připojení `azuresentinel-…`,
- přiřazení role **Microsoft Sentinel Responder** identitě playbooku na resource group,
- automation rule **AZ2 – tag a komentář k incidentu NSG** (při vytvoření incidentu z pravidla přidá tag `az2-nsg-mgmt-port` a spustí playbook),
- diagnostic setting předplatného `az2-activity-s01` (Activity log do workspace).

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
Nakonec smaže i lokální stav Terraformu (`sentinel/terraform/terraform.tfstate`). Variantu z Terraformu smažete
`terraform -chdir=sentinel/terraform destroy -var suffix=s01tf`.

## Zdroje

- Microsoft Learn: REST API Microsoft.SecurityInsights 2025-09-01 (Alert Rules, Automation Rules, Sentinel Onboarding States), Authenticate access with managed identities (Logic Apps, připojení `parameterValueType: Alternative`), Create scheduled analytics rules, Near-real-time rules, Automate threat response with playbooks,
  Authenticate playbooks to Microsoft Sentinel, Automation rules, Plan costs and understand pricing and billing (Sentinel).
- Terraform Registry: provider `hashicorp/azurerm` (`azurerm_sentinel_alert_rule_scheduled`, `azurerm_sentinel_automation_rule`, `azurerm_sentinel_log_analytics_workspace_onboarding`), provider `Azure/azapi`.
- Dotaz na NSG vychází z hunting dotazu „Port opened for an Azure Resource“ (řešení Azure Activity v repu Azure/Azure-Sentinel), který čte obsah pravidla z `responseBody`.
- Vzor playbooku: oficiální šablony v repu Azure/Azure-Sentinel (řešení SentinelSOARessentials).
