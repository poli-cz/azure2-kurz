# landing-zone – hierarchie management groups a policy baseline AcmeSoft

Kód k **Workshopu 1** (zadání v [`labs/02-workshop1-landing-zone.md`](../labs/02-workshop1-landing-zone.md)).
Pod vaší management group `AZ2-sXX` postaví zmenšenou hierarchii Azure Landing Zone a nasadí firemní pravidla
AcmeSoft jako kód.

## Co je ve složce

| Soubor | Co dělá |
|---|---|
| `01-hierarchy.bicep` | krok 1: management groups `az2-sXX-platform`, `-landingzones` (`-corp`, `-online`), `-sandbox`, `-decommissioned` |
| `modules/mg-hierarchy.bicep` | samotné management groups (vznikají v oboru tenantu přes `scope: tenant()`) |
| `02-policies.bicep` | krok 2: vlastní definice, iniciativa **AcmeSoft baseline**, její přiřazení na `AZ2-sXX` s managed identity a role pro identitu |
| `modules/corp-assignment.bicep` | přiřazení zákazu veřejných IP na `az2-sXX-corp` |
| `main.bicepparam` | parametry pro `02-policies.bicep` (přípona, regiony, výchozí CostCenter, režim vynucení) |
| `policies/acme-rg-costcenter-modify.json` | vlastní definice: tag `CostCenter` na resource group (Modify, role Tag Contributor) |
| `policies/acme-deny-public-ip.json` | vlastní definice: zákaz `Microsoft.Network/publicIPAddresses` (Deny) |
| `shared/rg-variant.bicep`, `shared/rg-assignment.bicep` | varianta pro sdílené předplatné: definice na předplatném, přiřazení na vaši resource group |

Definice jsou v JSON, aby šly číst, verzovat a kontrolovat v pipeline (Policy as Code). Bicep je načítá funkcí
`loadJsonContent()`, takže zdroj pravdy je jediný.

## Jak spustit (Cloud Shell, Bash)

```bash
cd ~/azure2-kurz/landing-zone
# 1) hierarchie
az deployment mg create --management-group-id AZ2-s01 --location westeurope \
  --name ws1-hierarchy-s01 --template-file 01-hierarchy.bicep --parameters suffix=s01
# 2) přesun předplatného do Corp
az account management-group subscription add --name az2-s01-corp --subscription "AZURE-TRAIN-01"
# 3) pravidla (v main.bicepparam nejdřív nastavte suffix)
az deployment mg create --management-group-id AZ2-s01 --location westeurope \
  --name ws1-policies-s01 --template-file 02-policies.bicep --parameters main.bicepparam
```

Změny si před nasazením prohlédnete příkazem `what-if` místo `create`.

Pro bezpečné zavedení do existujícího prostředí nastavte `enforcementMode = 'DoNotEnforce'`, nechte proběhnout
vyhodnocení, projděte Compliance a teprve pak přepněte na `Default`.

## Co se vytvoří

- 6 management groups pod `AZ2-sXX`;
- 2 vlastní definice a 1 iniciativa uložené na `AZ2-sXX`;
- přiřazení `acme-baseline` na `AZ2-sXX` se system-assigned managed identity v West Europe a dvěma přiřazeními rolí
  pro tuto identitu (Tag Contributor a Contributor na `AZ2-sXX`);
- přiřazení `corp-deny-pip` na `az2-sXX-corp`.

## Kolik to stojí

Nic. Azure Policy je pro zdroje v Azure zdarma (azure.microsoft.com/pricing/details/azure-policy, ověřeno 11/2026),
management groups a přiřazení rolí také. Platí se jen zdroje, které při testech vytvoříte.

## Celé řešení jedním během

`bash labs/02-workshop1-landing-zone/nasad.sh s01 --sub AZURE-TRAIN-01` z kořene repa nasadí hierarchii, pravidla i testovací
objekty a počká, až pravidla začnou platit (asi 15 minut). Jde pustit opakovaně.

## Jak uklidit

```bash
cd ~/azure2-kurz
bash labs/02-workshop1-landing-zone/uklid.sh s01              # jen vypíše, co by udělal
bash labs/02-workshop1-landing-zone/uklid.sh s01 --provest    # vrátí předplatné do AZ2-s01 a smaže pravidla i hierarchii
```

Skript drží pořadí, na kterém úklid stojí (předplatné, role managed identity, přiřazení, iniciativa, definice, skupiny od
nejnižší úrovně), a zvládne i sdílenou variantu. Když přiřazení `acme-baseline` smažete ručně bez rolí jeho identity,
další nasazení skončí chybou `RoleAssignmentUpdateNotPermitted`. Pomůže řádek `param pokus = '2'`
v `main.bicepparam`.

Nasazení `shared/rg-variant.bicep` potřebuje roli Owner s podmínkou na předplatném.
