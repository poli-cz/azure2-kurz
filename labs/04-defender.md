# Mini-lab 4: Defender for Cloud ve vašem předplatném

Kapitola Bezpečnost a compliance, 20 minut. Pracujete jen s bezplatnou vrstvou **Foundational CSPM**, náklad je do **1 Kč** za zdroje z přípravy.

## Výchozí stav

- Předplatné `AZURE-TRAIN-XX` (dále příklad pro účastníka 01, tedy `AZURE-TRAIN-01` a přípona `-s01`) se zdroji v `rg-defender-s01` (storage account, Key Vault a VNet se subnetem bez NSG). Zdroje prvního dne už smazal úklid, proto je na konci dne 1 zakládá skript z oddílu Příprava.
- Jste Owner své management group `AZ2-s01` a tím i předplatného.
- **Placené plány Defender nezapínejte**, ani na zkušební měsíc. Po 30 dnech se samy změní v placené.

## Předpoklady

- Role **Reader** nebo vyšší na předplatném (máte Owner).
- Registrovaný provider `Microsoft.Security`. Registruje ho lektor den předem, protože první hodnocení a secure score se po registraci objeví až za několik hodin, někdy za celý den. Ověříte ho příkazem `az provider show -n Microsoft.Security --query registrationState -o tsv`.
- Kvóta vCPU není potřeba, cvičení nezakládá žádnou VM.
- V Cloud Shellu nastavte `SUF=s01` (vaše číslo) a vyberte předplatné příkazem `az account set --subscription "AZURE-TRAIN-01"`.

## Příprava (konec prvního dne)

Defender hodnotí nový zdroj až po několika hodinách. Skript proto spusťte po úklidu prvního dne, za účastníky ho může pustit i lektor:

```bash
bash labs/04-defender/priprava.sh $SUF
```

## Cíl

Najít tři nejdůležitější bezpečnostní nálezy svého předplatného, pochopit jejich nápravu a ověřit stav i bez portálu dotazem v Azure Resource Graph.

## Časový plán

| Čas | Co |
|---|---|
| 5 min | Overview, secure score, Environment settings |
| 7 min | Recommendations, tři nálezy s nejvíc body |
| 4 min | Regulatory compliance a Microsoft cloud security benchmark |
| 4 min | dotaz v Azure Resource Graph z Cloud Shellu |

## Kroky v portálu

1. Do vyhledávání v portálu napište **Microsoft Defender for Cloud** a otevřete **Overview**. Zapište si **Secure score** svého předplatného (v horní liště zvolte filtr předplatného `AZURE-TRAIN-01`).
2. V levém menu **Management › Environment settings**, rozbalte strom až k předplatnému `AZURE-TRAIN-01` a otevřete ho. Na stránce **Defender plans** ověřte:
   - **Foundational CSPM** je **On** (nejde vypnout),
   - placené plány (Defender CSPM, Servers, Storage, Databases, Key Vault, Resource Manager…) jsou **Off**.
   Nic neměňte a stránku zavřete bez uložení.
3. V levém menu **General › Recommendations**. Filtr **Subscription** nastavte na své předplatné. Seřaďte podle **Risk level** (nebo podle **Max score**, pokud ho vidíte). Otevřete tři nálezy s nejvyšší prioritou a u každého si přečtěte:
   - **Description** (proč na tom záleží),
   - **Remediation steps** (jak to opravit),
   - **Affected resources** (které vaše zdroje to jsou).
4. V levém menu **Cloud Security › Regulatory compliance**. Vyberte **Microsoft cloud security benchmark** a najděte doménu s nejvíc nezdravými kontrolami (například Network Security nebo Data Protection). Rozbalte jednu kontrolu a podívejte se, kterým politikám Azure Policy odpovídá.
5. Otevřete **Cloud Shell** (Bash) a spusťte dotaz z repa:

   ```bash
   cd ~/azure2-kurz   # repo naklonované podle labs/00-priprava.md
   az graph query --first 20 -q "$(grep -v '^//' sentinel/kql/dfc-recommendations.kql)" -o table
   ```

   Při prvním spuštění se může doinstalovat rozšíření `resource-graph`, potvrďte `Y`. Výstup vypadá takto, názvy a počty budete mít vlastní:

   ```text
   Name                                                              Sev     Zdroje
   ----------------------------------------------------------------  ------  --------
   Storage accounts should prevent shared key access                 Medium  2
   Subnets should be associated with a network security group        Low     2
   ```

   Bez rozšíření pošle stejný dotaz `az rest`:

   ```bash
   SUB_ID=$(az account show --query id -o tsv)
   DOTAZ=$(grep -v '^//' sentinel/kql/dfc-recommendations.kql | tr '\n' ' ')
   az rest --method post --url "/providers/Microsoft.ResourceGraph/resources?api-version=2021-03-01" \
     --body "{\"subscriptions\":[\"$SUB_ID\"],\"query\":\"$DOTAZ\"}" --query "data[].[sev, zdroje, name]" -o table
   ```

**Ve sdíleném předplatném** (záložní varianta, `AZURE-TRAIN-01` pro více účastníků) filtrujte v portálu svou resource group a do dotazu přidejte před `summarize` řádek `| where id contains 'rg-vase-skupina-s01'` s názvem své resource group.

## Hotovo, když

- máte zapsané secure score a tři nálezy s postupem nápravy,
- dotaz v Cloud Shellu vrátí tabulku nezdravých doporučení (sloupce `name`, `sev`, `zdroje`) a rozdíl proti počtu
  v portálu umíte vysvětlit,
- na stránce **Defender plans** jsou placené plány ve stavu **Off**.

Kontrola skriptem, který jen čte:

```bash
bash labs/04-defender/overeni.sh $SUF
```

## Pasti

- Nový zdroj se v doporučeních objeví až po několika hodinách a secure score se přepočítává zhruba každých osm hodin. Příprava proto běží den předem a nečekejte, že se skóre po opravě změní hned.
- Tlačítko **Fix** u doporučení skutečně mění zdroj. V mini-labu ho nepoužívejte, opravy patří do kódu nebo do politiky (Workshop 1).
- **Secure score je prázdné nebo „Not applicable“.** Předplatné je nové nebo v něm neběžela příprava. Pracujte s doporučeními na úrovni předplatného (například kontakt pro bezpečnostní výstrahy), nebo s tabulkou v řešení.
- **Nevidíte své předplatné.** V nastavení portálu (ozubené kolo › Directories + subscriptions) je zapnutý filtr předplatných.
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

Dotaz z kroku 5 (`sentinel/kql/dfc-recommendations.kql`):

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
