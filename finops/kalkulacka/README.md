# Kalkulačka: rezervace, nebo Savings Plan

Postup výpočtu ze slidů kapitoly FinOps, abyste ho mohli zopakovat pro vlastní velikosti VM. Ceny jsou maloobchodní
v USD z veřejného [Azure Retail Prices API](https://learn.microsoft.com/rest/api/cost-management/retail-prices/azure-retail-prices),
region West Europe, Linux, ověřeno **27. 11. 2026**. Vaše smlouva (EA, MCA) může mít jiné ceny; rozhodující je ceník
v Cost Management. Aktuální čísla vám spočítá skript:

```bash
python3 ri-vs-sp.py Standard_D4s_v5                         # jedna VM 24 × 7
python3 ri-vs-sp.py Standard_D2s_v5 --hours 264 --count 6   # vývoj vypínaný na noc a víkend
```

## 1. Vstupní ceny (D4s v5, West Europe, 27. 11. 2026)

| Model | Cena v API | Přepočet na měsíc (730 h) |
|---|---|---|
| Pay-as-you-go | 0,23 USD za hodinu | 0,23 × 730 = **167,90 USD** |
| Savings Plan 1 rok | 0,1748 USD za hodinu | **127,60 USD** |
| Savings Plan 3 roky | 0,1265 USD za hodinu | **92,34 USD** |
| Rezervace 1 rok | 1 243 USD za termín | 1 243 / 12 = **103,58 USD** |
| Rezervace 3 roky | 2 388 USD za termín | 2 388 / 36 = **66,33 USD** |
| Spot | 0,042504 USD za hodinu | **31,03 USD** (bez SLA) |

Sleva = 1 − cena modelu / cena PAYG. Pro D4s v5 vychází rezervace 1 rok 38,3 %, 3 roky 60,5 %, Savings Plan 1 rok
24,0 %, 3 roky 45,0 %, Spot 81,5 %. U paměťové řady E8s v5 dává Savings Plan víc (32,4 % a 52,7 %), u B2s v2 Spot jen 10 %.

## 2. Bod zvratu rezervace

Rezervace se platí za všech 730 hodin, i když VM neběží. Vyplatí se, když:

```
hodiny běhu × cena PAYG  >  cena rezervace za měsíc
podíl hodin  >  103,58 / 167,90 = 61,7 %   (rezervace 1 rok)
podíl hodin  >   66,33 / 167,90 = 39,5 %   (rezervace 3 roky)
```

Vývojová VM běžící 12 h v 22 pracovních dnech (264 h, tedy 36 % hodin) je pod oběma hranicemi: rezervace se jí
nevyplatí, ušetří jí plán vypínání.

## 3. Modelová flotila AcmeSoft (předpoklad kurzu)

| Workload | VM | Pay-as-you-go za měsíc |
|---|---|---|
| E-shop, vyhledávání zboží | 4× D4s v5 Linux, 24 × 7 | 4 × 167,90 = 671,60 |
| Data prod | 2× D8s v5 Linux, 24 × 7 | 2 × 335,80 = 671,60 |
| ERP web | 1× D2s v5 Linux, 24 × 7 | 83,95 |
| ERP prod | 2× E8s v5 Windows, 24 × 7 | 2 × 0,976 × 730 = 1 424,96 |
| Vývoj | 6× D2s v5 Linux, 24 × 7 | 6 × 83,95 = 503,70 |
| **Celkem** | | **3 355,81 USD** |

| Krok | Změna | Měsíčně |
|---|---|---|
| 0 | vše pay-as-you-go | 3 355,81 |
| 1 | Azure Hybrid Benefit pro ERP (cena E8s v5 bez licence 0,608 USD za hodinu) | 2 818,53 |
| 2 | vypínání vývoje na 264 h (6 × 0,115 × 264 = 182,16) | 2 496,99 |
| 3a | rezervace 1 rok pro produkci (414,33 + 414,33 + 51,83 + 547,67) | 1 610,32 |
| 3b | nebo rezervace 3 roky pro produkci (265,33 + 265,28 + 33,17 + 350,61) | 1 096,55 |
| 3c | nebo Savings Plan 3 roky pro produkci (369,38 + 369,38 + 46,17 + 420,23) | 1 387,32 |

Ročně jde o pokles z 40 270 USD na 13 159 USD (3b), tedy o 67 %. Počítá se jen výpočetní výkon VM, bez disků, sítě,
záloh a dalších služeb.

## 4. Pravidla, která výpočet nezachytí

- Rezervace pokrývá jen výpočet, licenci Windows ani SQL Serveru ne; na licenci je Azure Hybrid Benefit.
- Nové rezervace na služby pokryté Savings Planem koupené od 1. 2. 2027 nepůjde vyměnit.
- Rezervaci lze vrátit do 50 000 USD za 12 měsíců; Savings Plan zrušit ani vrátit nelze.
- Azure uplatňuje každou hodinu nejdřív rezervace, potom Savings Plan od služby s největší slevou.
