# Workshop 2: Sentinel, detekční pravidlo a playbook reakce

Kapitola Bezpečnost a compliance, 75 minut. Kód ke cvičení je ve složce [`sentinel/`](../sentinel/README.md).

Všechny kroky jsou příkazy az pro Cloud Shell (Bash), portál slouží jen ke kontrole efektu. Těla požadavků
(pravidlo, playbook, automation rule) jsou hotová ve složce `sentinel/az`, stejná jako v hotovém řešení `nasad.sh`.

## Výchozí stav

- Předplatné `AZURE-TRAIN-01` (příklad pro účastníka 01, ke všem názvům přidávejte svou příponu `-s01`), region **West Europe**.
- Jste Owner předplatného přes svou management group `AZ2-s01`.
- Cloud Shell (Bash) v portálu, repo kurzu naklonované v `~/azure2-kurz` (`labs/00-priprava.md`). Příkazy v Cloud Shellu
  spouštějte z kořene repa (`cd ~/azure2-kurz`).
- Na začátku nastavte proměnné. Všechny příkazy je používají, po novém otevření Cloud Shellu blok spusťte znovu.
  První řádek načte společné proměnné (`SUF`, `LOC`, `SUB_ID`, `TENANT`, `LAW`), přepne `az` na vaše předplatné
  a přejde do kořene repa:

  ```bash
  source ~/azure2-kurz/labs/promenne.sh s01
  RG=rg-sentinel-$SUF; PB=logic-az2-incident-comment-$SUF
  RGID=/subscriptions/$SUB_ID/resourceGroups/$RG
  WS=$RGID/providers/Microsoft.OperationalInsights/workspaces/$LAW
  SI=$WS/providers/Microsoft.SecurityInsights; API=api-version=2025-09-01
  RULE_ID=bf168646-78f8-45da-ba9c-58a14704456e; AUTO_ID=d2de1e2a-cb9c-4af2-a663-133ae1a6ffd7
  # tělo požadavku ze sentinel/az s vaším předplatným, příponou a tenantem
  telo() { sed -e "s|__SUB__|$SUB_ID|g" -e "s|__SUF__|$SUF|g" -e "s|__TENANT__|$TENANT|g" "sentinel/az/$1"; }
  ```

- Sentinel nastavujete přes `az rest` a jeho REST API (`Microsoft.SecurityInsights`, verze 2025-09-01). Rozšíření
  `az sentinel` existuje, jeho příkazy jsou ale ve stavu Experimental. Logic App a její připojení k Sentinelu zakládáte
  také přes `az rest`, protože `az logic workflow create` nemá parametr pro `$connections`.

## Předpoklady

| Co | Jak to ověříte |
|---|---|
| Role **Owner** na předplatném (ve Workshopu přidělujete role identitě playbooku a Sentinelu) | `az role assignment list --assignee $(az ad signed-in-user show --query id -o tsv) --all --include-groups -o table` |
| Registrované providery `Microsoft.OperationalInsights`, `Microsoft.SecurityInsights`, `Microsoft.Logic`, `Microsoft.Web`, `Microsoft.Insights` | příkaz pod tabulkou, registruje je lektor den předem |
| Region **West Europe** pro workspace i playbook | jiné regiony kromě North Europe tréninkové prostředí odmítne |
| Volné místo v limitu pěti diagnostic settings na předplatném | `az monitor diagnostic-settings subscription list -o table` |
| Kvóta vCPU | není potřeba, workshop nevytváří žádnou VM |

```bash
for p in Microsoft.OperationalInsights Microsoft.SecurityInsights Microsoft.Logic Microsoft.Web Microsoft.Insights; do
  echo "$p $(az provider show -n $p --query registrationState -o tsv)"
done
# NotRegistered opravíte příkazem az provider register -n <název>, registrace trvá několik minut
```

## Cíl

Regulovaný zákazník AcmeSoft chce důkaz, že firma pozná nebezpečnou změnu sítě do několika minut a že na ni existuje zapsaná první reakce. Postavíte:

1. Log Analytics workspace `law-sentinel-s01` se zapnutým Microsoft Sentinelem,
2. napojení **Activity logu** předplatného do workspace (diagnostic setting `az2-activity-s01`, data konektoru Azure Activity),
3. analytické pravidlo **AZ2 – NSG otevírá port správy z internetu** (KQL),
4. playbook `logic-az2-incident-comment-s01` (Logic App s managed identity, komentář k incidentu),
5. automation rule, která incidentu přidá tag `az2-nsg-mgmt-port` a spustí playbook,
6. test: pravidlo NSG, které otevírá port 3389 z internetu.

## Cena

Do 1 Kč za celý workshop. Sentinel běží 31 dní ve zkušebním období (10 GB denně zdarma) a tabulka `AzureActivity` se do Sentinelu ingestuje zdarma. Logic App Consumption se platí za provedené akce, akce standardního konektoru stojí 0,000125 USD (Azure Retail Prices API, West Europe, prosinec 2026), tedy desítky běhů stojí méně než haléř. NSG bez VM nic nestojí.

## Časový plán

| Čas | Kroky |
|---|---|
| 10 min | proměnné, 1 workspace a Microsoft Sentinel |
| 10 min | 2 Activity log do workspace, první testovací změna (krok 6 předem) |
| 15 min | 3 dotaz vyzkoušet a založit analytické pravidlo |
| 20 min | 4 playbook a jeho oprávnění, 5 automation rule |
| 15 min | 6 vyvolání incidentu a kontrola v portálu |
| 5 min | úklid |

Celý workshop postaví jeden příkaz, `bash labs/05-workshop2-sentinel/nasad.sh s01` (asi pět minut). Příkazy níže dělají
totéž po krocích a používají stejné názvy, takže `overeni.sh` a `uklid.sh` sedí na obě cesty.

## Krok 1: workspace a Microsoft Sentinel

```bash
az group create -n $RG -l $LOC \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal
az monitor log-analytics workspace create -g $RG -n $LAW -l $LOC --retention-time 90
# zapnutí Microsoft Sentinelu na workspace (onboarding state „default“)
az rest --method put --url "$SI/onboardingStates/default?$API" --body '{"properties":{}}'
```

1. Resource group s povinnými tagy AcmeSoft.
2. Workspace s retencí 90 dní.
3. Zapnutí Sentinelu. Očekávaný výstup je JSON, ve kterém je `"name": "default"`. Zkušební období se zapne samo.

V portálu uvidíte: **Microsoft Sentinel** v seznamu workspace ukazuje `law-sentinel-s01`.

> Pokud se po otevření Sentinelu objeví nabídka nebo přesměrování do **portálu Microsoft Defender** (security.microsoft.com), workspace se připojil k portálu Defender. Kontrolovat můžete v obou portálech, cesty pro portál Defender jsou u kontrol. Azure portál je pro Sentinel podporovaný do 31. 3. 2027.

## Krok 2: Activity log do workspace

Data konektoru **Azure Activity** posílá diagnostic setting na předplatném. Založíte ho přímo:

```bash
az monitor diagnostic-settings subscription create -n az2-activity-$SUF --location $LOC \
  --workspace $WS --logs @sentinel/az/activity-logs.json
```

1. Nastavení leží na předplatném, ne v resource group. Proto ho úklid maže zvlášť.
2. Soubor `activity-logs.json` zapíná všech osm kategorií Activity logu (Administrative, Security, Policy …).

Chyba se slovy „Data sink … is already used“ znamená, že Activity log do vašeho workspace už teče a můžete pokračovat.
Předplatné unese nejvýš pět diagnostic settings, **ve sdíleném předplatném** proto pracujte ve dvojicích. V datech pak
uvidíte i změny ostatních, svoje poznáte podle sloupce `Caller`.

Hned teď udělejte **první testovací změnu z kroku 6** (NSG a pravidlo 3389). Activity log dorazí do workspace za 3 až 20
minut a do té doby budete psát pravidlo.

V portálu uvidíte: **Monitor › Activity log › Export Activity Logs**, nastavení `az2-activity-s01`.

Kontrola dat (rozšíření `log-analytics` se při prvním použití nainstaluje samo):

```bash
CID=$(az monitor log-analytics workspace show -g $RG -n $LAW --query customerId -o tsv)
az monitor log-analytics query -w $CID --analytics-query "$(cat sentinel/kql/azureactivity-kontrola.kql)" -o table
```

Kategorie `Administrative` musí mít záznamy.

## Krok 3: analytické pravidlo

Dotaz z `sentinel/kql/nsg-open-mgmt-port.kql` nejdřív vyzkoušejte **bez řádku** `| where ingestion_time() > ago(10m)`
(jinak uvidíte jen data přijatá v posledních deseti minutách). Testovací změna z kroku 2 by se měla objevit:

```bash
az monitor log-analytics query -w $CID -o table \
  --analytics-query "$(grep -v 'ingestion_time() >' sentinel/kql/nsg-open-mgmt-port.kql)"
```

Pak pravidlo založte. Tělo `sentinel/az/pravidlo-nsg.json` obsahuje celý dotaz včetně řádku s `ingestion_time()`:

```bash
az rest --method put --url "$SI/alertRules/$RULE_ID?$API" --body @sentinel/az/pravidlo-nsg.json
```

1. `kind` **Scheduled**, Severity **Medium**, MITRE ATT&CK **Initial Access** a **Defense Evasion**.
2. Běh každých **5 minut** (`queryFrequency` PT5M), data za posledních **30 minut** (`queryPeriod` PT30M), výstraha při počtu větším než **0**.
3. Entity: Account › FullName = `Caller`; IP › Address = `CallerIpAddress`; Azure resource › ResourceId = `NsgRule`.
4. Všechny řádky jednoho běhu dají jednu výstrahu (`SingleAlert`). Incident se zakládá a výstrahy se stejnými entitami
   se do hodiny slučují do jednoho (`AllEntities`, PT1H).

V portálu uvidíte: Sentinel › **Configuration › Analytics › Active rules** (portál Defender: **Investigation & response ›
Detection › Analytics**), pravidlo `AZ2 – NSG otevírá port správy z internetu` se stavem Enabled.

Proč 5, 10 a 30 minut: pravidlo běží každých pět minut. Lookback 30 minut pokryje Activity log, který dorazil se zpožděním až 20 minut. Filtr `ingestion_time() > ago(10m)` z něj vezme jen nově přijaté záznamy, jinak by se stejná změna hlásila půl hodiny při každém běhu. Okno 10 minut je schválně delší než interval, protože Sentinel spouští pravidla s pětiminutovým zpožděním. Jedna změna tak může vytvořit dvě výstrahy, seskupení podle entit z nich udělá jeden incident.

Proč dotaz čte `responseBody` i `requestbody`: jedna změna NSG zapíše do Activity logu několik záznamů (Start, Accept, Success) a obsah pravidla, tedy port a zdroj, nese jen některý z nich. Dotaz proto bere všechny kromě neúspěšných a řádky sloučí příkazem `summarize`.

Když dotaz v `.kql` změníte, přeneste změnu i do pole `query` v `pravidlo-nsg.json` (v JSON jsou uvozovky a konce řádků escapované).

## Krok 4: playbook a jeho oprávnění

```bash
CONN=$RGID/providers/Microsoft.Web/connections/azuresentinel-$PB
LOGIC=$RGID/providers/Microsoft.Logic/workflows/$PB
# připojení k Sentinelu, které se přihlašuje managed identity
az rest --method put --url "$CONN?api-version=2016-06-01" --body "$(telo pripojeni.json)"
# Logic App se spouštěčem Microsoft Sentinel incident a akcí Add comment to incident (V3)
PID=$(az rest --method put --url "$LOGIC?api-version=2019-05-01" \
  --body "$(telo playbook.json)" --query identity.principalId -o tsv)
# identita playbooku smí psát komentáře k incidentům
az role assignment create --assignee-object-id $PID --assignee-principal-type ServicePrincipal \
  --role "Microsoft Sentinel Responder" --scope $RGID
# Sentinel smí playbooky v resource group spouštět (aplikace Azure Security Insights)
SID=$(az ad sp show --id 98785600-1bb7-4fb9-b9fa-19afe2c8a360 --query id -o tsv)
az role assignment create --assignee-object-id $SID --assignee-principal-type ServicePrincipal \
  --role "Microsoft Sentinel Automation Contributor" --scope $RGID
```

1. Připojení `azuresentinel-logic-az2-incident-comment-s01` má `parameterValueType` **Alternative**, tedy přihlášení
   managed identity bez hesla (Microsoft Learn, Authenticate access with managed identities, Logic Apps Consumption).
2. Playbook dostane system-assigned identitu, příkaz vypíše její `principalId` do proměnné `PID`.
3. Role **Microsoft Sentinel Responder** na `rg-sentinel-s01`. Bez ní skončí akce komentáře chybou 403.
4. Role **Microsoft Sentinel Automation Contributor** pro Sentinel. Totéž v portálu dělá **Playbook permissions**.

V portálu uvidíte: Logic App `logic-az2-incident-comment-s01` › **Logic app designer** se spouštěčem **Microsoft Sentinel
incident** a akcí **Add comment to incident (V3)**, v **Settings › Identity** je System assigned **On**.

## Krok 5: automation rule

```bash
az rest --method put --url "$SI/automationRules/$AUTO_ID?$API" --body "$(telo automation-rule.json)"
```

1. Název `AZ2 – tag a komentář k incidentu NSG`, spouští se při založení incidentu (`Incidents`, `Created`), Order **1**.
2. Podmínka: incident pochází z pravidla `$RULE_ID` (`IncidentRelatedAnalyticRuleIds` › **Contains**).
3. Akce 1 přidá tag `az2-nsg-mgmt-port`, akce 2 spustí playbook `logic-az2-incident-comment-s01`.

Chyba „missing required permissions“ znamená, že role z kroku 4 ještě nepropsala. Počkejte minutu a příkaz opakujte.

V portálu uvidíte: Sentinel › **Configuration › Automation** (portál Defender: **Microsoft Sentinel › Configuration ›
Automation**), pravidlo `AZ2 – tag a komentář k incidentu NSG`.

## Krok 6: vyvolání incidentu a kontrola

```bash
az network nsg create -g $RG -n nsg-test-$SUF -l $LOC
az network nsg rule create -g $RG --nsg-name nsg-test-$SUF -n allow-rdp-internet \
  --priority 100 --direction Inbound --access Allow --protocol Tcp \
  --source-address-prefixes Internet --destination-port-ranges 3389
# druhý pokus po vytvoření pravidla: změňte port na 22 nebo prioritu na 110
az network nsg rule update -g $RG --nsg-name nsg-test-$SUF -n allow-rdp-internet --priority 110
```

1. NSG bez VM nic nestojí a nic neotevírá, slouží jen jako zdroj záznamu v Activity logu.
2. Pravidlo povoluje TCP 3389 ze service tagu `Internet`, přesně to hledá dotaz z kroku 3.
3. Změna priority zapíše do Activity logu nový záznam a vyvolá další výstrahu.

Za 10 až 25 minut se zeptejte na incidenty s tagem z automation rule:

```bash
az rest --method get --url "$SI/incidents?$API" \
  --query "value[?properties.labels[?labelName=='az2-nsg-mgmt-port']].{cislo:properties.incidentNumber, nazev:properties.title, stav:properties.status}" -o table
```

V portálu pak ukažte efekt celého řetězce:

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
- **První změna NSG do workspace nedorazila.** Nastavení z kroku 2 začne posílat data až několik minut po založení,
  změnu udělanou hned po něm může vynechat (zkouška 5. 12. 2026). Udělejte druhý pokus z kroku 6 (změna priority).
- **Dotaz s filtrem `ingestion_time()`** vrátí při ručním spuštění často nulu. Zkoušejte ho bez tohoto řádku jako v kroku 3.
- **Automation rule playbook nespustí**: Sentinel nemá roli Microsoft Sentinel Automation Contributor na `rg-sentinel-s01` (krok 4, bod 4).
- **Běh playbooku skončí 403 Forbidden** v kroku komentáře: identita playbooku nemá roli **Microsoft Sentinel Responder**, nebo ji ještě nepropsala (počkejte 5 minut a v portálu běh opakujte tlačítkem **Resubmit**).
- **Pravidlo nic nenajde, data přitom jsou**: NSG pravidlo má jako zdroj rozsah IP adres nebo port v rozsahu (například `3380-3390`). Spusťte `sentinel/kql/nsg-zmeny-hunting.kql` a podívejte se do sloupců `RequestBody` a `ResponseBody`.
- **Pravidlo založené spolu s NSG** (například šablonou, která má pravidla přímo v NSG) zapíše Activity log jako změnu celé NSG. Tento dotaz ji nehlídá, pravidlo proto vytvořte samostatně podle kroku 6.
- Po připojení k portálu Defender se automation rule může spustit až 10 minut po vytvoření incidentu.
- Přiřazení role **Owner** pravidlem `owner-role-assignment.kql` v tréninku nevyzkoušíte, protože Owner přidělovat nesmíte. Pro test přidejte do seznamu GUID role Reader (`acdd72a7-3385-48ef-bd42-f606fba81ae7`) a přiřaďte Reader své managed identity.

## Úklid

> **Workspace `law-sentinel-s01` ještě nemažte.** Pracuje s ním Mini-lab 7 (KQL, SLO a alerty). Úklid spusťte až po něm, nejlépe na konci kurzu.

Hned po workshopu smažte jen testovací NSG a pravidlo `AZ2 – NSG…` vypněte (stejné tělo s `"enabled": false`):

```bash
az network nsg delete -g $RG -n nsg-test-$SUF
az rest --method put --url "$SI/alertRules/$RULE_ID?$API" \
  --body "$(sed 's/"enabled": true/"enabled": false/' sentinel/az/pravidlo-nsg.json)"
```

Po Mini-labu 7 spusťte úklid. Bez `--provest` jen vypíše, co by smazal:

```bash
bash labs/05-workshop2-sentinel/uklid.sh $SUF
bash labs/05-workshop2-sentinel/uklid.sh $SUF --provest
```

Skript smaže případné přiřazení politiky z průvodce konektoru v portálu a role jeho identity, **diagnostic setting na předplatném**, workspace natrvalo a nakonec celou resource group. Diagnostic setting leží na předplatném, proto samotné smazání resource group nestačí a nastavení by tam zůstalo. V portálu ho uvidíte v **Monitor › Activity log › Export Activity Logs**, příkazem ho najdete a smažete takto:

```bash
az monitor diagnostic-settings subscription list -o table
az monitor diagnostic-settings subscription delete -n az2-activity-$SUF --yes   # z průvodce konektoru v portálu se jmenuje subscriptionToLa
```

## Řešení

### Vše najednou jedním skriptem

Skript postaví celý workshop stejnými příkazy az jako kroky 1 až 6, asi za pět minut. Hodí se, když vám dojde čas,
nebo když chcete porovnat svoje řešení:

```bash
bash labs/05-workshop2-sentinel/nasad.sh $SUF
```

Příkazy `az rest --method put` zdroj se stejným názvem jen přepíšou, skript proto můžete pustit opakovaně i po
vlastních krocích. Activity log, který už do workspace teče, nechá být. Role přidělí, jen když chybí.

Skript používá service principal **Azure Security Insights** (aplikace `98785600-1bb7-4fb9-b9fa-19afe2c8a360`), za který
Sentinel playbooky spouští. Když ho v tenantu nesmíte číst, nastavte v portálu Sentinel › **Configuration › Settings ›
Settings › Playbook permissions** na `rg-sentinel-s01`.

### Varianta jako kód (Terraform)

Stejný řetězec popisuje `sentinel/terraform` (azurerm a azapi, pravidlo a automation rule mají stejná ID jako tělo v
`sentinel/az`). Hodí se, když chcete detekce verzovat a nasazovat pipeline. V Cloud Shellu, kde je Terraform předinstalovaný:

```bash
TFS=${SUF}tf                                   # jiná přípona, příkazy az už zdroje s příponou $SUF založily
export ARM_SUBSCRIPTION_ID=$SUB_ID
az group create -n rg-sentinel-$TFS -l $LOC \
  --tags CostCenter=CC-PLATFORM Owner=platform@acmesoft.example Environment=sandbox Application=internal DataClass=internal
terraform -chdir=sentinel/terraform init
terraform -chdir=sentinel/terraform plan -var suffix=$TFS -var sentinel_principal_id=$SID
terraform -chdir=sentinel/terraform apply -var suffix=$TFS -var sentinel_principal_id=$SID
```

1. Terraform zakládá vše od začátku, ve workspace postaveném příkazy az by skončil chybou „already exists“.
2. `SID` je identita Sentinelu z kroku 4, Terraform jí přidělí roli Automation Contributor.
3. Napojení Activity logu zabere další z pěti míst na předplatném. Variantu proto zkoušejte jen ve vlastním předplatném
   a smažte ji příkazem `terraform -chdir=sentinel/terraform destroy -var suffix=$TFS`.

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
| `AzureActivity` je prázdná ani po 20 minutách | diagnostic setting z kroku 2 chybí, ověřte `az monitor diagnostic-settings subscription list -o table` |
| Pravidlo nic nenajde, data jsou | jiný zdroj nebo port v rozsahu, ověřte `RequestBody` a `ResponseBody` v `nsg-zmeny-hunting.kql` |
| Incident je, tag ani komentář ne | automation rule chybí nebo je vypnutá, `az rest --method get --url "$SI/automationRules?$API"` |
| Playbook se nespustí, tag na incidentu je | Sentinel nemá roli Microsoft Sentinel Automation Contributor na `rg-sentinel-s01` |
| Běh Logic App 403 Forbidden | identita playbooku nemá Microsoft Sentinel Responder |
| Stejná změna zakládá další a další incidenty | chybí filtr `ingestion_time()`, nebo je vypnuté seskupení alertů (Alert grouping) |
| „missing required permissions“ u automation rule | Sentinel ještě nemá roli Automation Contributor na `rg-sentinel-s01`, počkejte minutu a příkaz opakujte |
| `terraform apply` hlásí „already exists … needs to be imported“ | zdroj už založily příkazy az, Terraform zkoušejte s jinou příponou nebo po úklidu |
