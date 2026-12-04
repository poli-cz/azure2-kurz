# Workshop 2: Sentinel, detekční pravidlo a playbook reakce

Kapitola Bezpečnost a compliance, 75 minut. Kód ke cvičení je ve složce [`sentinel/`](../sentinel/README.md).

## Výchozí stav

- Předplatné `AZURE-TRAIN-01` (příklad pro účastníka 01, ke všem názvům přidávejte svou příponu `-s01`), region **West Europe**.
- Jste Owner předplatného přes svou management group `AZ2-s01`.
- Cloud Shell (Bash) v portálu, repo kurzu naklonované v `~/azure2-kurz` (`labs/00-priprava.md`). Příkazy v Cloud Shellu
  spouštějte z kořene repa (`cd ~/azure2-kurz`).
- Na začátku nastavte proměnnou se svou příponou. Všechny příkazy ji používají, po novém otevření Cloud Shellu ji nastavte znovu:

  ```bash
  SUF=s01                                          # vaše číslo účastníka
  az account set --subscription "AZURE-TRAIN-01"   # vaše předplatné
  ```

## Předpoklady

| Co | Jak to ověříte |
|---|---|
| Role **Owner** na předplatném (ve Workshopu přidělujete role identitě playbooku a Sentinelu) | Subscriptions › vaše předplatné › Access control (IAM) › View my access |
| Registrované providery `Microsoft.OperationalInsights`, `Microsoft.SecurityInsights`, `Microsoft.Logic`, `Microsoft.Web`, `Microsoft.Insights`, `Microsoft.PolicyInsights` | příkaz pod tabulkou, registruje je lektor den předem |
| Region **West Europe** pro workspace i playbook | jiné regiony kromě North Europe tréninkové prostředí odmítne |
| Volné místo v limitu pěti diagnostic settings na předplatném | `az monitor diagnostic-settings subscription list -o table` |
| Kvóta vCPU | není potřeba, workshop nevytváří žádnou VM |

```bash
for p in Microsoft.OperationalInsights Microsoft.SecurityInsights Microsoft.Logic Microsoft.Web Microsoft.Insights Microsoft.PolicyInsights; do
  echo "$p $(az provider show -n $p --query registrationState -o tsv)"
done
# NotRegistered opravíte příkazem az provider register -n <název>, registrace trvá několik minut
```

## Cíl

Regulovaný zákazník AcmeSoft chce důkaz, že firma pozná nebezpečnou změnu sítě do několika minut a že na ni existuje zapsaná první reakce. Postavíte:

1. Log Analytics workspace `law-sentinel-s01` se zapnutým Microsoft Sentinelem,
2. konektor **Azure Activity** (Activity log předplatného do workspace),
3. analytické pravidlo **AZ2 – NSG otevírá port správy z internetu** (KQL),
4. playbook `logic-az2-incident-comment-s01` (Logic App s managed identity, komentář k incidentu),
5. automation rule, která incidentu přidá tag `az2-nsg-mgmt-port` a spustí playbook,
6. test: pravidlo NSG, které otevírá port 3389 z internetu.

## Cena

Do 1 Kč za celý workshop. Sentinel běží 31 dní ve zkušebním období (10 GB denně zdarma) a tabulka `AzureActivity` se do Sentinelu ingestuje zdarma. Logic App Consumption se platí za provedené akce, akce standardního konektoru stojí 0,000125 USD (Azure Retail Prices API, West Europe, prosinec 2026), tedy desítky běhů stojí méně než haléř. NSG bez VM nic nestojí.

## Časový plán

| Čas | Kroky |
|---|---|
| 10 min | 1 workspace a Microsoft Sentinel |
| 15 min | 2 Content hub, konektor Azure Activity, první testovací změna (krok 6 předem) |
| 15 min | 3 analytické pravidlo |
| 20 min | 4 playbook a jeho oprávnění, 5 automation rule |
| 10 min | 6 vyvolání incidentu a kontrola |
| 5 min | úklid |

## Krok 1: workspace a Microsoft Sentinel

1. **Resource groups › Create**: Subscription `AZURE-TRAIN-01`, Resource group `rg-sentinel-s01`, Region **West Europe**, na kartě **Tags** povinné tagy (`CostCenter`, `Owner`, `Environment` = `sandbox`, `Application` = `internal`, `DataClass` = `internal`). **Review + create**.
2. **Log Analytics workspaces › Create**: Resource group `rg-sentinel-s01`, Name `law-sentinel-s01`, Region **West Europe**. **Review + create**.
3. **Microsoft Sentinel › Create**, vyberte `law-sentinel-s01` a **Add**. Zkušební období se zapne samo, potvrzení uvidíte v oznámení.

> Pokud se po přidání objeví nabídka nebo přesměrování do **portálu Microsoft Defender** (security.microsoft.com), workspace se připojil k portálu Defender. Můžete pracovat v obou portálech, cesty pro portál Defender jsou u každého kroku. Azure portál je pro Sentinel podporovaný do 31. 3. 2027.

Alternativa v Cloud Shellu:

```bash
az group create -n rg-sentinel-$SUF -l westeurope \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal
az monitor log-analytics workspace create -g rg-sentinel-$SUF -n law-sentinel-$SUF -l westeurope
# zapnutí Microsoft Sentinelu na workspace
WS=$(az monitor log-analytics workspace show -g rg-sentinel-$SUF -n law-sentinel-$SUF --query id -o tsv)
az rest --method put --url "$WS/providers/Microsoft.SecurityInsights/onboardingStates/default?api-version=2025-09-01" --body '{"properties":{}}'
```

Očekávaný výstup posledního příkazu je JSON, ve kterém je `"name": "default"`.

## Krok 2: konektor Azure Activity

1. V Sentinelu **Content management › Content hub**, vyhledejte **Azure Activity**, otevřete a **Install**. (Portál Defender: **Microsoft Sentinel › Content management › Content hub**.)
2. **Configuration › Data connectors**, vyberte **Azure Activity** › **Open connector page**. (Portál Defender: **Microsoft Sentinel › Configuration › Data connectors**.)
3. V části o diagnostic settings klikněte na **Launch Azure Policy Assignment Wizard**:
   - **Basics › Scope**: vaše předplatné `AZURE-TRAIN-01`,
   - **Parameters**: **Primary Log Analytics workspace** = `law-sentinel-s01` (zrušte zaškrtnutí „Only show parameters that need input“, pokud pole nevidíte),
   - **Remediation**: zaškrtněte **Create a remediation task** (politika vytvoří diagnostic setting i pro už existující předplatné; managed identity se vytvoří sama),
   - **Review + create** › **Create**.
4. Hned teď udělejte **první testovací změnu z kroku 6** (NSG a pravidlo 3389). Activity log dorazí do workspace za 3 až 20 minut a do té doby budete psát pravidlo.

Remediation task může běžet i deset minut. Stav uvidíte v **Monitor › Activity log › Export Activity Logs**, kde se objeví diagnostic setting `subscriptionToLa`. Když tam po deseti minutách není, založte napojení příkazem:

```bash
WS=$(az monitor log-analytics workspace show -g rg-sentinel-$SUF -n law-sentinel-$SUF --query id -o tsv)
az deployment sub create -l westeurope -f sentinel/bicep/activity-log.bicep -p workspaceId=$WS settingName=az2-activity-$SUF
```

Chyba se slovy „Data sink … is already used“ znamená, že Activity log do vašeho workspace už teče a můžete pokračovat.

**Ve sdíleném předplatném** průvodce s politikou vynechte a každý použijte příkaz výše. Politika zakládá vždy nastavení se stejným názvem a účastníci by si ho navzájem přepsali. Předplatné unese nejvýš pět diagnostic settings, při větší skupině pracujte ve dvojicích. V datech pak uvidíte i změny ostatních, svoje poznáte podle sloupce `Caller`.

Kontrola: v Sentinelu **Logs** (portál Defender: **Investigation & response › Hunting › Advanced hunting**) spusťte `sentinel/kql/azureactivity-kontrola.kql`. Kategorie `Administrative` musí mít záznamy.

## Krok 3: analytické pravidlo

1. Dotaz z `sentinel/kql/nsg-open-mgmt-port.kql` nejdřív vyzkoušejte v **Logs** **bez řádku** `| where ingestion_time() > ago(10m)` (jinak uvidíte jen data přijatá v posledních deseti minutách). Testovací změna z kroku 2 by se měla objevit.
2. **Configuration › Analytics › Create › Scheduled query rule** (portál Defender: **Investigation & response › Detection › Analytics**).
3. **General**: Name `AZ2 – NSG otevírá port správy z internetu`, Severity **Medium**, MITRE ATT&CK **Initial Access** a **Defense Evasion**, Status **Enabled**.
4. **Set rule logic**:
   - **Rule query**: celý obsah souboru `nsg-open-mgmt-port.kql` (včetně řádku s `ingestion_time()`),
   - **Entity mapping**: Account › FullName = `Caller`; IP › Address = `CallerIpAddress`; Azure resource › ResourceId = `NsgRule`,
   - **Query scheduling**: Run query every **5 minutes**, Lookup data from the last **30 minutes**,
   - **Alert threshold**: Is greater than **0**,
   - **Event grouping**: Group all events into a single alert.
5. **Incident settings**: Create incidents **Enabled**; Alert grouping **Enabled**, Limit the group to alerts created within **1 hour**, Group alerts into a single incident if **all the entities match**.
6. **Automated response**: zatím nic. **Review + create** › **Save**.

Proč 5, 10 a 30 minut: pravidlo běží každých pět minut. Lookback 30 minut pokryje Activity log, který dorazil se zpožděním až 20 minut. Filtr `ingestion_time() > ago(10m)` z něj vezme jen nově přijaté záznamy, jinak by se stejná změna hlásila půl hodiny při každém běhu. Okno 10 minut je schválně delší než interval, protože Sentinel spouští pravidla s pětiminutovým zpožděním. Jedna změna tak může vytvořit dvě výstrahy, seskupení podle entit z nich udělá jeden incident.

Proč dotaz čte `responseBody` i `requestbody`: jedna změna NSG zapíše do Activity logu několik záznamů (Start, Accept, Success) a obsah pravidla, tedy port a zdroj, nese jen některý z nich. Dotaz proto bere všechny kromě neúspěšných a řádky sloučí příkazem `summarize`.

Alternativa v Cloud Shellu:

```bash
az deployment group create -g rg-sentinel-$SUF -f sentinel/bicep/rule-nsg.bicep -p workspaceName=law-sentinel-$SUF
```

## Krok 4: playbook a jeho oprávnění

1. **Configuration › Automation › Create › Playbook with incident trigger** (portál Defender: **Microsoft Sentinel › Configuration › Automation**).
   - Resource group `rg-sentinel-s01`, Playbook name `logic-az2-incident-comment-s01`, Region West Europe. **Next** › **Create and continue to designer**.
2. V návrháři Logic App má spouštěč **Microsoft Sentinel incident** připojení. Pokud se ptá na přihlášení, zvolte **Connect with managed identity** (system-assigned).
3. **+ New step** (nebo **+** pod spouštěčem) › vyhledejte **Microsoft Sentinel** › akce **Add comment to incident (V3)**:
   - **Incident ARM id**: z dynamického obsahu **Incident ARM ID**,
   - **Incident comment message**: například `Playbook AZ2: incident převzat automaticky. Ověřte autora změny (Caller), pravidlo NSG odstraňte nebo omezte na IP správy a výsledek zapište do komentáře.`
   - **Save**.
4. Oprávnění playbooku k incidentům: Logic App `logic-az2-incident-comment-s01` › **Settings › Identity** › System assigned je **On** › **Azure role assignments** › **Add role assignment**: Scope **Resource group**, `rg-sentinel-s01`, Role **Microsoft Sentinel Responder** › **Save**.
5. Oprávnění Sentinelu spouštět playbooky: Sentinel › **Configuration › Settings › Settings** › **Playbook permissions** › **Configure permissions**, zaškrtněte `rg-sentinel-s01` › **Apply**. (Portál Defender: **Setup & configuration › Settings › Microsoft Sentinel** › workspace › **Playbook permissions**.) K tomu potřebujete roli Owner na resource group, kterou máte.

Alternativa v Cloud Shellu (playbook včetně připojení s managed identity):

```bash
RGID=$(az group show -n rg-sentinel-$SUF --query id -o tsv)
az deployment group create -g rg-sentinel-$SUF -f sentinel/bicep/playbook.bicep -p playbookName=logic-az2-incident-comment-$SUF
PID=$(az resource show -g rg-sentinel-$SUF -n logic-az2-incident-comment-$SUF \
  --resource-type Microsoft.Logic/workflows --query identity.principalId -o tsv)
# playbook smí psát do incidentů
az role assignment create --assignee-object-id $PID --assignee-principal-type ServicePrincipal \
  --role "Microsoft Sentinel Responder" --scope $RGID
# Sentinel smí playbook spustit (totéž co Playbook permissions v portálu)
SID=$(az ad sp show --id 98785600-1bb7-4fb9-b9fa-19afe2c8a360 --query id -o tsv)
az role assignment create --assignee-object-id $SID --assignee-principal-type ServicePrincipal \
  --role "Microsoft Sentinel Automation Contributor" --scope $RGID
```

## Krok 5: automation rule

1. **Configuration › Automation › Create › Automation rule**.
2. Name `AZ2 – tag a komentář k incidentu NSG`, Trigger **When incident is created**.
3. Conditions: **Analytic rule name** › **Contains** › vyberte pravidlo `AZ2 – NSG otevírá port správy z internetu`.
4. Actions: **Add tags** › `az2-nsg-mgmt-port`; **+ Add action** › **Run playbook** › `logic-az2-incident-comment-s01`.
5. Order **1**, Expiration **Indefinite** › **Apply**.

## Krok 6: vyvolání incidentu a kontrola

```bash
az network nsg create -g rg-sentinel-$SUF -n nsg-test-$SUF -l westeurope
az network nsg rule create -g rg-sentinel-$SUF --nsg-name nsg-test-$SUF -n allow-rdp-internet \
  --priority 100 --direction Inbound --access Allow --protocol Tcp \
  --source-address-prefixes Internet --destination-port-ranges 3389
# druhý pokus po vytvoření pravidla: změňte port na 22 nebo prioritu na 110
az network nsg rule update -g rg-sentinel-$SUF --nsg-name nsg-test-$SUF -n allow-rdp-internet --priority 110
```

V portálu: **Network security groups › nsg-test-s01 › Settings › Inbound security rules › Add**, Source **Service Tag** › **Internet**, Destination port ranges `3389`, Protocol TCP, Action Allow, Priority 100.

Za 10 až 25 minut:

1. Sentinel › **Threat management › Incidents** (portál Defender: **Investigation & response › Incidents & alerts › Incidents**): incident `AZ2 – NSG otevírá port správy z internetu`.
2. Incident › **Entities**: Account, IP, Azure resource.
3. Incident › **Tags**: `az2-nsg-mgmt-port`; **Comments** (v Azure portálu **View full details › Activity log**): komentář „Playbook AZ2“.
4. Logic App › **Overview › Runs history**: běh ve stavu **Succeeded**.

## Hotovo, když

- v **Incidents** je incident z pravidla „AZ2 – NSG otevírá port správy z internetu“ s entitami Account, IP a Azure resource,
- incident má tag `az2-nsg-mgmt-port`,
- v komentářích incidentu je zápis playbooku a běh Logic App je **Succeeded**.

Všechny články řetězce zkontroluje skript, který jen čte. U každého bodu vypíše `OK`, nebo `CHYBA` s radou:

```bash
bash labs/05-workshop2-sentinel/overeni.sh $SUF
```

Očekávaný výstup na konci workshopu:

```text
== Workshop 2, Sentinel | účastník s01 | předplatné AZURE-TRAIN-01
Krok 1: workspace a Sentinel
OK     workspace law-sentinel-s01 existuje
OK     na workspace je zapnutý Microsoft Sentinel
…
Krok 6: incident a reakce
OK     existuje incident s tagem az2-nsg-mgmt-port
OK     incident má komentář od playbooku
OK     incident má entity Account, IP a Azure resource
OK     playbook aspoň jednou doběhl ve stavu Succeeded
-- 14 v pořádku, 0 k opravě
```

## Pasti

- **Zpoždění Activity logu** je 3 až 20 minut. Bez první testovací změny v kroku 2 nemáte data na ladění dotazu.
- **Results simulation** v průvodci pravidlem ukáže nulu kvůli filtru `ingestion_time()`. To je v pořádku.
- **Playbook se nenabízí** v automation rule: chybí **Playbook permissions** na `rg-sentinel-s01`.
- **Běh playbooku skončí 403 Forbidden** v kroku komentáře: identita playbooku nemá roli **Microsoft Sentinel Responder**, nebo ji ještě nepropsala (počkejte 5 minut a běh opakujte tlačítkem **Resubmit**).
- **Pravidlo nic nenajde, data přitom jsou**: NSG pravidlo má jako zdroj rozsah IP adres nebo port v rozsahu (například `3380-3390`). Spusťte `sentinel/kql/nsg-zmeny-hunting.kql` a podívejte se do sloupců `RequestBody` a `ResponseBody`.
- **Pravidlo založené spolu s NSG** (například šablonou, která má pravidla přímo v NSG) zapíše Activity log jako změnu celé NSG. Tento dotaz ji nehlídá, pravidlo proto vytvořte samostatně podle kroku 6.
- Po připojení k portálu Defender se automation rule může spustit až 10 minut po vytvoření incidentu.
- Přiřazení role **Owner** pravidlem `owner-role-assignment.kql` v tréninku nevyzkoušíte, protože Owner přidělovat nesmíte. Pro test přidejte do seznamu GUID role Reader (`acdd72a7-3385-48ef-bd42-f606fba81ae7`) a přiřaďte Reader své managed identity.

## Úklid

> **Workspace `law-sentinel-s01` ještě nemažte.** Pracuje s ním Mini-lab 7 (KQL, SLO a alerty). Úklid spusťte až po něm, nejlépe na konci kurzu.

Hned po workshopu smažte jen testovací NSG a pravidlo `AZ2 – NSG…` v **Analytics** vypněte (**Disable**):

```bash
az network nsg delete -g rg-sentinel-$SUF -n nsg-test-$SUF
```

Po Mini-labu 7 spusťte úklid. Bez `--provest` jen vypíše, co by smazal:

```bash
bash labs/05-workshop2-sentinel/uklid.sh $SUF
bash labs/05-workshop2-sentinel/uklid.sh $SUF --provest
```

Skript smaže přiřazení politiky konektoru a role jeho identity, **diagnostic setting na předplatném**, workspace natrvalo a nakonec celou resource group. Diagnostic setting leží na předplatném, proto samotné smazání resource group nestačí a nastavení by tam zůstalo. Ručně ho najdete v **Monitor › Activity log › Export Activity Logs**, nebo příkazem:

```bash
az monitor diagnostic-settings subscription list -o table
az monitor diagnostic-settings subscription delete -n az2-activity-$SUF --yes   # z průvodce se jmenuje subscriptionToLa
```

## Řešení

### Vše najednou z Bicep

Skript postaví celý workshop jedním během, asi za pět minut. Hodí se, když vám dojde čas, nebo když chcete porovnat svoje řešení:

```bash
bash labs/05-workshop2-sentinel/nasad.sh $SUF
```

Vytvoří resource group, přidělí Sentinelu právo spouštět playbooky, z `sentinel/bicep/main.bicep` nasadí workspace, Sentinel, analytické pravidlo, playbook s rolí Microsoft Sentinel Responder a automation rule, připojí Activity log a založí testovací NSG. Skript můžete pustit opakovaně. Ve workspace, kde jste už pravidlo a automation rule vytvořili ručně, vzniknou vedle nich druhé, ruční proto vypněte.

Skript používá service principal **Azure Security Insights** (aplikace `98785600-1bb7-4fb9-b9fa-19afe2c8a360`), za který Sentinel playbooky spouští. Když ho v tenantu nesmíte číst, nastavte **Playbook permissions** v portálu (krok 4.5).

### Kontrolní dotazy

```kusto
// 1. dorazila změna NSG do AzureActivity?
AzureActivity
| where OperationNameValue =~ "MICROSOFT.NETWORK/NETWORKSECURITYGROUPS/SECURITYRULES/WRITE"
| project TimeGenerated, ingestion_time(), Caller, _ResourceId

// 2. vytvořilo pravidlo alert a incident s tagem? (sentinel/kql/kontrola-retezce.kql)
SecurityAlert
| where AlertName startswith "AZ2"
| join kind=leftouter (SecurityIncident
    | summarize arg_max(TimeGenerated, *) by IncidentNumber
    | mv-expand AlertId = AlertIds to typeof(string)
    | project AlertId, IncidentNumber, Labels)
    on $left.SystemAlertId == $right.AlertId
| project TimeGenerated, AlertName, IncidentNumber, Labels
```

Očekávaný výsledek: dotaz 1 vrátí řádek se zpožděním příjmu v jednotkách minut, dotaz 2 alert s číslem incidentu a tagem `az2-nsg-mgmt-port` ve sloupci `Labels`. Běh playbooku trvá několik sekund.

### Nejčastější chyby

| Příznak | Oprava |
|---|---|
| `AzureActivity` je prázdná ani po 20 minutách | remediation task politiky neproběhl; **Monitor › Activity log › Export Activity Logs** ukáže, zda diagnostic setting existuje |
| Pravidlo nic nenajde, data jsou | jiný zdroj nebo port v rozsahu, ověřte `RequestBody` a `ResponseBody` v `nsg-zmeny-hunting.kql` |
| Incident je, tag ani komentář ne | automation rule má špatnou podmínku nebo je vypnutá |
| Playbook nejde vybrat v automation rule | chybí Playbook permissions na `rg-sentinel-s01` |
| Běh Logic App 403 Forbidden | identita playbooku nemá Microsoft Sentinel Responder |
| Stejná změna zakládá další a další incidenty | chybí filtr `ingestion_time()`, nebo je vypnuté seskupení alertů (Alert grouping) |
| Nasazení `main.bicep` hlásí „missing required permissions“ u automation rule | Sentinel ještě nemá roli Automation Contributor na `rg-sentinel-s01`, počkejte minutu a nasazení opakujte |
