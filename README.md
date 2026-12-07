# AZURE2 – Azure: pokročilý návrh a správa podnikové architektury

Materiály ke cvičením kurzu AZURE2 (ICT Pro, lektor Ing. Jan Polišenský). Celý kurz staví jednu platformu pro
fiktivní firmu **AcmeSoft** (česká softwarová firma, asi 120 lidí, sídlo Brno): landing zone, governance,
síť hub-spoke, bezpečnost, infrastrukturu jako kód, provoz, náklady a obnovu po havárii.

Každé cvičení má zadání v `labs/` (výchozí stav, cíl, kroky v portálu, alternativa v Cloud Shellu, „Hotovo, když“,
pasti, úklid a na konci oddíl **Řešení**) a kód v tematické složce.

## Mapa cvičení podle programu

| Den | Čas | Modul | Cvičení | Kód |
|---|---|---|---|---|
| 1 | 9:00 | Úvod | [00 Příprava: přihlášení, MFA, Cloud Shell](labs/00-priprava.md) | – |
| 1 | 9:30 | CAF a Landing Zones | [01 Návrh landing zone pro AcmeSoft](labs/01-navrh-landing-zone.md) (papírový) | – |
| 1 | ve výkladu | Governance | [Mini-lab 2: šablona, přiřazení a náprava](labs/02-minilab2-sablona-prirazeni.md) | [`landing-zone/policies/`](landing-zone/policies/) |
| 1 | 13:00 | Governance | [02 Workshop 1: Landing Zone a policy baseline](labs/02-workshop1-landing-zone.md) | [`landing-zone/`](landing-zone/) |
| 1 | 15:15 | Pokročilý networking | [03 Hub-spoke a Private Link](labs/03-hub-spoke-private-link.md) | [`hub-spoke/cli/`](hub-spoke/cli/) |
| 2 | 9:00 | Bezpečnost a compliance | [04 Defender for Cloud](labs/04-defender.md) | – |
| 2 | 10:45 | Bezpečnost a compliance | [05 Workshop 2: Sentinel detekce a playbook](labs/05-workshop2-sentinel.md) | [`sentinel/`](sentinel/) |
| 2 | 14:15 | Provoz a observabilita | [07 KQL, SLO a alerty](labs/07-kql-slo-alerty.md) | [`kql/`](kql/), [`observability/`](observability/) |
| 2 | 15:15 | FinOps | [08 Náklady pod kontrolou](labs/08-finops.md) | [`finops/`](finops/) |
| 2 | 16:00 | DR a odolnost | [09 Chaos Studio a výpočet RTO a RPO](labs/09-chaos-dr.md) | [`dr/`](dr/) |
| 2 | 16:50 (rezerva) | IaC a automatizace | [06 Hub-spoke z kódu a pipeline](labs/06-iac-hub-spoke-pipeline.md) (volitelný) | [`hub-spoke/`](hub-spoke/), [`pipelines/`](pipelines/), [`policy-as-code/`](policy-as-code/) |
| – | rezerva | Bonus | [10 Asistent podpory v Microsoft Foundry](labs/10-foundry.md) (volitelný) | [`labs/10-foundry/`](labs/10-foundry/) |
| – | rezerva | Bonus | [Arc, aplikační platforma, Well-Architected, kvíz](bonus/README.md) | – |

## Prezentace

Celý deck kurzu je v [`prezentace/AZURE2.pdf`](prezentace/AZURE2.pdf) (311 slidů). Text i příkazy `az` z něj jde
kopírovat. Stažení přímo do Cloud Shellu: je součástí `git clone` výše, nebo jen PDF:

```bash
curl -LO https://github.com/poli-cz/azure2-kurz/raw/main/prezentace/AZURE2.pdf
```

## Jak začít (Cloud Shell)

Nic se neinstaluje. V portálu Azure otevřete **Cloud Shell** (ikona terminálu v horní liště), zvolte **Bash**
a „No storage account required“. Pak:

```bash
git clone https://github.com/poli-cz/azure2-kurz
source ~/azure2-kurz/labs/promenne.sh s01        # vaše číslo účastníka, po každém otevření Cloud Shellu znovu
```

`labs/promenne.sh` nastaví společné proměnné všech cvičení (přípona, předplatné, region, skupiny, povinné tagy),
přepne `az` na vaše předplatné `AZURE-TRAIN-XX` a přejde do složky repa. Nic nezakládá.

V Cloud Shellu jsou az CLI, Bicep, Terraform a git. Podrobně v [labs/00-priprava.md](labs/00-priprava.md).

## Pravidla cvičení

- Ke všem názvům přidejte svou příponu, například `-s01`. Management groups mají v tenantu jedinečné ID,
  proto `az2-s01-platform`, `az2-s01-corp` atd.
- Region **West Europe**, obnova a DR **North Europe**. Jiné regiony tréninkové prostředí odmítne.
- Virtuální stroje jen **Standard_B2s_v2** s volbou „No infrastructure redundancy required“.
- Testy uvnitř VM spouštějte přes **Run command** v portálu. Nové subnety nemají výchozí odchozí přístup do internetu.
- Drahé a celofiremní služby (Azure Firewall, VPN Gateway, ExpressRoute, Front Door s WAF, PIM, Conditional
  Access, placené plány Defender for Cloud) ukazuje lektor, cvičení k nim jsou papírová.

## Ceny a úklid

Cvičení používají levné služby. Nejdražší položkou je virtuální stroj B2s_v2 (řádově desetiny eura za hodinu),
Private Endpoint a Log Analytics stojí řádově centy za dobu cvičení. Microsoft Sentinel běží ve zkušebním období.
Každý soubor v `labs/` končí oddílem **Úklid**; po samostatném labu smažte jeho resource group:

```bash
az group delete -n rg-hub-s01 --yes --no-wait
```

Ve vlastním (ne tréninkovém) předplatném hlídejte náklady budgetem a vše po cvičení smažte.

## Kontrola a úklid cvičení

Cvičení v Azure mají vedle zadání složku se skripty. Pouští se z kořene repa s vaší příponou:

| Skript | Co dělá |
|---|---|
| `labs/<cvičení>/overeni.sh s01` | jen čte a ke každému bodu zadání vypíše OK nebo CHYBA s radou |
| `labs/<cvičení>/nasad.sh s01` | postaví hotové řešení jedním během, když vám dojde čas |
| `labs/<cvičení>/uklid.sh s01` | vypíše, co by smazal; s `--provest` smaže zdroje cvičení |
| `labs/vse.sh` | totéž pro všechna cvičení najednou, hlavně pro lektora |

Papírová cvičení (01 a kvíz k bonusu) a příprava nic nezakládají, skripty proto nemají všechny. Cvičení 07 používá workspace
z cvičení 05, úklid cvičení 05 proto pusťte až po cvičení 07.

Když repo na GitHubu není dostupné, dostanete od lektora zip. V Cloud Shellu ho nahrajte přes **Manage files** → **Upload**
a rozbalte příkazem `unzip azure2-kurz.zip`.

## Kontrola kódu

`tools/check.sh <složka>` ověří Bicep (build), Terraform (validate), JSON, YAML a pravidla conftest v Dockeru:

```bash
tools/check.sh landing-zone
tools/check.sh            # celé repo
```

## Licence a zdroje

Diagramy a fakta vycházejí z dokumentace Microsoft Learn. Zadání a kód smíte použít ve vlastní práci.
