# hub-spoke/cli – mini-lab 3 v az CLI

Skripty pro Cloud Shell (Bash), které postaví totéž co portálová varianta cvičení
[labs/03-hub-spoke-private-link.md](../../labs/03-hub-spoke-private-link.md): hub a dva spoky podle adresního plánu
AcmeSoft, peering, dvě testovací VM bez veřejné IP, storage account dostupný jen přes Private Endpoint a privátní
DNS zónu `privatelink.blob.core.windows.net`.

## Jak spustit

```bash
cd ~/azure2-kurz/hub-spoke/cli
bash vse.sh s01              # všechno najednou včetně kontroly a testů (asi 15 min), nebo po krocích:
bash 01-site.sh s01          # resource group, VNet, privátní subnety, peering (asi 3 min)
bash 02-vm.sh s01            # vm-erp-s01 a vm-eshop-s01, Standard_B2s_v2, Ubuntu 24.04 (asi 4 min)
bash 03-private-link.sh s01  # storage account, Private Endpoint, DNS zóna a linky (asi 3 min)
bash 04-testy.sh s01         # efektivní trasy, Next hop a testy přes Run command (asi 4 min)
bash 05-bonus-dns-link.sh s01  # volitelně: DNS link i do spoku e-shop a nový test
bash 99-uklid.sh s01         # smaže resource group rg-net-lab-s01
```

Místo `s01` napište svou příponu. Skript `00-promenne.sh` drží společné názvy a jednou vygeneruje jedinečný název
storage accountu (`stlabs01` a šest náhodných znaků), uloží ho do souboru `.st-s01` a další skripty ho čtou.
Ve sdíleném předplatném pracujete jen ve své resource group `rg-net-lab-s01`, kterou si skript sám založí
(nebo ji připravil lektor). Kvóta 5 VM Standard_B2s_v2 je tam společná, `02-vm.sh` spouštějí jen dvě skupiny
určené lektorem.

## Co se vytvoří

| Zdroj | Název (s01) | Poznámka |
|---|---|---|
| Resource group | `rg-net-lab-s01` | West Europe, povinné tagy AcmeSoft |
| Hub | `vnet-hub-weu-s01` 10.0.0.0/22 | subnet `snet-shared` 10.0.2.0/24 |
| Spoke ERP | `vnet-erp-prod-weu-s01` 10.1.0.0/16 | `snet-app` 10.1.1.0/24, `snet-pep` 10.1.2.0/24 |
| Spoke e-shop | `vnet-eshop-prod-weu-s01` 10.2.0.0/16 | `snet-app` 10.2.1.0/24 |
| Peering | `peer-hub-to-erp`, `peer-erp-to-hub`, `peer-hub-to-eshop`, `peer-eshop-to-hub` | spoky spolu peering nemají |
| VM | `vm-erp-s01` 10.1.1.4, `vm-eshop-s01` 10.2.1.4 | bez veřejné IP, NSG na NIC bez příchozích pravidel |
| Storage account | `stlabs01xxxxxx` | Public network access Disabled |
| Private Endpoint | `pep-stlabs01xxxxxx` | sub-resource `blob`, IP z `snet-pep` |
| Privátní DNS zóna | `privatelink.blob.core.windows.net` | linky na hub a spoke ERP, bonus i na e-shop |

Všechny subnety jsou privátní (`--default-outbound-access false`), VM tedy nemají přístup do internetu. Testy běží
přes Run command, SSH ani veřejná IP nejsou potřeba.

## Kolik to stojí

Dvě VM Standard_B2s_v2 s Linuxem stojí 0,096 USD za hodinu každá (Azure Retail Prices API, West Europe,
listopad 2026), plus malé disky. Private Endpoint se účtuje za hodinu a za zpracovaná GB, DNS zóna měsíčním
poplatkem; za 40 minut cvičení to jsou centy. Sítě a peering ve stejném regionu bez provozu nestojí prakticky nic.

## Úklid

```bash
bash 99-uklid.sh s01
```

Pokud vaši RG ve sdíleném předplatném založil lektor, `99-uklid.sh` nespouštějte a smažte jen VM, disky,
síťová rozhraní, endpoint, DNS zónu, storage account a sítě v ní.

## Firewall a UDR

Azure Firewall, route tables spoků a pravidla ukazuje lektor ve vlastním předplatném (v tréninkovém prostředí je
firewall zakázaný politikou). Kód s firewallem je ve variantách [`../bicep/`](../bicep/) a [`../terraform/`](../terraform/)
(přepínač `deployFirewall` / `deploy_firewall`).
