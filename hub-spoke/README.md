# hub-spoke – síť AcmeSoft třikrát: az CLI, Bicep a Terraform

Stejná topologie hub-spoke podle adresního plánu AcmeSoft ve třech podobách. Hub `vnet-hub-weu-s01` (10.0.0.0/22),
spoky ERP (10.1.0.0/16), e-shop (10.2.0.0/16) a data (10.3.0.0/16), obousměrný peering hub ↔ spoke. Spoky spolu
přímo propojené nejsou (peering není tranzitivní).

| Složka | K čemu | Cvičení |
|---|---|---|
| [`cli/`](cli/) | skripty az CLI pro mini-lab sítě (hub, dva spoky, Private Endpoint, Private DNS) | [labs/03-hub-spoke-private-link.md](../labs/03-hub-spoke-private-link.md) |
| [`bicep/`](bicep/) | celý hub-spoke jako kód v Bicep, nasazení na úrovni předplatného | [labs/06-iac-hub-spoke-pipeline.md](../labs/06-iac-hub-spoke-pipeline.md) |
| [`terraform/`](terraform/) | totéž v Terraformu (azurerm 5.x), stav v Azure Storage | [labs/06-iac-hub-spoke-pipeline.md](../labs/06-iac-hub-spoke-pipeline.md) |

Pipeline, které tento kód nasazují, jsou v [`../pipelines/`](../pipelines/), pravidla kontrol v [`../policy-as-code/`](../policy-as-code/).

## Co se vytvoří (Bicep i Terraform)

| Zdroj | Název (účastník s01) | Poznámka |
|---|---|---|
| Resource groups | `rg-hub-prod-weu-s01`, `rg-erp-prod-weu-s01`, `rg-eshop-prod-weu-s01`, `rg-data-prod-weu-s01` | Terraform s `s01.tfvars` místo `prod` používá `dev`, aby se obě varianty nepletly; ve sdíleném předplatném jen vaše jedna RG |
| Hub | `vnet-hub-weu-s01` 10.0.0.0/22 | AzureFirewallSubnet, GatewaySubnet, AzureBastionSubnet, snet-dns-in, snet-dns-out |
| Spoky | `vnet-erp-prod-weu-s01`, `vnet-eshop-prod-weu-s01`, `vnet-data-prod-weu-s01` | podsítě `snet-app`, `snet-pep` |
| NSG | `nsg-<síť>-<podsíť>` | na každé běžné podsíti, bez pravidel (platí výchozí pravidla) |
| Peering | `peer-hub-to-<app>`, `peer-<app>-to-hub` | `allowForwardedTraffic` pro budoucí firewall |
| Tagy | `CostCenter`, `Owner`, `Environment`, `Application`, `DataClass` | podle ACMESOFT |

Všechny podsítě jsou **privátní** (`defaultOutboundAccess: false` / `default_outbound_access_enabled = false`).

**Firewall je vypnutý přepínač.** `deployFirewall = true` (Bicep) nebo `deploy_firewall = true` (Terraform) nasadí
Azure Firewall Standard s politikou, veřejnou IP a tabulky tras spoků s výchozí trasou 0.0.0.0/0 → 10.0.0.4.
V tréninkovém prostředí to zablokuje pojistka lektora (Azure Policy na MG AZ2), je to jen ukázka lektora.
VPN Gateway se nenasazuje vůbec, GatewaySubnet je jen připravená.

## Jak spustit (Cloud Shell, Bash)

```bash
cd azure2-kurz/hub-spoke

# Bicep: nejdřív what-if, pak nasazení
az deployment sub what-if --location westeurope --template-file bicep/main.bicep --parameters bicep/main.bicepparam
az deployment sub create  --location westeurope --template-file bicep/main.bicep --parameters bicep/main.bicepparam

# Terraform (s01.tfvars nasazuje prostředí dev, vedle Bicep varianty prod)
cd terraform
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
printf 'terraform {\n  backend "local" {}\n}\n' > backend_override.tf   # místní stav; pro vzdálený vynechte a přidejte -backend-config=backend.hcl
terraform init
terraform plan  -var-file=s01.tfvars -out=tfplan
terraform apply tfplan
```

Před spuštěním v `bicep/main.bicepparam` nebo `terraform/s01.tfvars` přepište příponu `s01` na své číslo.
**Sdílené předplatné:** vyplňte `singleResourceGroup` / `single_resource_group` názvem své resource group, vše se pak
nasadí do ní. Terraform k tomu stačí role Contributor na vaší RG, Bicep nasazuje na úrovni předplatného
(`az deployment sub`) a potřebuje právo zapisovat nasazení na předplatné.

Terraform bez souboru `backend_override.tf` čeká vzdálený stav: zkopírujte `backend.hcl.example` do `backend.hcl`,
účet úložiště vytvoří skript [`../pipelines/github-actions/setup-oidc.sh`](../pipelines/github-actions/setup-oidc.sh).

## Kolik to stojí

Virtuální sítě, podsítě, NSG a route tables jsou zdarma. Platí se přenos dat přes peering ve stejném regionu,
0,01 USD za GB odchozích i příchozích dat (Azure Retail Prices API, West Europe, listopad 2026); ve cvičení bez
provozu prakticky nula. Azure Firewall Standard při zapnutém přepínači stojí 1,25 USD za hodinu nasazení
(asi 900 USD měsíčně) plus 0,016 USD za zpracovaný GB a veřejná IP 0,005 USD za hodinu.

## Úklid

```bash
# Bicep i Terraform bez vzdáleného stavu: smažte resource groups
for env in prod dev; do for rg in hub erp eshop data; do az group delete -n rg-$rg-$env-weu-s01 --yes --no-wait; done; done
# Terraform se stavem
terraform destroy -var-file=s01.tfvars
```

Ve sdíleném předplatném mažte jen sítě ve své RG (`az network vnet delete …`), samotnou RG nechte.
