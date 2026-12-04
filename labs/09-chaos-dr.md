# Mini-lab 9 – Chaos Studio a výpočet RTO a RPO

**Čas:** 30 minut (Den 2, kapitola DR, BCP a odolnost).
**Cena:** asi 1 USD, tedy řádově 21 Kč (orientační kurz 21 Kč za dolar). VNet a NSG se neplatí. Chaos Studio účtuje
0,10 USD za akční minutu (Azure Retail Prices API, West Europe, prosinec 2026) a porucha běží 10 minut.

Kód k cvičení je ve složce [`dr/`](../dr/README.md). Ve všech názvech nahraďte `s01` svou příponou.

## Výchozí stav

- Jste Owner svého předplatného `AZURE-TRAIN-XX` (přes podmíněnou roli na `AZ2-s01`) a máte otevřený Cloud Shell
  s naklonovaným repem kurzu (`labs/00-priprava.md`).
- Ve sdíleném předplatném pracujte jen ve své resource group `rg-chaos-s01`.
- Lab je na předchozích cvičeních nezávislý a nepotřebuje žádnou VM.

## Předpoklady

| Co | Jak to ověřit v Cloud Shellu |
|---|---|
| role **Owner** na předplatném nebo na `rg-chaos-s01`, protože lab přiřazuje roli identitě experimentu | `az role assignment list --assignee $(az ad signed-in-user show --query id -o tsv) --all --include-groups -o table` |
| zaregistrovaný provider `Microsoft.Chaos` | `az provider show -n Microsoft.Chaos --query registrationState -o tsv` vrátí `Registered` |
| region **West Europe** | klasické experimenty jdou založit ve West Europe, v North Europe ne |
| kvóty | žádné, lab nezakládá výpočetní zdroje |

Nezaregistrovaný provider zapnete příkazem `az provider register -n Microsoft.Chaos`, trvá to několik minut.

## Cíl

AcmeSoft chce ověřit hypotézu, jak se aplikace zachová, když přestane fungovat DNS. Postavíte levný cíl (VNet s NSG),
povolíte na něm Chaos Studio a spustíte **experiment**, který na 10 minut přidá do NSG pravidlo blokující výchozí DNS
Azure. Doložíte poruchu i automatický návrat. Během běhu papírově spočítáte, zda e-shop po výpadku West Europe stihne
RTO 1 h a RPO 5 min.

**Proč klasický experiment.** Chaos Studio má dva modely a oba jsou dostupné. Novější **Workspaces** nabízí hotové
scénáře a reporty, jde ale založit jen v několika regionech. **Experiments (classic)** Microsoft už jen udržuje, jde je
však dál zakládat, fungují ve West Europe a je na nich dobře vidět, z čeho se porucha skládá. Workspaces si můžete
vyzkoušet v části C.

## Časový plán

| Minuty | Co děláte |
|---|---|
| 0–5 | Kroky 1 a 2: cíl z Cloud Shellu a povolení Chaos Studia na NSG |
| 5–13 | Kroky 3 a 4: experiment, porucha a role identity |
| 13–15 | Krok 5: hypotéza a start |
| 15–25 | Krok 6: pozorování NSG a mezitím část B, papírový výpočet |
| 25–30 | Krok 7: výsledek běhu, kontrola skriptem a úklid |

## Část A – Chaos Studio

### Krok 1. Levný cíl

V Cloud Shellu (Bash):

```bash
az account set --subscription "AZURE-TRAIN-01"      # vaše číslo
SUF=s01                                             # vaše přípona
az group create -n rg-chaos-$SUF -l westeurope --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example \
  Environment=sandbox Application=internal DataClass=internal
az network nsg create -g rg-chaos-$SUF -n nsg-app-$SUF -l westeurope
az network vnet create -g rg-chaos-$SUF -n vnet-chaos-$SUF -l westeurope \
  --address-prefixes 10.50.0.0/24 \
  --subnet-name snet-app --subnet-prefixes 10.50.0.0/26 \
  --network-security-group nsg-app-$SUF
```

Poslední příkaz vrátí JSON nové sítě s `"provisioningState": "Succeeded"`.

### Krok 2. Povolení Chaos Studia na NSG

Chaos Studio nesmí zasáhnout zdroj, který jste mu výslovně nepovolili. Povolení se skládá z **targetu** (na který
zdroj smí působit) a **capability** (jakou poruchu na něm smí vyvolat).

1. Do vyhledávání v portálu napište **Chaos Studio** a vlevo vyberte **Targets**.
2. Filtr **Resource group** nastavte na `rg-chaos-s01` a zaškrtněte `nsg-app-s01`. Nový zdroj se v seznamu může objevit
   až za několik minut.
3. Vyberte **Enable targets** > **Enable service-direct targets** > **Review + Enable** > **Enable**.

### Krok 3. Experiment

1. V Chaos Studiu vyberte **Experiments** > **Create** > **New experiment**.
2. **Basics**: předplatné `AZURE-TRAIN-01`, **Resource group** `rg-chaos-s01`, **Name** `exp-dns-s01`,
   **Region** **West Europe**.
3. **Permissions**: **System-assigned** identita a v oddílu **Experiment permissions** volba
   **Use Azure built-in roles**. Portál pak identitě experimentu sám přiřadí roli na NSG.
4. **Experiment designer**: **Add action** > **Add fault**, porucha **NSG Security Rule** (verze 1.0) a hodnoty:

   | Pole | Hodnota | Proč |
   |---|---|---|
   | Duration (minutes) | `10` | po deseti minutách se pravidlo samo odstraní |
   | name | `chaos_dns` | pod tímto názvem pravidlo v NSG najdete |
   | direction | `Outbound` | dotaz na DNS odchází z VM |
   | action | `Deny` | provoz se zakáže |
   | protocol | `Any` | DNS používá UDP i TCP |
   | priority | `100` | číslo nesmí mít v NSG jiné pravidlo |
   | sourceAddresses, sourcePortRanges | `*` | zdrojový port dotazu je náhodný |
   | destinationAddresses | `AzurePlatformDNS` | service tag výchozího DNS Azure |
   | destinationPortRanges | `53` | port DNS |

5. **Next: Target resources**, zaškrtněte `nsg-app-s01` a vyberte **Add**.
6. **Review + create** > **Create**.

### Krok 4. Role identity experimentu

Experiment neběží pod vaším účtem, pravidlo do NSG zapisuje jeho vlastní identita. Na `nsg-app-s01` otevřete
**Access control (IAM)** > **Role assignments** a najděte `exp-dns-s01`. Když tam není, přidejte ji přes **Add** >
**Add role assignment**, role **Network Contributor**, **Managed identity**, `exp-dns-s01`. Role se propisuje několik minut.

### Krok 5. Hypotéza a start

1. Napište si jednu větu, co přesně se stane s aplikací v `snet-app`, když nebude fungovat DNS, a podle jaké metriky
   to poznáte. Bez hypotézy je experiment jen výpadek, který si způsobíte sami.
2. Na stránce experimentu `exp-dns-s01` vyberte **Start** > **OK**. Stav přejde z **PreProcessingQueued** přes
   **WaitingToStart** na **Running**.

### Krok 6. Pozorování

Asi minutu po přechodu na **Running** spusťte:

```bash
az network nsg rule list -g rg-chaos-$SUF --nsg-name nsg-app-$SUF \
  --query "[].{nazev:name, smer:direction, akce:access, cil:destinationAddressPrefix, cile:destinationAddressPrefixes}" -o json
```

Očekávaný výstup obsahuje pravidlo `chaos_dns`, směr `Outbound`, akci `Deny` a cíl `AzurePlatformDNS`. Totéž vidíte
v portálu na `nsg-app-s01` > **Outbound security rules**. Zbytek běhu využijte na část B.

### Krok 7. Výsledek běhu

1. Po deseti minutách příkaz z kroku 6 zopakujte, vrátí prázdný seznam `[]`.
2. Na stránce experimentu vyberte v oddílu **History** u posledního běhu **Details**. Uvidíte stav kroku, větve
   i poruchy a časy začátku a konce. Snímek stránky je doklad testu pro regulovaného zákazníka.
3. Pusťte kontrolu `bash labs/09-chaos-dr/overeni.sh s01` z kořene repa.

### Alternativa v Cloud Shellu

**Bicep** nasadí kroky 1 až 4 najednou a poruchu nespustí:

```bash
cd ~/azure2-kurz
bash labs/09-chaos-dr/nasad.sh s01
```

**Bez Bicepu přes `az rest`.** Klasické experimenty nemají v az CLI vlastní příkazy, volá se přímo API:

```bash
API="api-version=2024-01-01"
NSG_ID=$(az network nsg show -g rg-chaos-$SUF -n nsg-app-$SUF --query id -o tsv)
RG_ID=$(az group show -n rg-chaos-$SUF --query id -o tsv)
TARGET="$NSG_ID/providers/Microsoft.Chaos/targets/Microsoft-NetworkSecurityGroup"
EXP="$RG_ID/providers/Microsoft.Chaos/experiments/exp-dns-$SUF"

# krok 2: target a capability
az rest --method put --url "https://management.azure.com$TARGET?$API" --body '{"location":"westeurope","properties":{}}'
az rest --method put --url "https://management.azure.com$TARGET/capabilities/SecurityRule-1.0?$API" --body '{"properties":{}}'

# krok 3: experiment
cat > ~/experiment.json <<JSON
{ "location": "westeurope", "identity": { "type": "SystemAssigned" },
  "properties": {
    "selectors": [ { "id": "nsg", "type": "List", "targets": [ { "type": "ChaosTarget", "id": "$TARGET" } ] } ],
    "steps": [ { "name": "Vypadek DNS", "branches": [ { "name": "NSG", "actions": [ {
      "type": "continuous", "name": "urn:csci:microsoft:networkSecurityGroup:securityRule/1.0",
      "selectorId": "nsg", "duration": "PT10M",
      "parameters": [
        { "key": "name", "value": "chaos_dns" }, { "key": "direction", "value": "Outbound" },
        { "key": "action", "value": "Deny" }, { "key": "protocol", "value": "Any" },
        { "key": "priority", "value": "100" },
        { "key": "sourceAddresses", "value": "[\"*\"]" }, { "key": "sourcePortRanges", "value": "[\"*\"]" },
        { "key": "destinationAddresses", "value": "[\"AzurePlatformDNS\"]" },
        { "key": "destinationPortRanges", "value": "[\"53\"]" } ] } ] } ] } ] } }
JSON
az rest --method put --url "https://management.azure.com$EXP?$API" --body @"$HOME/experiment.json"

# krok 4: role identity experimentu, jen na tuto NSG
PRINCIPAL=$(az rest --method get --url "https://management.azure.com$EXP?$API" --query identity.principalId -o tsv)
az role assignment create --assignee-object-id "$PRINCIPAL" --assignee-principal-type ServicePrincipal \
  --role "Network Contributor" --scope "$NSG_ID"

# krok 5: start (několik minut po přiřazení role) a krok 7: stav běhů
az rest --method post --url "https://management.azure.com$EXP/start?$API"
az rest --method get --url "https://management.azure.com$EXP/executions?$API" --query "value[].properties" -o table
```

Běžící experiment zastavíte tlačítkem **Stop** v portálu nebo voláním `$EXP/cancel` metodou POST.

## Část B – papírový výpočet RTO a RPO e-shopu (5 min)

West Europe je nedostupný. E-shop běží v zónách, warm standby v North Europe má 1 instanci místo 4, Azure SQL je ve
failover group a Front Door má origin v obou regionech. Cíle e-shopu: SLO 99,95 %, RTO 1 h, RPO 5 min.

| Krok | Předpokládaný čas |
|---|---|
| Alert dostupnosti po třech neúspěšných testech | 5 min |
| Svolání týmu a vyhlášení DR | 15 min |
| Failover group Azure SQL, customer-managed (typicky pod 60 s) | 1 min |
| Škálování App Service v North Europe na 4 instance | 10 min |
| Vypnutí originu West Europe ve Front Door | 5 min |
| Smoke test objednávky | 10 min |

Odpovězte:

1. Stihne e-shop RTO 1 h a s jakou rezervou?
2. Jak se výsledek změní, když má failover group **Microsoft-managed** failover policy?
3. Objednávky jsou v Azure SQL, faktury PDF v blobu GRS. Které z nich splní RPO 5 min?
4. Kolik měsíčního rozpočtu chyb při SLO 99,95 % taková havárie spotřebuje?

## Část C – volitelně Chaos Studio Workspaces

Část C dělejte jen tehdy, když ji vaše předplatné podporuje. Ověříte to příkazem, který musí vypsat řádek `workspaces`:

```bash
az provider show -n Microsoft.Chaos --query "resourceTypes[].resourceType" -o tsv | grep -x workspaces
```

Prázdný výstup znamená, že předplatné tento typ nevypisuje. Pak část C berte jako ukázku lektora.

1. V Chaos Studiu vyberte **Workspaces** > **Create**, **Resource group** `rg-chaos-s01`, **Name** `chaos-dr-s01`,
   **Region** **North Europe**. Cíl přitom může zůstat ve West Europe.
2. **Scope type** **Resource group** `rg-chaos-s01`, **Identity** **System-assigned**, **Review + Create** > **Create**.
3. Ve workspace vyberte v banneru **Assign the Reader role over the Workspace Scope** a pár minut počkejte.
4. **Scenarios** > **DNS Outage**, délka 10 minut, **Save configuration**. Chybějící roli přidá **Fix Permissions**.
5. **Run** a po skončení **Run history** > **Generate report**.

Kroky 1 až 3 umí nasadit i šablona: `az deployment group create -g rg-chaos-s01 -f dr/chaos/workspace.bicep -p suffix=s01`.

## Hotovo, když

- během běhu má `nsg-app-s01` v **Outbound security rules** navíc pravidlo `chaos_dns` s akcí **Deny** na port 53;
- po skončení běhu pravidlo zmizí samo;
- **History** experimentu ukazuje poslední běh se stavem **Success**;
- máte odpovědi na čtyři otázky z části B.

První tři body zkontroluje skript, pusťte ho jednou během běhu a jednou po něm:

```bash
bash labs/09-chaos-dr/overeni.sh s01
```

## Časté chyby

- **Běh skončil stavem Failed hned po startu.** Role identity se ještě nepropsala. Ověřte ji v kroku 4, počkejte
  pět minut a spusťte experiment znovu.
- **NSG není v seznamu Targets.** Zkontrolujte filtr předplatného a resource group, nový zdroj se objeví do pěti minut.
- **Experiment nejde založit v North Europe.** Klasické experimenty tam nejsou, vyberte West Europe.
- **Porucha hlásí obsazenou prioritu nebo název.** V NSG už je pravidlo s prioritou 100 nebo s názvem `chaos_dns`.
- **Porucha verze 1.1 hlásí FlushingNetworkSecurityGroupConnectionIsNotEnabled.** Jde o známou chybu parametru
  `flushConnection`. Vypněte ho, nebo použijte verzi 1.0.
- **Pravidlo na port 53 s cílem `*` přidané ručně DNS nevypne.** Provoz na výchozí DNS Azure (168.63.129.16) běžná
  pravidla NSG nefiltrují, zastaví ho jen service tag `AzurePlatformDNS`.
- **Pravidlo jste během běhu ručně upravili.** Experiment pak skončí chybou, pravidlo smažte a spusťte ho znovu.

## Úklid

```bash
bash labs/09-chaos-dr/uklid.sh s01              # vypíše, co by smazal
bash labs/09-chaos-dr/uklid.sh s01 --provest    # smaže resource group rg-chaos-s01
```

Smazání resource group odstraní cíl, experiment, jeho identitu i přiřazení rolí v ní.

## Řešení

### Část A

- Hotové řešení nasadí `bash labs/09-chaos-dr/nasad.sh s01`, šablona je v `dr/chaos/main.bicep`.
- Identita experimentu má roli **Network Contributor** jen na `nsg-app-s01`. Kdyby měl experiment chybu, nic jiného
  než tuto NSG změnit nemůže.
- Během běhu je v NSG pravidlo `chaos_dns` (Outbound, Deny, port 53, cíl `AzurePlatformDNS`). Porucha je typu
  continuous, platí po zadanou dobu a na konci se sama vrátí.
- V subnetu bez VM není co měřit, lab tedy dokazuje mechanismus poruchy a návratu. U skutečné aplikace by přibyla
  metrika z hypotézy, například podíl úspěšných objednávek. Už navázaná spojení pravidlo NSG nepřeruší hned, zaniknou
  až po 4 minutách nečinnosti, proto krátký test nemusí nic ukázat.
- Záznam běhu z **History** spolu s hypotézou a metrikami patří do plánu testů DR (`dr/plan-testu-dr.md`).

### Část B

| Fáze | Čas |
|---|---|
| Detekce a vyhlášení DR (5 + 15) | 20 min |
| Failover dat (Azure SQL) | 1 min |
| Kapacita a přepnutí provozu (10 + 5) | 15 min |
| Ověření | 10 min |
| **RTO plánu** | **46 min, rezerva 14 min** |

1. Ano, 46 minut s rezervou 14 minut. Největší položkou je lidské rozhodnutí o vyhlášení DR (15 minut).
2. S Microsoft-managed policy Azure spustí vynucený failover až po grace period, kterou nejde nastavit pod 1 hodinu.
   Data jsou tedy k dispozici nejdřív po 60 minutách od výpadku, pak ještě kapacita, přepnutí a ověření (25 minut):
   RTO je nejméně 85 minut a cíl 1 h nesplní. Pro e-shop patří customer-managed politika a failover v runbooku.
3. Objednávky v Azure SQL: geo-replikace je asynchronní, typicky se zpožděním v sekundách, RPO 5 minut splní (ztrátu
   ověříte podle stavu replikace). Faktury v blobu GRS: bez Geo priority replication není RPO ničím omezené, s ní je
   horní mez 15 minut, takže cíl 5 minut nesplní. Řešení: faktury generovat znovu z dat objednávek v SQL, nebo je
   ukládat jako součást transakce do databáze.
4. SLO 99,95 % dovoluje za 30 dní 0,05 % z 43 200 minut, tedy 21,6 minuty. Havárie na 46 minut spotřebuje asi 213 %
   měsíčního rozpočtu chyb. Výpadek regionu se do měsíčního SLO nevejde; smlouva má havárii regionu řešit samostatně
   přes RTO a RPO.
