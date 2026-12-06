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

AcmeSoft chce ověřit hypotézu, jak se aplikace zachová, když přestane fungovat DNS. Sítě AcmeSoft se ptají DNS
resolveru v hubu (Private DNS Resolver, příchozí adresa `10.0.1.4`). Postavíte levný cíl (VNet s NSG, která tento
resolver používá), povolíte na něm Chaos Studio a spustíte **experiment**, který na 10 minut přidá do NSG pravidlo
blokující dotazy na resolver. Doložíte poruchu i automatický návrat. Během běhu papírově spočítáte, zda e-shop po výpadku West Europe stihne
RTO 1 h a RPO 5 min.

**Proč klasický experiment.** Chaos Studio má dva modely a oba jsou dostupné. Novější **Workspaces** nabízí hotové
scénáře a reporty, jde ale založit jen v několika regionech. **Experiments (classic)** Microsoft už jen udržuje, jde je
však dál zakládat, fungují ve West Europe a je na nich dobře vidět, z čeho se porucha skládá. Workspaces si můžete
vyzkoušet v části C.

## Časový plán

| Minuty | Co děláte |
|---|---|
| 0–5 | Kroky 1 a 2: cíl a povolení Chaos Studia na NSG, vše příkazy az |
| 5–13 | Kroky 3 a 4: experiment, porucha a role identity |
| 13–15 | Krok 5: hypotéza a start |
| 15–25 | Krok 6: pozorování NSG a mezitím část B, papírový výpočet |
| 25–30 | Krok 7: výsledek běhu, kontrola skriptem a úklid |

## Část A – Chaos Studio

Všechny kroky jsou příkazy pro Cloud Shell (Bash). Portál otevřete jen na kontrolu, co příkaz udělal.

### Krok 1. Proměnné a levný cíl

```bash
source ~/azure2-kurz/labs/promenne.sh s01        # SUF, LOC, TAGY, vaše předplatné; po otevření Cloud Shellu znovu
RG=rg-chaos-$SUF; API="api-version=2024-01-01"
az group create -n $RG -l $LOC --tags $TAGY
az network nsg create -g $RG -n nsg-app-$SUF -l $LOC
az network vnet create -g $RG -n vnet-chaos-$SUF -l $LOC \
  --address-prefixes 10.50.0.0/24 --dns-servers 10.0.1.4 \
  --subnet-name snet-app --subnet-prefixes 10.50.0.0/26 \
  --network-security-group nsg-app-$SUF
NSG_ID=$(az network nsg show -g $RG -n nsg-app-$SUF --query id -o tsv)
RG_ID=$(az group show -n $RG --query id -o tsv)
T=Microsoft.Chaos/targets/Microsoft-NetworkSecurityGroup; E=Microsoft.Chaos/experiments/exp-dns-$SUF
TARGET="https://management.azure.com$NSG_ID/providers/$T"
EXP="https://management.azure.com$RG_ID/providers/$E"
```

Příkaz `az network vnet create` vrátí JSON nové sítě s `"provisioningState": "Succeeded"`. `--dns-servers 10.0.1.4`
nastaví síti DNS resolver v hubu místo výchozího DNS Azure. Klasické experimenty
Chaos Studia nemají v az CLI vlastní příkazy (rozšíření `chaos` umí jen Workspaces z části C), proto další kroky volají
API přes `az rest`. Proměnné `TARGET` a `EXP` jsou adresy targetu a experimentu.

### Krok 2. Povolení Chaos Studia na NSG

Chaos Studio nesmí zasáhnout zdroj, který jste mu výslovně nepovolili. Povolení se skládá z **targetu** (na který
zdroj smí působit) a **capability** (jakou poruchu na něm smí vyvolat).

```bash
az rest --method put --url "$TARGET?$API" --body '{"location":"westeurope","properties":{}}'
az rest --method put --url "$TARGET/capabilities/SecurityRule-1.0?$API" --body '{"properties":{}}'
```

V portálu uvidíte **Chaos Studio > Targets** a u `nsg-app-s01` stav **Enabled** (seznam se obnovuje až několik minut).

### Krok 3. Experiment

Experiment popisuje soubor [`labs/09-chaos-dr/experiment.json`](09-chaos-dr/experiment.json). Příkaz do něj doplní
adresu vašeho targetu a pošle ho do API:

```bash
cd ~/azure2-kurz
sed "s|__TARGET__|${TARGET#https://management.azure.com}|" labs/09-chaos-dr/experiment.json > ~/experiment.json
az rest --method put --url "$EXP?$API" --body @"$HOME/experiment.json"
```

Hodnoty poruchy v souboru:

| Pole | Hodnota | Proč |
|---|---|---|
| duration | `PT10M` | po deseti minutách se pravidlo samo odstraní |
| name | `chaos_dns` | základ názvu, v NSG pravidlo najdete jako `chaos_dnsFakeRule` |
| direction | `Outbound` | dotaz na DNS odchází z VM |
| action | `Deny` | provoz se zakáže |
| protocol | `Any` | DNS používá UDP i TCP |
| priority | `100` | číslo nesmí mít v NSG jiné pravidlo |
| sourceAddresses, sourcePortRanges | `*` | zdrojový port dotazu je náhodný |
| destinationAddresses | `10.0.1.4` | DNS resolver v hubu, kterého se síť ptá |
| destinationPortRanges | `53` | port DNS |

V portálu uvidíte **Chaos Studio > Experiments** a `exp-dns-s01` ve West Europe.

### Krok 4. Role identity experimentu

Experiment neběží pod vaším účtem, pravidlo do NSG zapisuje jeho vlastní identita. Dejte jí roli jen na tuto NSG:

```bash
PRINCIPAL=$(az rest --method get --url "$EXP?$API" --query identity.principalId -o tsv); echo $PRINCIPAL
az role assignment create --assignee-object-id "$PRINCIPAL" --assignee-principal-type ServicePrincipal \
  --role "Network Contributor" --scope "$NSG_ID"
```

Identita vznikne asi půl minuty po založení experimentu. Když `echo` vypíše prázdný řádek a `az role assignment create`
skončí chybou `usage error: --assignee STRING | --assignee-object-id GUID`, počkejte půl minuty a oba příkazy zopakujte.
Role se propisuje několik minut. V portálu uvidíte na `nsg-app-s01` v **Access control (IAM) > Role assignments**
identitu `exp-dns-s01` s rolí Network Contributor.

### Krok 5. Hypotéza a start

1. Napište si jednu větu, co přesně se stane s aplikací v `snet-app`, když nebude fungovat DNS, a podle jaké metriky
   to poznáte. Bez hypotézy je experiment jen výpadek, který si způsobíte sami.
2. Spusťte experiment a sledujte stav běhu:

   ```bash
   az rest --method post --url "$EXP/start?$API"
   az rest --method get --url "$EXP/executions?$API" --query "value[].properties.status" -o tsv
   ```

   Stav přejde z `PreProcessing` na `Running` (asi půl minuty). Běžící experiment zastaví
   `az rest --method post --url "$EXP/cancel?$API"`.

### Krok 6. Pozorování

Asi minutu po přechodu na `Running` spusťte:

```bash
az network nsg rule list -g $RG --nsg-name nsg-app-$SUF \
  --query "[].{nazev:name, smer:direction, akce:access, cil:destinationAddressPrefix, cile:destinationAddressPrefixes}" -o json
```

Očekávaný výstup obsahuje pravidlo `chaos_dnsFakeRule` (Chaos Studio přidá k názvu z experimentu koncovku), směr `Outbound`, akci `Deny` a v `cile` adresu `10.0.1.4`. V portálu
uvidíte totéž na `nsg-app-s01` v **Outbound security rules**. Zbytek běhu využijte na část B.

### Krok 7. Výsledek běhu

1. Po deseti minutách příkaz z kroku 6 zopakujte, vrátí prázdný seznam `[]`.
2. Stav posledního běhu vypíše příkaz z kroku 5, má být `Success`. V portálu uvidíte na stránce experimentu v oddílu
   **History** u posledního běhu **Details** se stavem kroku, větve i poruchy a časy. Snímek stránky je doklad testu
   pro regulovaného zákazníka.
3. Pusťte kontrolu `bash labs/09-chaos-dr/overeni.sh s01` z kořene repa.

### Hotové řešení jedním během

Kroky 1 až 4 pustí stejnými příkazy skript, poruchu nespustí (s `START=1` ji po třech minutách spustí):

```bash
cd ~/azure2-kurz
bash labs/09-chaos-dr/nasad.sh s01
```

Experiment jako kód v Terraformu je v [`dr/chaos/main.tf`](../dr/chaos/main.tf) (slide „Experiment jako kód“).
Na cvičení ho nepouštějte vedle příkazů az, vznikly by stejné zdroje dvakrát.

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

Workspace vytvoříte rozšířením `chaos` (preview). Region **North Europe**, cíl může zůstat ve West Europe:

```bash
az extension add -n chaos
az chaos workspace create --name chaos-dr-$SUF --resource-group $RG --location northeurope \
  --scopes "$RG_ID" --system-assigned ""
WS_PRINCIPAL=$(az resource show -g $RG -n chaos-dr-$SUF --resource-type Microsoft.Chaos/workspaces --query identity.principalId -o tsv)
az role assignment create --assignee-object-id "$WS_PRINCIPAL" --assignee-principal-type ServicePrincipal \
  --role Reader --scope "$RG_ID"
az chaos workspace refresh-recommendation --name chaos-dr-$SUF --resource-group $RG
az chaos scenario list --workspace-name chaos-dr-$SUF --resource-group $RG -o table
```

Z výpisu scénářů si vezměte název scénáře DNS Outage a doplňte ho do `SCEN`:

```bash
SCEN=<název scénáře DNS Outage z výpisu>
az chaos scenario config create --workspace-name chaos-dr-$SUF --resource-group $RG \
  --scenario-name $SCEN --name dns-10min --parameters "[{key:duration,value:PT10M}]"
az chaos scenario config fix-permissions --workspace-name chaos-dr-$SUF --resource-group $RG \
  --scenario-name $SCEN --name dns-10min
az chaos scenario run start --workspace-name chaos-dr-$SUF --resource-group $RG \
  --scenario-name $SCEN --config-name dns-10min
```

`fix-permissions` přiřadí identitě workspace chybějící roli (pro NSG Network Contributor). Bez Reader na rozsahu
workspace nic neobjeví a výpis scénářů zůstane prázdný. V portálu uvidíte **Chaos Studio > Workspaces > chaos-dr-s01**
a po skončení v **Run history** tlačítko **Generate report**. Stejný workspace umí nasadit i Terraform
(`dr/chaos/workspace.tf`, proměnná `create_workspace=true`).

## Hotovo, když

- během běhu má `nsg-app-s01` v **Outbound security rules** navíc pravidlo `chaos_dnsFakeRule` s akcí **Deny** na port 53;
- po skončení běhu pravidlo zmizí samo;
- **History** experimentu ukazuje poslední běh se stavem **Success**;
- máte odpovědi na čtyři otázky z části B.

První tři body zkontroluje skript, pusťte ho jednou během běhu a jednou po něm:

```bash
bash labs/09-chaos-dr/overeni.sh s01
```

## Časté chyby

- **Běh skončil stavem Failed hned po startu.** Role identity se ještě nepropsala. Ověřte ji příkazem
  `az role assignment list --scope "$NSG_ID" -o table`, počkejte pět minut a spusťte experiment znovu.
- **Target nejde vytvořit.** Provider `Microsoft.Chaos` ještě není zaregistrovaný, nebo v proměnné `TARGET` chybí ID NSG (spusťte znovu řádky s `NSG_ID` a `TARGET`).
- **Experiment nejde založit v North Europe.** Klasické experimenty tam nejsou, vyberte West Europe.
- **Porucha hlásí obsazenou prioritu nebo název.** V NSG už je pravidlo s prioritou 100 nebo s názvem `chaos_dnsFakeRule`.
- **Porucha verze 1.1 hlásí FlushingNetworkSecurityGroupConnectionIsNotEnabled.** Jde o známou chybu parametru
  `flushConnection`. Vypněte ho, nebo použijte verzi 1.0.
- **Porucha s cílem `AzurePlatformDNS` skončí Failed** (`SecurityRuleParameterContainsUnsupportedValue`). Porucha
  zapisuje cíle jako seznam adres a service tagy v něm Azure nepřijme. Výchozí DNS Azure (168.63.129.16) proto
  touto poruchou vypnout nejde, běžné pravidlo s IP adresou ho nefiltruje a zastaví ho jen service tag. Lab proto
  simuluje výpadek vlastního DNS resolveru, jak ho mají sítě AcmeSoft v hub-spoke.
- **Pravidlo jste během běhu ručně upravili.** Experiment pak skončí chybou, pravidlo smažte a spusťte ho znovu.

## Úklid

```bash
bash labs/09-chaos-dr/uklid.sh s01              # vypíše, co by smazal
bash labs/09-chaos-dr/uklid.sh s01 --provest    # smaže resource group rg-chaos-s01
```

Smazání resource group odstraní cíl, experiment, jeho identitu i přiřazení rolí v ní.

## Řešení

### Část A

- Hotové řešení nasadí `bash labs/09-chaos-dr/nasad.sh s01` stejnými příkazy jako kroky 1 až 4. Jako kód je totéž v `dr/chaos/main.tf`.
- Identita experimentu má roli **Network Contributor** jen na `nsg-app-s01`. Kdyby měl experiment chybu, nic jiného
  než tuto NSG změnit nemůže.
- Během běhu je v NSG pravidlo `chaos_dnsFakeRule` (Outbound, Deny, port 53, cíl `10.0.1.4`). Porucha je typu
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
