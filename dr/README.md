# DR, BCP a odolnost

Materiály ke kapitole o obnově po havárii: kód pro Chaos Studio a šablony, které AcmeSoft potřebuje, aby doložil
RTO a RPO regulovanému zákazníkovi. Zadání cvičení je v [`labs/09-chaos-dr.md`](../labs/09-chaos-dr.md).

| Soubor | Co to je |
|---|---|
| [`chaos/main.tf`](chaos/main.tf) | Terraform: levný cíl (VNet a NSG), povolení Chaos Studia na NSG, klasický experiment s výpadkem DNS a role jeho identity |
| [`chaos/variables.tf`](chaos/variables.tf), [`terraform.tfvars.example`](chaos/terraform.tfvars.example) | proměnné (přípona účastníka, rozsah adres, délka poruchy, volitelný workspace) |
| [`chaos/workspace.tf`](chaos/workspace.tf) | volitelná varianta s Chaos Studio Workspace nad stejným cílem (azapi, preview API) |
| [`runbook-dr.md`](runbook-dr.md) | šablona DR runbooku vyplněná pro e-shop a ERP AcmeSoft |
| [`plan-testu-dr.md`](plan-testu-dr.md) | plán testů DR na rok: tabletop, chaos testy, obnova ze zálohy, testovací failover, plné cvičení |

## Jak spustit

```bash
cd ~/azure2-kurz
bash labs/09-chaos-dr/nasad.sh s01
```

Nebo ručně:

```bash
cd ~/azure2-kurz/dr/chaos
az provider register --namespace Microsoft.Chaos --wait
az group create -n rg-chaos-s01 -l westeurope
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
terraform init
terraform apply -var suffix=s01
```

Nasazení vytvoří zdroje, poruchu ale nespustí. Experiment spustíte v portálu (**Chaos Studio** > **Experiments** >
`exp-dns-s01` > **Start**) nebo voláním API přes `az rest` (postup v labu).

## Co se vytvoří

- `nsg-app-s01` a `vnet-chaos-s01` se subnetem `snet-app` (privátní subnet, NSG přiřazená),
- target `Microsoft-NetworkSecurityGroup` a capability `SecurityRule-1.0` na NSG,
- experiment `exp-dns-s01` ve West Europe se systémovou identitou,
- přiřazení role Network Contributor pro tuto identitu, jen na `nsg-app-s01`.

Proměnná `create_workspace=true` (soubor `workspace.tf`) přidá workspace `chaos-dr-s01` v North Europe. Workspaces jdou vytvořit jen v několika
regionech (prosinec 2026: East US 2, West US 2, West Central US, North Europe, Sweden Central, UK South, Japan East)
a zasahují do zdrojů v libovolném regionu. Klasické experimenty naopak jdou založit ve West Europe, v North Europe ne.

## Kolik to stojí

VNet, subnet a NSG se neplatí. Chaos Studio účtuje dobu běhu akcí, v Azure Retail Prices API je to 0,10 USD za akční
minutu (prosinec 2026). Desetiminutový běh s jednou poruchou tedy vyjde na 1 USD.

## Úklid

```bash
bash labs/09-chaos-dr/uklid.sh s01 --provest
```

Smazáním resource group zmizí experiment, jeho identita i přiřazení rolí v ní.

## Zdroje

- What is Azure Chaos Studio? (learn.microsoft.com/azure/chaos-studio/chaos-studio-overview)
- Chaos Studio Workspaces vs. Experiments (learn.microsoft.com/azure/chaos-studio/chaos-studio-workspaces-vs-experiments)
- Fault library, NSG Security Rule (learn.microsoft.com/azure/chaos-studio/chaos-studio-fault-library)
- Regional availability (learn.microsoft.com/azure/chaos-studio/chaos-studio-region-availability)
- Network security groups, Azure platform considerations (learn.microsoft.com/azure/virtual-network/network-security-groups-overview)
- Well-Architected Framework, RE:09 Disaster recovery (learn.microsoft.com/azure/well-architected/reliability/disaster-recovery)
