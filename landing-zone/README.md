# landing-zone – hierarchie management groups a policy baseline AcmeSoft

Kód k **Workshopu 1** (zadání v [`labs/02-workshop1-landing-zone.md`](../labs/02-workshop1-landing-zone.md)). Workshop
se staví příkazy az v Cloud Shellu; tahle složka drží JSON, ze kterého příkazy čtou, a stejná pravidla jako Terraform
(provider `hashicorp/azurerm` 5.x) pro variantu Policy as Code.

## Co je ve složce

| Soubor | Co dělá |
|---|---|
| `policies/acme-rg-costcenter-modify.json` | vlastní definice: tag `CostCenter` na resource group (Modify, role Tag Contributor) |
| `policies/acme-deny-public-ip.json` | vlastní definice: zákaz `Microsoft.Network/publicIPAddresses` (Deny) |
| `az/baseline-definitions.json` | seznam pěti definic iniciativy **AcmeSoft baseline** pro `az policy set-definition create --definitions` |
| `az/baseline-params.json` | parametry iniciativy (`allowedLocations`, `costCenterDefault`, `diagnosticResourceTypes`) pro `--params` |
| `az/sdilene-definitions.json` | iniciativa pro sdílené předplatné (bez `allowedLocationsRg`, navíc zákaz veřejných IP) |
| `hierarchie/` | varianta Terraform k části A2: 6 management groups pod `AZ2-sXX` |
| `pravidla/` | varianta Terraform k části B: definice, iniciativa, přiřazení s managed identity, role, zákaz veřejných IP na Corp |

V `az/*-definitions.json` stojí místo cesty k vlastním definicím zástupné `{DEFS}` a `{SFX}`; zadání je před
použitím nahradí příkazem `sed` (cesta k `AZ2-sXX`, u sdíleného předplatného k předplatnému a přípona `-sXX`).

Definice jsou v JSON, aby šly číst, verzovat a kontrolovat v pipeline (Policy as Code). Příkazy az z nich berou
`policyRule` a `parameters` přes `jq`, Terraform funkcí `file()` a `jsondecode()` (proměnná `policies_dir`), zdroj
pravdy je tedy jediný.

## Jak spustit (Cloud Shell, Bash)

Kroky az jsou v zadání workshopu (části A a B). Varianta Policy as Code postaví totéž Terraformem:

```bash
SUF=s01                                                        # vaše přípona
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv) # azurerm chce předplatné
cd ~/azure2-kurz/landing-zone/pravidla && terraform init
terraform plan -var suffix=$SUF -out ws1.tfplan && terraform apply ws1.tfplan
```

`terraform plan` ukáže, co vznikne, a nic nemění. Apply provede přesně uložený plán. Objekty se stejným názvem, které už
založily příkazy az, Terraform odmítne („already exists“); buď je smažte skriptem `uklid.sh`, nebo převezměte
`terraform import`. Složka `hierarchie/` postaví skupiny stejně, `pravidla/` je jen čte (`data "azurerm_management_group"`).

Pro bezpečné zavedení do existujícího prostředí spusťte plán s `-var enforce=false` (přiřazení v režimu DoNotEnforce),
nechte proběhnout vyhodnocení, projděte Compliance a teprve pak plán a apply bez této proměnné (Default).

## Co se vytvoří

- 6 management groups pod `AZ2-sXX`;
- 2 vlastní definice a 1 iniciativa uložené na `AZ2-sXX`;
- přiřazení `acme-baseline` na `AZ2-sXX` se system-assigned managed identity v West Europe a dvěma přiřazeními rolí
  pro tuto identitu (Tag Contributor a Contributor na `AZ2-sXX`);
- přiřazení `corp-deny-pip` na `az2-sXX-corp`.

Předplatné v `az2-sXX-corp` dědí přiřazení celé cesty nad sebou: zákaz veřejných IP z `az2-sXX-corp`, baseline
z `AZ2-sXX` i pojistku lektora z `AZ2`.

## Kolik to stojí

Nic. Azure Policy je pro zdroje v Azure zdarma (azure.microsoft.com/pricing/details/azure-policy, ověřeno 11/2026),
management groups a přiřazení rolí také. Platí se jen zdroje, které při testech vytvoříte.

## Celé řešení jedním během

`bash labs/02-workshop1-landing-zone/nasad.sh s01 --sub AZURE-TRAIN-01` z kořene repa projde stejné kroky az jako
zadání, přesune předplatné, založí testovací objekty a počká, až pravidla začnou platit (asi 15 minut). Jde pustit
opakovaně, co už existuje, přeskočí.

## Jak uklidit

```bash
cd ~/azure2-kurz
bash labs/02-workshop1-landing-zone/uklid.sh s01              # jen vypíše, co by udělal
bash labs/02-workshop1-landing-zone/uklid.sh s01 --provest    # vrátí předplatné do AZ2-s01 a smaže pravidla i hierarchii
```

Skript drží pořadí, na kterém úklid stojí (předplatné, role managed identity, přiřazení, iniciativa, definice, skupiny od
nejnižší úrovně), maže podle názvů (funguje pro objekty z az, z Terraformu i naklikané) a nakonec smaže místní stav
Terraformu, pokud jste zkusili variantu Policy as Code.
`terraform destroy` by předplatné z Corp nevrátil a skupinu s předplatným by Azure smazat odmítl.

## Kontrola kódu

Lektor ověřuje kód skriptem `tools/check.sh landing-zone` (terraform fmt a validate v každé složce, kontrola JSON v Dockeru).
