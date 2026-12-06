# hub-spoke – síť AcmeSoft z az CLI a z Terraformu (Bicep jen pro srovnání)

Stejná topologie hub-spoke podle adresního plánu AcmeSoft. Hlavní jazyk kurzu je Terraform. Hub `vnet-hub-weu-s01` (10.0.0.0/22),
spoky ERP (10.1.0.0/16), e-shop (10.2.0.0/16) a data (10.3.0.0/16), obousměrný peering hub ↔ spoke. Spoky spolu
přímo propojené nejsou (peering není tranzitivní).

| Složka | K čemu | Cvičení |
|---|---|---|
| [`cli/`](cli/) | skripty az CLI pro mini-lab sítě (hub, dva spoky, Private Endpoint, Private DNS) | [labs/03-hub-spoke-private-link.md](../labs/03-hub-spoke-private-link.md) |
| [`terraform/`](terraform/) | celý hub-spoke jako kód v Terraformu (azurerm 5.x), stav v Azure Storage | [labs/06-iac-hub-spoke-pipeline.md](../labs/06-iac-hub-spoke-pipeline.md) |
| [`bicep/`](bicep/) | totéž v Bicepu, jen pro srovnání jazyků (slide „Kdy Bicep, kdy Terraform“), lab ho nepoužívá | – |

Pipeline, které tento kód nasazují, jsou v [`../pipelines/`](../pipelines/), pravidla kontrol v [`../policy-as-code/`](../policy-as-code/).

## Co se vytvoří

| Zdroj | Název (účastník s01) | Poznámka |
|---|---|---|
| Resource groups | `rg-hub-prod-weu-s01`, `rg-erp-prod-weu-s01`, `rg-eshop-prod-weu-s01`, `rg-data-prod-weu-s01` | ve sdíleném předplatném jen vaše jedna RG |
| Hub | `vnet-hub-weu-s01` 10.0.0.0/22 | AzureFirewallSubnet, GatewaySubnet, AzureBastionSubnet, snet-dns-in, snet-dns-out |
| Spoky | `vnet-erp-prod-weu-s01`, `vnet-eshop-prod-weu-s01`, `vnet-data-prod-weu-s01` | podsítě `snet-app`, `snet-pep` |
| NSG | `nsg-<síť>-<podsíť>` | na každé běžné podsíti, bez pravidel (platí výchozí pravidla) |
| Peering | `peer-hub-to-<app>`, `peer-<app>-to-hub` | `allowForwardedTraffic` pro budoucí firewall |
| Tagy | `CostCenter`, `Owner`, `Environment`, `Application`, `DataClass` | podle ACMESOFT |

Všechny podsítě jsou **privátní** (`defaultOutboundAccess: false` / `default_outbound_access_enabled = false`).

**Firewall je vypnutý přepínač.** `deploy_firewall = true` nasadí
Azure Firewall Basic s politikou, dvěma veřejnými IP (provoz a správa), podsítí AzureFirewallManagementSubnet a tabulky tras spoků s výchozí trasou 0.0.0.0/0 → 10.0.0.4.
V tréninkovém prostředí to zablokuje pojistka lektora (Azure Policy na MG AZ2), je to jen ukázka lektora.
VPN Gateway se nenasazuje vůbec, GatewaySubnet je jen připravená.

## Jak spustit (Cloud Shell, Bash)

```bash
cd azure2-kurz/hub-spoke/terraform
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
printf 'terraform {\n  backend "local" {}\n}\n' > backend_override.tf   # místní stav; pro vzdálený vynechte a přidejte -backend-config=backend.hcl
terraform init
terraform plan  -var-file=s01.tfvars -out=tfplan     # Plan: 38 to add
terraform apply tfplan
```

Před spuštěním v `s01.tfvars` přepište příponu `s01` na své číslo.
**Sdílené předplatné:** vyplňte `single_resource_group` názvem své resource group, vše se pak nasadí do ní
a stačí role Contributor na této RG.

Terraform bez souboru `backend_override.tf` čeká vzdálený stav: zkopírujte `backend.hcl.example` do `backend.hcl`,
účet úložiště vytvoří skript [`../pipelines/github-actions/setup-oidc.sh`](../pipelines/github-actions/setup-oidc.sh).
Místní stav přesunete příkazem `terraform init -migrate-state -backend-config=backend.hcl` (postup v labu 06, část C).

Bicep pro srovnání: `az deployment sub what-if --location westeurope --template-file bicep/main.bicep --parameters bicep/main.bicepparam`.

## Kolik to stojí

Virtuální sítě, podsítě, NSG a route tables jsou zdarma. Platí se přenos dat přes peering ve stejném regionu,
0,01 USD za GB odchozích i příchozích dat (Azure Retail Prices API, West Europe, listopad 2026); ve cvičení bez
provozu prakticky nula. Azure Firewall Basic při zapnutém přepínači stojí 0,395 USD za hodinu nasazení
(asi 288 USD měsíčně) plus 0,065 USD za zpracovaný GB a dvě veřejné IP po 0,005 USD za hodinu (Retail Prices API, 5. 12. 2026).

## Úklid

```bash
# Terraform se stavem (místním i v Azure Storage)
terraform destroy -var-file=s01.tfvars
# nebo bez stavu: smažte resource groups
for rg in hub erp eshop data; do az group delete -n rg-$rg-prod-weu-s01 --yes --no-wait; done
```

Ve sdíleném předplatném mažte jen sítě ve své RG (`az network vnet delete …`), samotnou RG nechte.
