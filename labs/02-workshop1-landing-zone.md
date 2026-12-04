# Workshop 1 – Landing Zone AcmeSoft a policy baseline

**Čas:** 80 minut (Den 1, 13:00). **Cena:** do 1 Kč. Azure Policy je pro zdroje v Azure zdarma, management groups také.
Jediný placený zdroj je testovací veřejná IP adresa (0,005 USD za hodinu ve West Europe, asi 0,10 Kč, Retail Prices API,
prosinec 2026), kterou hned smažete.

Kód k cvičení je ve složce [`landing-zone/`](../landing-zone/README.md). V textu píšeme příponu `s01`, vy dosaďte svou.
Příkazy berou příponu z proměnné `SUF` (viz Předpoklady).

## Výchozí stav

- Jste **Owner na své management group `AZ2-s01` s podmínkou**: smíte přidělovat všechny role kromě Owner,
  User Access Administrator a Role Based Access Control Administrator.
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

Na začátku (a po každém novém otevření Cloud Shellu) nastavte svou příponu a předplatné:

```bash
SUF=s01                    # vaše přípona
SUB="AZURE-TRAIN-01"       # vaše předplatné
az account set --subscription "$SUB" && az account show --query name -o tsv
```

Příkaz vypíše název vašeho předplatného. Jiný název znamená, že pracujete jinde, a dál nepokračujte.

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
| 25–45 | Část B: definice, iniciativa a přiřazení (Bicep z Cloud Shellu), kontrola v portálu |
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

**V portálu:**

1. Do vyhledávání napište **Management groups** a otevřete svou `AZ2-s01`.
2. Zvolte **+ Create**. Vyplňte **Management group ID** `az2-s01-platform` a **Management group display name**
   `az2-s01-platform`. Potvrďte **Submit**.
3. Stejně vytvořte `az2-s01-landingzones`, `az2-s01-sandbox` a `az2-s01-decommissioned` (všechny pod `AZ2-s01`).
4. Otevřete `az2-s01-landingzones` a v ní přes **+ Create** vytvořte `az2-s01-corp` a `az2-s01-online`.

**Nebo v Cloud Shellu (Bicep):**

```bash
cd ~/azure2-kurz/landing-zone
az deployment mg create --management-group-id AZ2-$SUF --location westeurope \
  --name ws1-hierarchy-$SUF --template-file 01-hierarchy.bicep --parameters suffix=$SUF
```

Nasazení končí stavem `"provisioningState": "Succeeded"` a ve výstupu `managementGroups` vypíše šest názvů.

**Nebo jednotlivými příkazy:**

```bash
az account management-group create --name az2-$SUF-platform --display-name az2-$SUF-platform --parent AZ2-$SUF
az account management-group create --name az2-$SUF-landingzones --display-name az2-$SUF-landingzones --parent AZ2-$SUF
az account management-group create --name az2-$SUF-corp --display-name az2-$SUF-corp --parent az2-$SUF-landingzones
az account management-group create --name az2-$SUF-online --display-name az2-$SUF-online --parent az2-$SUF-landingzones
az account management-group create --name az2-$SUF-sandbox --display-name az2-$SUF-sandbox --parent AZ2-$SUF
az account management-group create --name az2-$SUF-decommissioned --display-name az2-$SUF-decommissioned --parent AZ2-$SUF
```

### A3. Přesun předplatného do Corp

**V portálu:** Management groups > `az2-s01-corp` > **+ Add subscription** > vyberte `AZURE-TRAIN-01` > **Save**.

**V Cloud Shellu:**

```bash
az account management-group subscription add --name az2-$SUF-corp --subscription "$SUB"
az account management-group show --name az2-$SUF-corp --expand --query "children[].displayName" -o tsv
```

Druhý příkaz vypíše `AZURE-TRAIN-01`. Portál může novou polohu ukazovat se zpožděním, Resource Manager drží hierarchii v mezipaměti až 30 minut.
Rozhoduje výstup příkazu výše.

## Část B – definice, iniciativa a přiřazení (20 min)

Pravidla nasadíte jako kód (Policy as Code). Soubor `02-policies.bicep` vytvoří na `AZ2-s01` dvě vlastní definice
(`policies/*.json`), iniciativu **AcmeSoft baseline**, její přiřazení s managed identity a přiřazení zákazu veřejných IP
na `az2-s01-corp`.

1. Otevřete `main.bicepparam` (`code main.bicepparam` v Cloud Shellu) a přepište `suffix` na svou příponu.
   Jedním příkazem to udělá `sed -i "s/'s01'/'$SUF'/" main.bicepparam`.
2. Nasaďte (trvá asi minutu, `what-if` místo `create` jen ukáže, co vznikne):

   ```bash
   cd ~/azure2-kurz/landing-zone
   az deployment mg create --management-group-id AZ2-$SUF --location westeurope \
     --name ws1-policies-$SUF --template-file 02-policies.bicep --parameters main.bicepparam
   ```

3. Prohlédněte výsledek v portálu:
   - **Policy** > **Authoring** > **Definitions**, **Scope** = `AZ2-s01`, **Type** = Custom: vidíte dvě definice
     a iniciativu **AcmeSoft baseline**. Otevřete ji a projděte záložku **Policies** a **Parameters**.
   - **Policy** > **Authoring** > **Assignments**, **Scope** = `AZ2-s01`: vidíte **AcmeSoft baseline (az2-s01)**
     a **Corp – zákaz veřejných IP**. U baseline otevřete **Managed Identity** (System assigned).
   - **Management groups** > `AZ2-s01` > **Access control (IAM)** > **Role assignments**: identita přiřazení má
     role **Tag Contributor** a **Contributor**. Bez nich by Modify nemohl opravovat existující zdroje.

**Alternativa v portálu pro přiřazení:** Policy > Assignments > **Assign initiative** > **Scope** `AZ2-s01` >
**Initiative definition** AcmeSoft baseline > **Parameters** (Povolené regiony West Europe, North Europe) >
**Remediation**: zaškrtněte **Create a Managed Identity**, typ System assigned, **System assigned identity location**
West Europe > **Non-compliance messages** > **Review + create**.

Nové přiřazení začne platit asi za pět minut. Do té doby si v portálu projděte definici `acme-rg-costcenter-modify`
a najděte v ní `roleDefinitionIds`.

## Část C – testy (20 min)

### C1. Deny: veřejná IP v Corp

```bash
az group create --name rg-ws1-test-weu-$SUF --location westeurope \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=test Application=internal DataClass=internal
az network public-ip create --resource-group rg-ws1-test-weu-$SUF --name pip-test-$SUF --sku Standard --location westeurope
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
az policy state trigger-scan --resource-group rg-ws1-test-weu-$SUF --no-wait
az policy state trigger-scan --resource-group rg-ws1-old-weu-$SUF --no-wait
```

Skenování běží několik minut (bez `--no-wait` by příkaz na jeho konec čekal). Mezitím pokračujte částí D. Pak v portálu **Policy** > **Compliance** > **AcmeSoft baseline (az2-s01)**:

- `nsg-test-s01` je **Non-compliant** u pravidla `auditDiagnostics` (NSG nemá diagnostické nastavení);
- `rg-ws1-old-weu-s01` je **Non-compliant** u `rgCostCenter` (vznikla před přiřazením, Modify ji sám neopraví).

Totéž z příkazové řádky:

```bash
az policy state list --resource-group rg-ws1-old-weu-$SUF \
  --query "[].{policy:policyDefinitionReferenceId, state:complianceState}" -o table
```

## Část D – náprava a výjimka (10 min)

### D1. Úloha nápravy (remediation task)

**V portálu:** Policy > **Remediation** > záložka **Policies to remediate** > vyberte **AcmeSoft baseline (az2-s01)**
a pravidlo `rgCostCenter` > **Remediate** > zaškrtněte **Re-evaluate resource compliance before remediating** > **Remediate**.

**V Cloud Shellu:**

```bash
BASELINE=$(az policy assignment show --name acme-baseline \
  --scope /providers/Microsoft.Management/managementGroups/AZ2-$SUF --query id -o tsv)
az policy remediation create --name rem-costcenter-$SUF --policy-assignment "$BASELINE" \
  --definition-reference-id rgCostCenter --resource-discovery-mode ReEvaluateCompliance
az group show --name rg-ws1-old-weu-$SUF --query tags      # za pár minut CostCenter = CC-UNASSIGNED
```

### D2. Výjimka (exemption)

Tým potřebuje na týden veřejnou IP pro test. Místo vypnutí pravidla dostane časově omezenou výjimku jen na svou
resource group.

**V portálu:** Policy > **Compliance** > **Corp – zákaz veřejných IP** > **Create exemption** > **Exemption scope**
`rg-ws1-test-weu-s01` > **Exemption category** Waiver > **Expiration date** konec kurzu > **Review + create**.

**V Cloud Shellu:**

```bash
CORP=$(az policy assignment show --name corp-deny-pip \
  --scope /providers/Microsoft.Management/managementGroups/az2-$SUF-corp --query id -o tsv)
az policy exemption create --name ex-pip-ws1-$SUF --resource-group rg-ws1-test-weu-$SUF \
  --policy-assignment "$CORP" --exemption-category Waiver --expires-on 2026-12-08T16:00:00Z \
  --display-name "Dočasná výjimka pro test veřejné IP" --description "Workshop 1, schválil platformní tým"
az network public-ip create --resource-group rg-ws1-test-weu-$SUF --name pip-test-$SUF --sku Standard --location westeurope
az network public-ip delete --resource-group rg-ws1-test-weu-$SUF --name pip-test-$SUF
```

Tentokrát se IP vytvoří. V Compliance je pak vaše resource group ve stavu **Exempt**.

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
- **`AuthorizationFailed` při nasazení 02-policies.bicep.** Nasazujete na cizí nebo neexistující MG.
  Ověřte ID své skupiny: Management groups > `AZ2-s01` > Overview > ID.
- **`ManagementGroupNotFound` nebo `az2-s01-corp` was not found.** Skupina vznikla před chvílí a ještě se nepropsala.
  Počkejte dvě až tři minuty a nasaďte `02-policies.bicep` znovu, šablona jde spouštět opakovaně.
- **`RoleAssignmentUpdateNotPermitted` při opakovaném nasazení.** Někdo smazal přiřazení `acme-baseline`, ale role jeho
  staré identity zůstaly. Do `main.bicepparam` přidejte řádek `param pokus = '2'` a nasaďte znovu, role pro novou
  identitu pak dostanou nové názvy.
- **Nejde založit podskupina (`AuthorizationFailed`).** V tenantu je zapnuté Require write permissions for creating new
  management groups. Řekněte to lektorovi, vypíná se v nastavení kořenové skupiny.
- **Role assignment selže s chybou podmínky.** Smíte přidělit Tag Contributor a Contributor, ne Owner nebo User Access
  Administrator. Definice Modify proto používá Tag Contributor, nikdy ne Owner.
- **Modify neopravil starou resource group.** Správně, Modify mění jen vytvářené a měněné zdroje. Existující opraví
  úloha nápravy.
- **Compliance je prázdná nebo „Not started“.** Vyhodnocení běží asynchronně, spusťte `az policy state trigger-scan`
  a počkejte.
- **Management group nejde smazat.** Nejdřív z ní přesuňte předplatné a smažte podřízené skupiny.

## Varianta pro sdílené předplatné

Když lektor oznámí, že pracujete všichni v jednom `AZURE-TRAIN-01`, předplatné nepřesouváte (Část A3 vynechte,
hierarchii management groups si postavit můžete). Ve sdíleném předplatném přiřaďte iniciativu na svou resource group:

```bash
cd ~/azure2-kurz/landing-zone
az deployment sub create --location westeurope --name ws1-shared-$SUF \
  --template-file shared/rg-variant.bicep --parameters suffix=$SUF
```

Šablona uloží definice na předplatné s vaší příponou (`acme-baseline-s01`), založí `rg-ws1-test-weu-s01`
a přiřadí na ni iniciativu včetně zákazu veřejné IP. Nasazení na úrovni předplatného potřebuje roli Owner
s podmínkou na předplatném. Když skončí chybou `AuthorizationFailed`, řekněte si lektorovi o přiřazení role.

Testy C1, C2 (s `--resource-group` místo nové resource group, například
`az storage account create … --location eastus`), C4 a C5 dělejte jen v této resource group (v C5 jen první
`trigger-scan`). Test C3 (Modify na resource group) a D1 ve sdílené variantě vynechte, protože přiřazení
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
az policy assignment update --name corp-deny-pip \
  --scope /providers/Microsoft.Management/managementGroups/az2-$SUF-corp --enforcement-mode DoNotEnforce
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
5. management groups od nejnižší úrovně.

Skript maže jen objekty vyjmenované podle přesného názvu s vaší příponou. Skupiny `AZ2` a `AZ2-s01` ani pojistku lektora
nemaže. Předplatné po kurzu ruší lektor. Když smazání skupiny napoprvé nevyjde, spusťte skript znovu za 30 minut,
tak dlouho může Azure držet starou podobu hierarchie v mezipaměti.

## Řešení

Celé řešení postaví jedním během skript. Na nic se neptá, jde pustit opakovaně a trvá asi 15 minut, protože čeká, až pravidla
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
