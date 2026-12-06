# Workshop 1 – Landing Zone AcmeSoft a policy baseline

**Čas:** 80 minut (Den 1, 13:00). **Cena:** do 1 Kč. Azure Policy je pro zdroje v Azure zdarma, management groups také.
Jediný placený zdroj je testovací veřejná IP adresa (0,005 USD za hodinu ve West Europe, asi 0,10 Kč, Retail Prices API,
prosinec 2026), kterou hned smažete.

Celé cvičení stavíte příkazy `az` v Cloud Shellu (Bash). Portál otevíráte jen pro kontrolu, jaký efekt příkaz měl.
Definice pravidel v JSON jsou ve složce [`landing-zone/`](../landing-zone/README.md), tamtéž je stejná pravidla
v Terraformu pro variantu Policy as Code. V textu píšeme příponu `s01`, vy dosaďte svou. Příkazy berou názvy
z proměnných nahoře (viz Předpoklady).

## Výchozí stav

- Jste **Owner na své management group `AZ2-s01` s podmínkou**: smíte přidělovat všechny role kromě Owner,
  User Access Administrator a Role Based Access Control Administrator.
- Na svém předplatném máte navíc roli **AZ2 přesun předplatného** (viz krok A3).
- Vaše předplatné `AZURE-TRAIN-01` leží přímo pod `AZ2-s01`.
- Nad vámi visí pravidla, která nezměníte, na `AZ2` pojistka lektora (zakázané drahé typy zdrojů,
  povolené regiony West Europe a North Europe).
- V Cloud Shellu máte naklonované repo kurzu (`labs/00-priprava.md`).

## Předpoklady

| Co | Proč | Jak ověřit |
|---|---|---|
| role **Owner** (s podmínkou) na `AZ2-s01` | zakládání skupin, přiřazení politik, přesun předplatného | `labs/00-priprava.md`, oddíl Řešení |
| předplatné leží pod vaší `AZ2-s01` | Owner ho dědí a smí ho přesunout jen do skupiny, kde je také Owner | Management groups > `AZ2-s01` |
| resource providery `Microsoft.PolicyInsights`, `Microsoft.Network` | Compliance, testovací NSG a IP | registruje lektor předem |
| v tenantu je vypnuté **Require write permissions for creating new management groups** | jinak podskupiny založí jen správce kořene | ověřuje lektor předem |
| region **West Europe**, žádná kvóta | cvičení nevytváří virtuální počítače | – |
| Cloud Shell (Bash) s naklonovaným repem | příkazy čtou JSON ze složky `landing-zone` | `ls ~/azure2-kurz/landing-zone/policies` |

Na začátku načtěte společné proměnné (po každém otevření Cloud Shellu znovu):

```bash
source ~/azure2-kurz/labs/promenne.sh s01      # vaše přípona
```

Skript nastaví a vypíše `SUF`, `SUB` (vaše `AZURE-TRAIN-01`), `SUB_ID`, `LOC=westeurope`, `ROOT=AZ2-s01` (vaše skupina,
ve cvičení v roli „acmesoft“), `MG` (začátek ID management groups) a `LZ` (složka s JSON pravidel) a přepne `az` na vaše
předplatné. Když vypíše `POZOR: předplatné … nevidíte`, pracujete jinde, a dál nepokračujte.

## Cíl

AcmeSoft chce, aby firemní pravidla platila automaticky pro každé předplatné, které se objeví v jeho hierarchii.
Vaše `AZ2-s01` v tomto cvičení hraje roli firemní skupiny `acmesoft`. Na konci:

1. pod `AZ2-s01` stojí hierarchie `az2-s01-platform`, `az2-s01-landingzones` (pod ní `az2-s01-corp` a `az2-s01-online`),
   `az2-s01-sandbox` a `az2-s01-decommissioned`;
2. vaše předplatné je v `az2-s01-corp`;
3. na `AZ2-s01` je přiřazená iniciativa **AcmeSoft baseline** (povolené regiony, tag `CostCenter` na resource groups
   efektem Modify, dědění tagu `CostCenter` z resource group, audit diagnostického nastavení);
4. na `az2-s01-corp` je přiřazený **zákaz veřejných IP** (vlastní definice, efekt Deny);
5. ověříte, že Deny blokuje, Modify doplňuje tag, compliance ukazuje stav a výjimka funguje.

## Časový plán

| Minuty | Co děláte |
|---|---|
| 0–10 | Ve dvojici na papír: hierarchie a které pravidlo patří na kterou úroveň |
| 10–25 | Část A: management groups a přesun předplatného |
| 25–45 | Část B: definice, iniciativa a přiřazení příkazy az, kontrola v portálu |
| 45–65 | Část C: testy Deny, Modify, dědění tagu a compliance |
| 65–75 | Část D: úloha nápravy (remediation) a výjimka (exemption) |
| 75–80 | Úklid a krátká diskuse |

## Část 0 – návrh na papír (10 min)

Ve dvojici (online účastník s lektorem v chatu) rozhodněte, na kterou úroveň hierarchie patří každý požadavek AcmeSoft
a jaký efekt Azure Policy zvolíte. Úrovně jsou `acmesoft` (celá firma), `platform`, `landingzones`, `corp`, `online`, `sandbox`.

1. Data regulovaného zákazníka nesmí opustit EU.
2. Každá resource group má nákladové středisko, nasazení kvůli němu ale nesmí padat.
3. ERP a datové služby nemají veřejné IP adresy, e-shop je mít smí.
4. Vedení chce vědět, které Key Vaulty neposílají logy.
5. Tým Data potřebuje na týden veřejnou IP pro test dodavatele.

Odpovědi jsou v oddílu Řešení.

## Část A – management groups a přesun předplatného (15 min)

### A1. Resource group „z doby před pravidly“

Ještě před přiřazením politik si založte resource group bez tagů. Později na ní vyzkoušíte nápravu existujících zdrojů.

```bash
az group create --name rg-ws1-old-weu-$SUF --location westeurope
```

### A2. Hierarchie management groups

```bash
for g in platform landingzones sandbox decommissioned; do
  az account management-group create --name az2-$SUF-$g --display-name az2-$SUF-$g --parent $ROOT
done
for g in corp online; do
  az account management-group create --name az2-$SUF-$g --display-name az2-$SUF-$g --parent az2-$SUF-landingzones
done
az account management-group show --name $ROOT --expand --recurse \
  --query "children[].{skupina:name, deti:join(', ', children[].name || \`[]\`)}" -o table
```

Poslední příkaz vypíše čtyři skupiny pod `AZ2-s01` a u `az2-s01-landingzones` děti `az2-s01-corp, az2-s01-online`.
Pátý řádek s dlouhým ID je vaše předplatné, které zatím leží přímo pod `AZ2-s01`. Založení jedné skupiny trvá i minutu.
Když druhá smyčka skončí chybou, že nadřazená skupina neexistuje, počkejte minutu a pusťte ji znovu.

Předplatné, které do skupiny později zařadíte, dědí politiky a role **celé cesty nad sebou** až ke kořeni, i když má jen
jednu přímou nadřazenou skupinu. Pro `AZURE-TRAIN-01` v `az2-s01-corp` to bude `az2-s01-corp`, `az2-s01-landingzones`,
`AZ2-s01`, `AZ2` (pojistka lektora) a výš.

V portálu uvidíte: **Management groups** > `AZ2-s01` ukazuje stejný strom.

### A3. Přesun předplatného do Corp

```bash
az account management-group subscription add --name az2-$SUF-corp --subscription "$SUB"
az account management-group show --name az2-$SUF-corp --expand --query "children[].displayName" -o tsv
```

Druhý příkaz vypíše `AZURE-TRAIN-01`. V portálu uvidíte předplatné pod `az2-s01-corp`, portál ale může novou polohu ukazovat se zpožděním, Resource Manager drží hierarchii v mezipaměti až 30 minut.
Rozhoduje výstup příkazu výše.

Proč máte na předplatném roli **AZ2 přesun předplatného**: Azure pro přesun předplatného mezi management groups vyžaduje
na předplatném zápis a mazání přiřazení rolí (`Microsoft.Authorization/roleAssignments/write` a `delete`) **bez
podmínky**. Owner s podmínkou mu nestačí a přesun skončí chybou `Permission to write and delete on resources of type
'Microsoft.Authorization/roleAssignments' is required on the subscription or its ancestors`. Lektor proto přidal
vlastní roli jen s těmito dvěma akcemi a jen na vaše předplatné. Ve firmě takový přesun dělá platformní tým s rolí
Owner nebo User Access Administrator bez podmínky.

## Část B – definice, iniciativa a přiřazení (20 min)

Všechno ukládáte na `AZ2-s01`, aby to platilo pro celou vaši hierarchii. Pravidla samotná jsou v JSON ve složce
`landing-zone/policies` (Policy as Code), příkazy je jen nahrají.

### B1. Dvě vlastní definice

```bash
cd $LZ
cat policies/acme-rg-costcenter-modify.rules.json            # Modify a roleDefinitionIds (Tag Contributor)
az policy definition create --name acme-rg-costcenter-modify --management-group $ROOT --mode All \
  --display-name "AcmeSoft: tag CostCenter na resource group (Modify)" \
  --rules policies/acme-rg-costcenter-modify.rules.json --params policies/acme-rg-costcenter-modify.params.json
az policy definition create --name acme-deny-public-ip --management-group $ROOT --mode Indexed \
  --display-name "AcmeSoft: zákaz veřejných IP adres (Corp)" \
  --rules policies/acme-deny-public-ip.rules.json --params policies/acme-deny-public-ip.params.json
```

### B2. Iniciativa AcmeSoft baseline

Soubor `landing-zone/az/baseline-definitions.json` vyjmenuje pět pravidel (tabulka v oddílu Řešení). Místo vaší
přípony v něm stojí `{SUF}`, `sed` ji dosadí:

```bash
az policy set-definition create --name acme-baseline --management-group $ROOT --display-name "AcmeSoft baseline" \
  --params az/baseline-params.json \
  --definitions "$(sed "s/{SUF}/$SUF/g" az/baseline-definitions.json)"
az policy set-definition show --name acme-baseline --management-group $ROOT --query "length(policyDefinitions)"
```

Poslední příkaz vypíše `5`. Chyba `AuthorizationFailed` znamená jinou příponu (viz Pasti).

### B3. Přiřazení s managed identity a role

```bash
az policy assignment create --name acme-baseline --display-name "AcmeSoft baseline (az2-$SUF)" \
  --scope $MG/$ROOT --policy-set-definition $MG/$ROOT/providers/Microsoft.Authorization/policySetDefinitions/acme-baseline \
  -p '{"allowedLocations":{"value":["westeurope","northeurope"]}}' \
  --mi-system-assigned --location $LOC --identity-scope $MG/$ROOT --role "Tag Contributor"
MI=$(az policy assignment show --name acme-baseline --scope $MG/$ROOT --query identity.principalId -o tsv)
az role assignment create --assignee-object-id $MI --assignee-principal-type ServicePrincipal \
  --role Contributor --scope $MG/$ROOT
```

`--mi-system-assigned` založí identitu přiřazení, `--identity-scope` a `--role` jí rovnou dají roli Tag Contributor
(jednu roli). Druhou roli Contributor (pro `inheritCostCenter` na zdrojích) přidá `az role assignment create`. Bez rolí
by Modify nemohl opravovat existující zdroje.

### B4. Zákaz veřejných IP na Corp

```bash
az policy assignment create --name corp-deny-pip --display-name "Corp – zákaz veřejných IP" --scope $MG/az2-$SUF-corp \
  --policy $MG/$ROOT/providers/Microsoft.Authorization/policyDefinitions/acme-deny-public-ip
az policy assignment non-compliance-message create --name corp-deny-pip --scope $MG/az2-$SUF-corp \
  --message "V Corp landing zone nejsou veřejné IP adresy povolené. Použijte Private Endpoint nebo publikaci přes hub. Výjimku schvaluje platformní tým."
az policy assignment list --scope $MG/$ROOT --query "[].{nazev:name, rezim:enforcementMode}" -o table
```

Poslední příkaz vypíše `acme-baseline` v režimu `Default`. Přiřazení na Corp leží o patro níž a uvidíte ho
s `--scope $MG/az2-$SUF-corp`.

V portálu uvidíte:

- **Policy** > **Definitions**, **Scope** `AZ2-s01`, **Type** Custom: dvě definice a iniciativu **AcmeSoft baseline**;
- **Policy** > **Assignments**: **AcmeSoft baseline (az2-s01)** se záložkou **Managed Identity** a **Corp – zákaz veřejných IP**;
- **Management groups** > `AZ2-s01` > **Access control (IAM)** > **Role assignments**: identita přiřazení s rolemi
  **Tag Contributor** a **Contributor**.

Nové přiřazení začne platit asi za pět minut. Do té doby si projděte výstup `cat` z kroku B1 a najděte v něm
`roleDefinitionIds`.

### Varianta Policy as Code (Terraform)

Stejné definice, iniciativu, přiřazení a role zakládá Terraform ve složce `landing-zone/pravidla` ze stejných
souborů JSON. V Cloud Shellu ho pustíte místo kroků B1 až B4 (ne po nich, objekty se stejným názvem by odmítl):

```bash
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)   # azurerm chce předplatné
cd $LZ/pravidla && terraform init
terraform plan -var suffix=$SUF -out ws1.tfplan     # 7 zdrojů k vytvoření, nic nemění
terraform apply ws1.tfplan
```

## Část C – testy (20 min)

### C1. Deny: veřejná IP v Corp

```bash
az group create --name rg-ws1-test-weu-$SUF --location $LOC \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=test Application=internal DataClass=internal
az network public-ip create --resource-group rg-ws1-test-weu-$SUF --name pip-test-$SUF --sku Standard --location $LOC
```

Očekávaný výsledek je chyba `RequestDisallowedByPolicy` s vaší zprávou „V Corp landing zone nejsou veřejné IP adresy
povolené…“ a názvem přiřazení `corp-deny-pip`.

### C2. Deny: region mimo EU

```bash
az group create --name rg-ws1-us-$SUF --location eastus
```

Chyba `RequestDisallowedByPolicy`. V detailu chyby najdete přiřazení, která zdroj zablokovala: vaše **AcmeSoft
baseline**, případně i pojistku lektora na `AZ2`. Pravidla se sčítají a platí to nejpřísnější.

### C3. Modify: resource group bez tagu

```bash
az group create --name rg-ws1-notag-weu-$SUF --location westeurope
az group show --name rg-ws1-notag-weu-$SUF --query tags
```

Výstup obsahuje `"CostCenter": "CC-UNASSIGNED"`, i když jste žádný tag nezadali.

### C4. Dědění tagu z resource group

```bash
az network nsg create --resource-group rg-ws1-test-weu-$SUF --name nsg-test-$SUF --location westeurope
az network nsg show --resource-group rg-ws1-test-weu-$SUF --name nsg-test-$SUF --query tags
```

Výstup obsahuje `"CostCenter": "CC-PLATFORM"` zděděný z resource group.

### C5. Compliance

```bash
az policy state trigger-scan --no-wait
```

Příkaz přepočítá celé předplatné, trvá to asi 8 minut (bez `--no-wait` by na konec čekal). Sken jen jedné resource group
(`--resource-group`) nestačí: vyhodnotí zdroje v ní, ale ne skupinu samotnou, ta patří předplatnému. Mezitím
pokračujte částí D. Pak:

```bash
az policy state list --resource-group rg-ws1-old-weu-$SUF \
  --query "[].{policy:policyDefinitionReferenceId, state:complianceState}" -o table
az policy state list --filter "complianceState eq 'NonCompliant' and policyAssignmentName eq 'acme-baseline'" \
  --query "[].{zdroj:resourceId, policy:policyDefinitionReferenceId}" -o table
```

- `rg-ws1-old-weu-s01` je **NonCompliant** u `rgCostCenter` (vznikla před přiřazením, Modify ji sám neopraví);
- `nsg-test-s01` je **NonCompliant** u pravidla `auditDiagnostics` (NSG nemá diagnostické nastavení);
- skutečné nálezy na zdrojích, které tu byly před pravidly: `rg-acmesoft-dev-weu-s01` (AcmeSoft z kurzu AZURE1)
  nemá `CostCenter` a její Key Vault neposílá logy (`auditDiagnostics`). Podobně `NetworkWatcherRG`, kterou Azure
  zakládá sám.

V portálu uvidíte totéž v **Policy** > **Compliance** > **AcmeSoft baseline (az2-s01)**.

## Část D – náprava a výjimka (10 min)

### D1. Úloha nápravy (remediation task)

```bash
BASELINE=$(az policy assignment show --name acme-baseline --scope $MG/$ROOT --query id -o tsv)
az policy remediation create --name rem-costcenter-$SUF --policy-assignment "$BASELINE" \
  --definition-reference-id rgCostCenter --resource-discovery-mode ReEvaluateCompliance
az policy remediation show --name rem-costcenter-$SUF --query provisioningState -o tsv
az group show --name rg-ws1-old-weu-$SUF --query tags      # za 15 až 20 minut CostCenter = CC-UNASSIGNED
```

`ReEvaluateCompliance` nechá před nápravou zdroje znovu vyhodnotit, nemusíte čekat na sken. Trvá to ale 15 až 20 minut
(zkouška 5. 12. 2026: 17 minut), stav úlohy přejde z `Accepted` přes `Evaluating` a `Running` na `Succeeded`.
Pokračujte výjimkou D2 a tag zkontrolujte na konci workshopu. Úloha opraví všechny resource groups předplatného
bez tagu, tedy i `rg-acmesoft-dev-weu-s01` z AZURE1. V portálu uvidíte úlohu v **Policy** > **Remediation** >
**Remediation tasks**.

### D2. Výjimka (exemption)

Tým potřebuje na týden veřejnou IP pro test. Místo vypnutí pravidla dostane časově omezenou výjimku jen na svou
resource group.

```bash
CORP=$(az policy assignment show --name corp-deny-pip --scope $MG/az2-$SUF-corp --query id -o tsv)
az policy exemption create --name ex-pip-ws1-$SUF --resource-group rg-ws1-test-weu-$SUF \
  --policy-assignment "$CORP" --exemption-category Waiver --expires-on 2026-12-08T16:00:00Z \
  --display-name "Dočasná výjimka pro test veřejné IP" --description "Workshop 1, schválil platformní tým"
az network public-ip create --resource-group rg-ws1-test-weu-$SUF --name pip-test-$SUF --sku Standard --location $LOC
az network public-ip delete --resource-group rg-ws1-test-weu-$SUF --name pip-test-$SUF
```

Tentokrát se IP vytvoří. V portálu uvidíte výjimku v **Policy** > **Exemptions** a v Compliance stav **Exempt**.

## Hotovo, když

Všechny body zkontroluje skript, který jen čte a u každého bodu vypíše OK nebo CHYBA s radou:

```bash
cd ~/azure2-kurz
bash labs/02-workshop1-landing-zone/overeni.sh $SUF
```

Veřejnou IP při tom nezakládá. Zeptá se Azure Policy, jestli by ji povolila (volání `checkPolicyRestrictions`).

- `az account management-group show --name az2-s01-landingzones --expand` ukazuje děti `az2-s01-corp`
  a `az2-s01-online` a předplatné je pod `az2-s01-corp`;
- veřejná IP v `rg-ws1-test-weu-s01` bez výjimky skončí chybou `RequestDisallowedByPolicy`, s výjimkou projde;
- `az group show --name rg-ws1-notag-weu-s01 --query tags` vrátí `CostCenter: CC-UNASSIGNED`;
- NSG zdědil `CostCenter: CC-PLATFORM`;
- v Policy > Compliance vidíte stav obou přiřazení a `rg-ws1-old-weu-s01` je po nápravě Compliant.

## Pasti

- **Test projde, i když by neměl.** Přiřazení ještě neplatí (asi pět minut) nebo předplatné ještě není v Corp.
  Ověřte Assignments a výstup `az account management-group show`.
- **`AuthorizationFailed` u příkazů s `--management-group $ROOT` nebo `--scope $MG/$ROOT`.** Máte jinou příponu, nebo
  vaše skupina nemá ID `AZ2-s01`. Ověřte `echo $ROOT` a `az account management-group list --query "[].name" -o tsv`.
- **Proměnné jsou prázdné.** Cloud Shell po odpojení zapomene `SUF`, `ROOT`, `MG` a `LZ`. Načtěte znovu
  `source ~/azure2-kurz/labs/promenne.sh s01`.
- **`The policy definition … could not be found` u `set-definition create` nebo `assignment create`.** Definice vznikla
  před chvílí, nebo `sed` nedosadil příponu (`echo $SUF`). Počkejte minutu a příkaz zopakujte.
- **`PrincipalNotFound` u `az role assignment create`.** Identita přiřazení vznikla před pár sekundami a Entra ID ji ještě
  nezná. Počkejte půl minuty a příkaz zopakujte.
- **`… already exists` nebo přepsaný objekt.** `az policy … create` se stejným názvem objekt přepíše, `terraform apply`
  ho odmítne. Variantu Terraform proto pouštějte jen na čisté `AZ2-s01` (po `uklid.sh`).
- **Nejde založit podskupina (`AuthorizationFailed`).** V tenantu je zapnuté Require write permissions for creating new
  management groups. Řekněte to lektorovi, vypíná se v nastavení kořenové skupiny.
- **Role assignment selže s chybou podmínky.** Smíte přidělit Tag Contributor a Contributor, Owner ani User Access
  Administrator ne. Definice Modify proto používá Tag Contributor.
- **Modify neopravil starou resource group.** Správně, Modify mění jen vytvářené a měněné zdroje. Existující opraví
  úloha nápravy.
- **Compliance je prázdná nebo „Not started“.** Vyhodnocení běží asynchronně, spusťte `az policy state trigger-scan`
  a počkejte.
- **Management group nejde smazat.** Nejdřív z ní přesuňte předplatné a smažte podřízené skupiny.

## Varianta pro sdílené předplatné

Když lektor oznámí, že pracujete všichni v jednom `AZURE-TRAIN-01`, předplatné nepřesouváte (Část A3 vynechte,
hierarchii management groups si postavit můžete). Ve sdíleném předplatném přiřaďte iniciativu na svou resource group:

```bash
RG=rg-ws1-test-weu-$SUF; SUB_ID=$(az account show --query id -o tsv)
az group create --name $RG --location $LOC \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=test Application=internal DataClass=internal
for d in acme-rg-costcenter-modify:All acme-deny-public-ip:Indexed; do
  az policy definition create --name ${d%%:*}-$SUF --mode ${d##*:} --display-name "${d%%:*} ($SUF)" \
    --rules $LZ/policies/${d%%:*}.rules.json --params $LZ/policies/${d%%:*}.params.json
done
az policy set-definition create --name acme-baseline-$SUF --display-name "AcmeSoft baseline ($SUF, sdílené předplatné)" \
  --params $LZ/az/baseline-params.json \
  --definitions "$(sed "s/{SUF}/$SUF/g; s/{SUB}/$SUB_ID/g" $LZ/az/sdilene-definitions.json)"
az policy assignment create --name acme-baseline-$SUF --resource-group $RG \
  --policy-set-definition /subscriptions/$SUB_ID/providers/Microsoft.Authorization/policySetDefinitions/acme-baseline-$SUF \
  -p '{"allowedLocations":{"value":["westeurope","northeurope"]}}' \
  --mi-system-assigned --location $LOC --identity-scope /subscriptions/$SUB_ID/resourceGroups/$RG --role "Tag Contributor"
MI=$(az policy assignment show --name acme-baseline-$SUF --resource-group $RG --query identity.principalId -o tsv)
az role assignment create --assignee-object-id $MI --assignee-principal-type ServicePrincipal \
  --role Contributor --scope /subscriptions/$SUB_ID/resourceGroups/$RG
```

Příkazy uloží definice a iniciativu na předplatné s vaší příponou (`acme-baseline-s01`), založí `rg-ws1-test-weu-s01`
a přiřadí na ni iniciativu včetně zákazu veřejné IP (`sdilene-definitions.json` má navíc pravidlo `denyPublicIp`). Definice na předplatném a role pro identitu potřebují roli Owner
s podmínkou na předplatném. Když příkaz skončí chybou `AuthorizationFailed`, řekněte si lektorovi o přiřazení role.

Testy C1, C2 (s `--resource-group` místo nové resource group, například
`az storage account create … --location eastus`), C4 a C5 dělejte jen v této resource group (v C5 stačí
`az policy state trigger-scan --resource-group rg-ws1-test-weu-$SUF --no-wait` a druhý výpis s
`--resource-group rg-ws1-test-weu-$SUF`). Test C3 (Modify na resource group) a D1 ve sdílené variantě vynechte, protože přiřazení
na resource group nehlídá vznik nových resource groups. Výjimka D2 míří na pravidlo `denyPublicIp` uvnitř vašeho
přiřazení:

```bash
ASG=$(az policy assignment show --name acme-baseline-$SUF --resource-group rg-ws1-test-weu-$SUF --query id -o tsv)
az policy exemption create --name ex-pip-ws1-$SUF --resource-group rg-ws1-test-weu-$SUF \
  --policy-assignment "$ASG" --policy-definition-reference-ids denyPublicIp \
  --exemption-category Waiver --expires-on 2026-12-08T16:00:00Z
az network public-ip create --resource-group rg-ws1-test-weu-$SUF --name pip-test-$SUF --sku Standard --location westeurope
az network public-ip delete --resource-group rg-ws1-test-weu-$SUF --name pip-test-$SUF
```

Skripty `overeni.sh` a `uklid.sh` sdílenou variantu poznají samy. Úklid smaže přiřazení, vaši resource group a definice
s vaší příponou, cizích se nedotkne.

## Úklid

**Po workshopu** smažte jen testovací resource groups. Hierarchii a přiřazení **nechte** do konce kurzu, další cvičení na
ně navazují. Skript bez `--provest` nejdřív vypíše, co by smazal:

```bash
cd ~/azure2-kurz
bash labs/02-workshop1-landing-zone/uklid.sh $SUF --jen-testy
bash labs/02-workshop1-landing-zone/uklid.sh $SUF --jen-testy --provest
```

Zákaz veřejných IP v Corp by blokoval NAT Gateway nebo veřejnou IP v pozdějších cvičeních. Pokud ji budete potřebovat,
přepněte přiřazení na pouhé vyhodnocování:

```bash
az policy assignment update --name corp-deny-pip --scope $MG/az2-$SUF-corp --enforcement-mode DoNotEnforce
```

**Po kurzu** uklidí tentýž skript i pravidla a hierarchii. Nejdřív bez `--provest` a seznam si přečtěte:

```bash
bash labs/02-workshop1-landing-zone/uklid.sh $SUF
bash labs/02-workshop1-landing-zone/uklid.sh $SUF --provest
```

Na pořadí záleží a skript ho drží:

1. výjimka, testovací resource groups a záznam nápravy;
2. předplatné se vrátí z `az2-s01-corp` do `AZ2-s01`. Když přesun selže, skript skončí a hierarchii nechá být;
3. role managed identity, teprve potom přiřazení politik (opačně by po smazané identitě zůstaly osiřelé role);
4. iniciativa, potom definice;
5. management groups od nejnižší úrovně;
6. místní stav Terraformu ve složkách `hierarchie` a `pravidla` (jen po variantě Policy as Code), jen když vše
   předtím prošlo bez chyby.

Skript maže příkazy `az` podle názvů, takže uklidí objekty z kroků az, z Terraformu i naklikané v portálu.
`terraform destroy` by předplatné z Corp nevrátil a skupinu, ve které předplatné leží, Azure smazat odmítne.

Skript maže jen objekty vyjmenované podle přesného názvu s vaší příponou. Skupiny `AZ2` a `AZ2-s01` ani pojistku lektora
nemaže. Předplatné po kurzu ruší lektor. Když smazání skupiny napoprvé nevyjde, spusťte skript znovu za 30 minut,
tak dlouho může Azure držet starou podobu hierarchie v mezipaměti.

## Řešení

Celé řešení postaví jedním během skript se stejnými příkazy az jako části A až D (hierarchie, přesun předplatného, definice, iniciativa, přiřazení, testy, náprava a výjimka). Na nic se neptá, jde pustit opakovaně a trvá asi 15 minut, protože čeká, až pravidla
začnou platit. Na konci řekne, kdy má smysl `overeni.sh`:

```bash
cd ~/azure2-kurz
bash labs/02-workshop1-landing-zone/nasad.sh $SUF --sub "$SUB"
```

Skript přesune jen předplatné, které už leží pod vaší `AZ2-s01`. Ve sdíleném předplatném před příkaz napište `LAB_SDILENE=1`.

### Návrh na papír

| Požadavek | Úroveň | Efekt | Proč |
|---|---|---|---|
| 1 data v EU | `acmesoft` | Deny | platí pro každé předplatné, i založené zítra, a omyl nejde vzít zpět |
| 2 nákladové středisko | `acmesoft` | Modify | chybějící tag se doplní a nasazení projde |
| 3 veřejné IP | `corp` | Deny | Online je potřebuje, proto o úroveň níž než `landingzones` |
| 4 logy Key Vaultu | `acmesoft` | AuditIfNotExists | vedení chce přehled, nic se nemá blokovat |
| 5 týdenní test | resource group týmu | výjimka Waiver s datem | pravidlo dál platí pro ostatní a výjimka sama vyprší |

### Hierarchie

```
AZ2-s01                         (v roli acmesoft: AcmeSoft baseline)
├── az2-s01-platform
├── az2-s01-landingzones
│   ├── az2-s01-corp            (zákaz veřejných IP) → AZURE-TRAIN-01
│   └── az2-s01-online
├── az2-s01-sandbox
└── az2-s01-decommissioned
```

Proč takto? Firemní pravidla (regiony, tagy, audit) patří co nejvýš, aby platila pro každé nové předplatné.
Pravidla jen pro část firmy (zákaz veřejných IP pro interní aplikace) patří na tu větev, které se týkají. Online
landing zone veřejné IP potřebuje (e-shop za Front Door), proto pravidlo na `az2-s01-landingzones` nedáváme.

### Iniciativa AcmeSoft baseline

| Reference ID | Definice | Efekt | Proč |
|---|---|---|---|
| `allowedLocations` | Allowed locations (vestavěná) | Deny | data jen v EU (West a North Europe) |
| `allowedLocationsRg` | Allowed locations for resource groups (vestavěná) | Deny | i metadata resource group zůstanou v EU |
| `rgCostCenter` | `acme-rg-costcenter-modify` (vlastní) | Modify | žádná resource group bez nákladového střediska |
| `inheritCostCenter` | Inherit a tag from the resource group if missing (vestavěná) | Modify | showback po týmech i na úrovni zdrojů |
| `auditDiagnostics` | Audit diagnostic setting for selected resource types (vestavěná) | AuditIfNotExists | přehled, co neposílá logy |

Samostatně na `az2-s01-corp`: `acme-deny-public-ip` (vlastní), efekt Deny.

### Očekávané výstupy

- C1: `(RequestDisallowedByPolicy) Resource 'pip-test-s01' was disallowed by policy.` V detailu
  `policyAssignmentName: corp-deny-pip` a vaše zpráva z `nonComplianceMessages`.
- C2: `RequestDisallowedByPolicy` pro `rg-ws1-us-s01`, v detailu přiřazení `acme-baseline` (případně i pojistka lektora).
- C3: `{ "CostCenter": "CC-UNASSIGNED" }`.
- C4: `{ "CostCenter": "CC-PLATFORM" }`.
- C5: NSG Non-compliant u `auditDiagnostics`, stará resource group Non-compliant u `rgCostCenter`.
- D1: úloha nápravy ve stavu Succeeded, stará resource group má tag a je Compliant.
- D2: veřejná IP se vytvoří, Compliance ukazuje stav Exempt, kategorie Waiver.

### Časté chyby

- Přiřazení baseline jen na `az2-s01-corp`. Sandbox a online pak firemní pravidla nemají.
- Modify s rolí Owner v `roleDefinitionIds`. Identitu přiřazení pak nejde vytvořit (podmínka delegace) a je to
  zbytečně silné oprávnění.
- Zákaz veřejných IP na `az2-s01-landingzones` zablokuje i e-shop v Online.
- Výjimka bez data vypršení. Z dočasné výjimky se stane trvalá díra.
