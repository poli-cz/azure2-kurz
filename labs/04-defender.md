# Mini-lab 4: Defender for Cloud ve vašem předplatném

Kapitola Bezpečnost a compliance, 20 minut. Pracujete jen s bezplatnou vrstvou **Foundational CSPM**, náklad je do **1 Kč** za zdroje z přípravy.

Všechny kroky jsou příkazy az pro Cloud Shell (Bash), portál slouží jen ke kontrole efektu. Mini-lab jen čte, nic nemění.

## Výchozí stav

- Předplatné `AZURE-TRAIN-XX` (dále příklad pro účastníka 01, tedy `AZURE-TRAIN-01` a přípona `-s01`) se zdroji v `rg-defender-s01` (storage account, Key Vault a VNet se subnetem bez NSG). Zdroje prvního dne už smazal úklid, proto je na konci dne 1 zakládá skript z oddílu Příprava.
- Jste Owner své management group `AZ2-s01` a tím i předplatného.
- **Placené plány Defender nezapínejte**, ani na zkušební měsíc. Po 30 dnech se samy změní v placené.

## Předpoklady

- Role **Reader** nebo vyšší na předplatném (máte Owner).
- Registrovaný provider `Microsoft.Security`. Registruje ho lektor den předem, protože první hodnocení a secure score se po registraci objeví až za několik hodin, někdy za celý den. Ověříte ho příkazem `az provider show -n Microsoft.Security --query registrationState -o tsv`.
- Kvóta vCPU není potřeba, cvičení nezakládá žádnou VM.
- V Cloud Shellu nastavte proměnné, všechny příkazy je používají. První řádek načte společné proměnné, přepne `az` na
  vaše předplatné a přejde do kořene repa (po každém otevření Cloud Shellu znovu):

  ```bash
  source ~/azure2-kurz/labs/promenne.sh s01
  SEC=/subscriptions/$SUB_ID/providers/Microsoft.Security   # REST API Defender for Cloud na předplatném
  ```

- Tvar výstupu je u `az rest` daný REST API Defender for Cloud (Microsoft Learn), proto ho mini-lab používá místo
  `az security …` tam, kde vybírá sloupce. Stejné dotazy používá `overeni.sh`.

## Příprava (konec prvního dne)

Defender hodnotí nový zdroj až po několika hodinách. Skript proto spusťte po úklidu prvního dne, za účastníky ho může pustit i lektor:

```bash
bash labs/04-defender/priprava.sh $SUF
```

## Cíl

Najít tři nejdůležitější bezpečnostní nálezy svého předplatného, pochopit jejich nápravu a doložit stav příkazy z Cloud Shellu. Portál použijete jen ke kontrole, že vidíte totéž.

## Časový plán

| Čas | Co |
|---|---|
| 4 min | 1 secure score, 2 plány Defender |
| 7 min | 3 nezdravá doporučení z Azure Resource Graph |
| 5 min | 4 popis a náprava tří nálezů |
| 4 min | 5 kontroly Microsoft cloud security benchmark a kontrola v portálu |

## Krok 1: secure score

```bash
az rest --method get --url "$SEC/secureScores/ascScore?api-version=2020-01-01" --query "properties.score" -o table
```

1. `ascScore` je souhrnné skóre předplatného, sloupce `Current`, `Max` a `Percentage` (podíl z 1).
2. Totéž vrátí `az security secure-scores show -n ascScore`, jen s celým JSON.

Zapište si skóre. V portálu uvidíte: **Microsoft Defender for Cloud › Overview**, Secure score stejného předplatného.

## Krok 2: plány Defender

```bash
az rest --method get --url "$SEC/pricings?api-version=2024-01-01" \
  --query "value[].{plan:name, uroven:properties.pricingTier}" -o table
```

1. Každý řádek je jeden plán (VirtualMachines, StorageAccounts, KeyVaults, CloudPosture …).
2. Úroveň `Free` znamená vypnutý placený plán, `Standard` zapnutý. V tréninku musí být všechny placené plány `Free`.
   Výjimkou jsou `FoundationalCspm` a `Discovery`: jsou bezplatné a mají vždy úroveň `Standard`.

Nic neměňte. Plán by zapnul příkaz `az security pricing create -n <plán> --tier standard`, ten ukazuje jen lektor.
V portálu uvidíte: **Defender for Cloud › Environment settings › vaše předplatné › Defender plans**, placené plány **Off**.

## Krok 3: nezdravá doporučení

```bash
az graph query --first 20 -q "$(grep -v '^//' sentinel/kql/dfc-recommendations.kql)" --query data -o table
```

1. Azure Resource Graph prohledá tabulku `securityresources` a nechá jen nezdravá posouzení (`Unhealthy`).
2. Výsledek sečte podle názvu doporučení a závažnosti, nejčastější nález je nahoře.
3. `--query data` vybere z odpovědi řádky. Bez něj vypíše `-o table` jen jejich počet (`Count`, `Total_records`).

Při prvním spuštění se může doinstalovat rozšíření `resource-graph`, potvrďte `Y`. Výstup vypadá takto, názvy a počty
budete mít vlastní:

```text
Name                                                              Sev     Zdroje
----------------------------------------------------------------  ------  --------
Storage accounts should prevent shared key access                 Medium  2
Subnets should be associated with a network security group        Low     2
```

Bez rozšíření pošle stejný dotaz `az rest`:

```bash
DOTAZ=$(grep -v '^//' sentinel/kql/dfc-recommendations.kql | tr '\n' ' ')
az rest --method post --url "/providers/Microsoft.ResourceGraph/resources?api-version=2021-03-01" \
  --body "{\"subscriptions\":[\"$SUB_ID\"],\"query\":\"$DOTAZ\"}" --query "data[].[sev, zdroje, name]" -o table
```

Vyberte tři nálezy s nejvyšší závažností (High, pak Medium).

## Krok 4: popis a náprava tří nálezů

Pro každý ze tří nálezů nastavte jeho název a spusťte dva příkazy:

```bash
NAZEV="Subnets should be associated with a network security group"   # název z kroku 3
az rest --method get --url "/providers/Microsoft.Security/assessmentMetadata?api-version=2020-01-01" \
  --query "value[?properties.displayName=='$NAZEV'].{popis:properties.description, naprava:properties.remediationDescription}" -o yamlc
az rest --method get --url "$SEC/assessments?api-version=2020-01-01" \
  --query "value[?properties.displayName=='$NAZEV' && properties.status.code=='Unhealthy'].properties.resourceDetails.Id" -o tsv
```

1. Metadata doporučení (katalog Microsoft cloud security benchmark), `popis` říká, proč na tom záleží, `naprava` jak to opravit.
2. Posouzení na vašem předplatném, vypíše ID zdrojů, které doporučení nesplňují. Pole `Id` má v tomto API velké I,
   s malým by dotaz nevrátil nic.

Zapište si u každého nálezu popis, nápravu a dotčené zdroje. V portálu uvidíte: **Defender for Cloud › Recommendations**,
stejné doporučení s částmi **Description**, **Remediation steps** a **Affected resources**.

## Krok 5: Microsoft cloud security benchmark v Azure Policy

Stránka a API **Regulatory compliance** potřebují placený plán Defender, bez něj `az rest` na
`regulatoryComplianceStandards` vrátí chybu „Subscription with no standard pricing bundle“. Stejná norma ale na vašem
předplatném běží jako přiřazení Azure Policy `SecurityCenterBuiltIn` (ASC Default), které Defender for Cloud přidává sám
a zdarma. Její kontroly jsou skupiny politik:

```bash
az policy state summarize --policy-assignment SecurityCenterBuiltIn \
  --query "policyAssignments[0].policyGroups[?results.nonCompliantResources > \`0\`].{kontrola:policyGroupName, zdroje:results.nonCompliantResources}" -o table
KONTROLA=ns-2                     # konec názvu kontroly z prvního sloupce, například ns-2
az policy state list --policy-assignment SecurityCenterBuiltIn --filter "complianceState eq 'NonCompliant'" \
  --query "[?contains(join(',', policyDefinitionGroupNames), '$KONTROLA')].{pravidlo:policyDefinitionReferenceId, zdroj:resourceId}" -o table
```

1. Kontroly normy (například `azure_security_benchmark_v3.0_ns-2`, Network Security), které mají aspoň jeden zdroj
   v nesouladu, a počet takových zdrojů. Najděte doménu s nejvíc nálezy (NS síť, DP ochrana dat, IM identita, LT logy).
2. Pravidla vybrané kontroly a zdroje, které je nesplňují. Uvidíte i storage account a Key Vault z
   `rg-acmesoft-dev-weu-s01`, tedy AcmeSoft z AZURE1.

V portálu uvidíte: **Policy › Compliance › ASC Default (subscription: …)**, záložka **Controls** se stejnými kontrolami.
Stránka **Defender for Cloud › Regulatory compliance** potřebuje placený plán, ten nezapínejte.

**Ve sdíleném předplatném** (záložní varianta, `AZURE-TRAIN-01` pro více účastníků) přidejte do dotazu z kroku 3 před `summarize` řádek `| where id contains 'rg-vase-skupina-s01'` s názvem své resource group a v kroku 4 berte jen zdroje své resource group.

## Hotovo, když

- máte zapsané secure score a tři nálezy s popisem, nápravou a dotčenými zdroji,
- dotaz v Cloud Shellu vrátí tabulku nezdravých doporučení (sloupce `name`, `sev`, `zdroje`) a rozdíl proti počtu
  v portálu **Recommendations** umíte vysvětlit,
- v portálu na stránce **Defender plans** jsou placené plány ve stavu **Off**, stejně jako v kroku 2.

Kontrola skriptem, který jen čte:

```bash
bash labs/04-defender/overeni.sh $SUF
```

## Pasti

- Nový zdroj se v doporučeních objeví až po několika hodinách a secure score se přepočítává zhruba každých osm hodin. Příprava proto běží den předem a nečekejte, že se skóre po opravě změní hned.
- Tlačítko **Fix** u doporučení v portálu skutečně mění zdroj. V mini-labu ho nepoužívejte, opravy patří do kódu nebo do politiky (Workshop 1).
- **Secure score je prázdné nebo „Not applicable“.** Předplatné je nové nebo v něm neběžela příprava. Pracujte s doporučeními na úrovni předplatného (například kontakt pro bezpečnostní výstrahy), nebo s tabulkou v řešení.
- **Příkazy vrací prázdný výsledek.** Ověřte `az account show -o table`, jste nejspíš v jiném předplatném. V portálu zkontrolujte filtr předplatných (ozubené kolo › Directories + subscriptions).
- **Krok 4 nic nevypíše.** Název v `NAZEV` musí přesně odpovídat sloupci `Name` z kroku 3, včetně velkých písmen.
- Do secure score se počítají jen obecně dostupná doporučení z MCSB, doporučení v preview ne.

## Úklid

Skript smaže `rg-defender-s01` z přípravy a omylem zapnuté placené plány vrátí na **Off**. Bez `--provest` skript jen vypíše, co by změnil:

```bash
bash labs/04-defender/uklid.sh $SUF
bash labs/04-defender/uklid.sh $SUF --provest
```

## Řešení

Typické nálezy tréninkového předplatného:

| Nález | Proč | Náprava |
|---|---|---|
| Storage account s povoleným přístupem z veřejné sítě | data dostupná z internetu | Private Endpoint (mini-lab sítě), `publicNetworkAccess: Disabled`, politika Deny |
| Key Vault bez purge protection | smazaný klíč nejde obnovit, CMK nefunguje | `enablePurgeProtection: true`, politika „Key vaults should have deletion protection enabled“ |
| Chybějící diagnostické logy (Key Vault, storage) | bez logů není auditní stopa | diagnostic settings do workspace, politika DeployIfNotExists |
| Subnet bez NSG | chybí základní filtrování provozu | NSG na každém subnetu (kromě speciálních subnetů) |

Proč se počty v portálu a v dotazu liší: portál zobrazuje doporučení seskupená a podle filtrů, Resource Graph vrací každé posouzení zvlášť. Rozdíl dělají i posouzení, která po vytvoření zdroje ještě nedoběhla.

Dotaz z kroku 3 (`sentinel/kql/dfc-recommendations.kql`):

```kusto
securityresources
| where type == 'microsoft.security/assessments'
| extend status = tostring(properties.status.code),
         name = tostring(properties.displayName),
         sev = tostring(properties.metadata.severity)
| where status == 'Unhealthy'
| summarize zdroje = count() by name, sev
| order by zdroje desc
```
