# Mini-lab 1 – návrh předplatných a hierarchie pro AcmeSoft

**Čas:** 10 minut ve dvojici nebo samostatně (2 min čtení, 5 min návrh, 3 min kontrola s řešením). **Cena:** 0 Kč, cvičení je
papírové. **Kapitola:** CAF a Landing Zones. **Navazuje:** Workshop 1 (`labs/02-workshop1-landing-zone.md`),
kde stejný návrh postavíte v Azure.

## Výchozí stav

Nepotřebujete portál ani předplatné, stačí papír, tabule nebo textový editor. Ve sdíleném předplatném
(`AZURE-TRAIN-01` pro více účastníků) cvičení děláte úplně stejně, nic se v Azure nezakládá.

## Předpoklady

- **Role, resource providery, kvóty a region:** žádné, v Azure se nic nezakládá.
- **Volitelná část v portálu** (krok 8) potřebuje jen přihlášení z `labs/00-priprava.md`.
- **Přípona účastníka** (`s01`) se v návrhu nepoužívá. Přidáte ji až ve Workshopu 1, kde musí být názvy management
  groups v celém tenantu jedinečné.

## Zadání

AcmeSoft je česká softwarová firma (asi 120 lidí, sídlo Brno). V kurzu AZURE1 si založila jeden tenant, předplatné
pro Vývojové oddělení s resource groups DEV a PROD, předplatné Interního oddělení s resource group INT a region
West Europe. Teď z toho má být platforma:

- pět produktových týmů: **E-shop**, **ERP**, **Data**, **Mobilní aplikace**, **Interní nástroje**;
- jeden **platformní tým** (3 lidé), který spravuje sdílené služby: síť do Brna, centrální logy, identitu a bezpečnost;
- **e-shop** běží veřejně na internetu, **ERP** je interní a napojené na servery v Brně;
- **data** (databáze a úložiště) jsou dostupná jen přes privátní síť a z interních aplikací;
- **mobilní aplikace** má veřejné API pro zákazníky;
- regulovaný zákazník z finančního sektoru chce audit přístupů, data jen v EU a šifrování klíčem pod kontrolou AcmeSoft;
- vedení chce vidět náklady po týmech a každý tým chce místo na pokusy, které nesmí ohrozit produkci;
- e-shop a ERP mají produkční i vývojové prostředí.

## Cíl

Strom management groups pod Tenant Root Group s předplatnými a jednou větou, proč je každé předplatné tam, kde je.

## Kroky

1. Přečtěte si zadání výše.
2. Nakreslete strom management groups pod **Tenant Root Group**. Začněte mezikořenem firmy (`acmesoft`).
3. Rozhodněte, které skupiny potřebuje platformní tým a které produktové týmy.
4. Ke každé skupině připište předplatná. Použijte vzor `sub-<aplikace>-<prostředí>`, například `sub-eshop-prod`.
   Platformní předplatná pojmenujte `sub-acmesoft-<oblast>`.
5. U každého předplatného napište jednou větou, proč patří do této skupiny. Pomůže vám rozhodovací strom
   „Corp, Online, nebo Sandbox?“ v decku.
6. Vypište tři pravidla, která přiřadíte na mezikořen `acmesoft` (jen seznam, jak se přiřazují, ukáže kapitola Governance).
7. Porovnejte návrh s řešením na konci souboru a s dalším účastníkem.
8. Volitelně se podívejte, kde budete stejný strom ve Workshopu 1 stavět. V portálu otevřete **Management groups** a
   rozbalte `TRAINING` > `AZ2` > `AZ2-s01` (vaše číslo). V Cloud Shellu totéž vypíše příkaz, který nic nemění:

   ```bash
   SUF=s01     # vaše číslo
   az account management-group show --name "AZ2-$SUF" --expand --recurse \
     --query "{skupina:displayName, obsah:children[].displayName}" -o json
   ```

## Očekávaný výstup

Na papíře máte strom se třemi patry pod Tenant Root Group (`acmesoft`, čtyři skupiny pod ní a pod platformou a landing
zones ještě jejich podskupiny; kořen ani předplatná se do hloubky stromu nepočítají), aspoň deset předplatných se zdůvodněním a tři firemní pravidla. Volitelný příkaz z
kroku 8 vypíše `AZ2-s01` a v poli `obsah` vaše předplatné `AZURE-TRAIN-01`. Ve sdíleném předplatném je hodnota `null`.

## Hotovo, když

- platforma má samostatné skupiny a v každé jedno předplatné (identita, správa, konektivita, bezpečnost);
- pod skupinou pro landing zones jsou skupiny Corp a Online, v nich produkční i vývojová předplatná;
- existuje skupina Sandbox a skupina Decommissioned;
- každé předplatné má právě jednu přímou nadřazenou skupinu (zdědí přitom pravidla celé větve nad sebou až ke kořeni);
- žádná skupina neodpovídá prostředí (prod, dev) ani regionu.

Skript `overeni.sh` ani `uklid.sh` tento lab nemá, protože v Azure nic nevzniká. Návrh zkontrolujte podle seznamu
výše a podle řešení. Strom, který postavíte ve Workshopu 1, už ověřuje skript u toho cvičení.

## Časté chyby

- **Skupiny Prod a Dev:** prostředí se oddělují předplatnými ve stejné skupině. Jinak by vývoj měl jiná pravidla
  sítě než produkce a chyby by se objevily až v produkci.
- **ERP v Online:** ERP potřebuje směrovanou síť do Brna přes hub, patří do Corp.
- **Vývoj e-shopu v Sandboxu:** sandbox je izolovaný od firemní sítě a má volnější pravidla. Vývoj má mít stejná
  pravidla jako produkce, proto `sub-eshop-dev` patří vedle `sub-eshop-prod` do Online.
- **Celá platforma v jednom předplatném:** Microsoft doporučuje oddělit správu, konektivitu, identitu a bezpečnost
  kvůli rozdílným rolím, politikám a fakturaci.
- **Skupina pro každý tým:** hierarchie podle organizačního schématu bývá hluboká a při reorganizaci se přestavuje.
  Tým poznáte podle předplatného a tagu `CostCenter`.

## Úklid

Nic, cvičení nic nezakládá.

## Řešení

Cílový návrh AcmeSoft, ze kterého vychází celý kurz:

```
Tenant Root Group
└── acmesoft                      (firemní pravidla: regiony EU, povinné tagy, Defender for Cloud)
    ├── acmesoft-platform         (platformní tým)
    │   ├── acmesoft-identity       → sub-acmesoft-identity
    │   ├── acmesoft-management     → sub-acmesoft-management   (Log Analytics, Automation, Sentinel)
    │   ├── acmesoft-connectivity   → sub-acmesoft-connectivity (hub, firewall, VPN, DNS)
    │   └── acmesoft-security       → sub-acmesoft-security
    ├── acmesoft-landingzones
    │   ├── acmesoft-corp           → sub-erp-prod, sub-erp-dev, sub-data-prod
    │   └── acmesoft-online         → sub-eshop-prod, sub-eshop-dev, sub-mobile-prod
    ├── acmesoft-sandbox            → sub-sandbox-<tým>
    └── acmesoft-decommissioned
```

Zdůvodnění:

| Předplatné | Skupina | Proč |
|---|---|---|
| `sub-acmesoft-identity`, `-management`, `-connectivity`, `-security` | platforma | každá oblast má jiné role, politiky a fakturu |
| `sub-erp-prod`, `sub-erp-dev` | Corp | ERP potřebuje směrovanou síť do Brna přes hub |
| `sub-data-prod` | Corp | data jsou dostupná jen přes privátní síť a z interních aplikací |
| `sub-eshop-prod`, `sub-eshop-dev` | Online | veřejný workload za Front Door, do firemní sítě jen přes firewall |
| `sub-mobile-prod` | Online | veřejné API pro zákazníky |
| `sub-sandbox-<tým>` | Sandbox | pokusy bez firemní sítě a produkčních dat |
| staré předplatné z AZURE1 | Decommissioned | po přesunu workloadů do nových předplatných se zruší |

Tři pravidla na mezikořen `acmesoft`: povolené regiony West Europe a North Europe, povinné tagy (`CostCenter`,
`Owner`, `Environment`, `Application`, `DataClass`) a zapnutý Defender for Cloud. Jak se přiřazují, ukáže kapitola
Governance a Workshop 1.

Interní nástroje cílový návrh zatím nepojmenovává. Pokud potřebují síť do Brna, patří do Corp, pokud
jsou dostupné z internetu, patří do Online. Obě odpovědi jsou správně, pokud jsou zdůvodněné.

Ve Workshopu 1 si stejnou hierarchii postavíte pod svou skupinou `AZ2-sXX` s příponou, tedy `az2-s01-platform`,
`az2-s01-corp` a další, a své předplatné `AZURE-TRAIN-XX` přesunete do své skupiny Corp.
