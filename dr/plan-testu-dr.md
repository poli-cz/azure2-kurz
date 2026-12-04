# Plán testů DR – AcmeSoft (šablona na rok)

Plán vychází z doporučení Well-Architected Framework (pilíř Reliability, RE:09): tabletop cvičení, zkoušky
v neprodukčním prostředí a cvičení v produkci. Jen cvičení v produkci prokáže, že plán splní RTO a RPO; ostatní testy
ho připravují a snižují jeho riziko. Každý postup nejdřív projděte v předprodukci.

## Typy testů

| Test | Co ověří | Prostředí | Četnost | Doklad |
|---|---|---|---|---|
| Tabletop cvičení | role, rozhodování o vyhlášení DR, komunikace, aktuálnost runbooku | papír, war room | čtvrtletně | zápis, úpravy runbooku |
| Chaos testy (Chaos Studio, experimenty nebo scénáře) | chování aplikace při poruše závislosti (DNS, Entra ID, Key Vault, zóna, databáze) | předprodukce | měsíčně a před velkým vydáním | záznam běhu (History nebo Scenario report), metriky aplikace |
| Obnova ze zálohy | čitelnost záloh a doba obnovy | izolovaná resource group | měsíčně, vzorek aplikací | úloha obnovy, kontrola dat |
| Testovací failover | Site Recovery (Test failover do izolované VNet), planned failover Azure SQL a úložiště | izolovaná VNet, předprodukce | čtvrtletně | časy kroků proti RTO |
| Plné DR cvičení | celý runbook, skutečné RTO a RPO | produkce, ohlášené okno | ročně | protokol pro regulovaného zákazníka |

## Kalendář (vzor)

| Měsíc | Testy |
|---|---|
| leden | tabletop (scénář výpadek West Europe), obnova ze zálohy ERP |
| únor | chaos DNS Outage a Key Vault Public Endpoint Outage v předprodukci e-shopu |
| březen | testovací failover ERP (Site Recovery), planned failover Azure SQL v předprodukci |
| duben | tabletop (ransomware a smazané zálohy), obnova ze zálohy interních nástrojů |
| květen | chaos Compute Zone Down + SQL DB Failover v předprodukci |
| červen | testovací failover ERP, obnova úložiště z Cross Region Restore |
| červenec | tabletop (výpadek identity), obnova ze zálohy e-shopu |
| srpen | chaos scénáře před sezónou e-shopu |
| září | testovací failover ERP a e-shopu v předprodukci |
| říjen | **plné DR cvičení v produkci** (ohlášené okno, regulovaný zákazník informován) |
| listopad | chaos scénáře před Black Friday, obnova ze zálohy |
| prosinec | testovací failover ERP, vyhodnocení roku, aktualizace RTO a RPO s vedením |

## Protokol z testu (minimum)

- datum, typ testu, prostředí, kdo řídil a kdo se účastnil;
- hypotéza nebo očekávaný výsledek;
- naměřené časy kroků a celkové RTO, zjištěné RPO;
- odchylky od runbooku a jejich příčina;
- úkoly s vlastníkem a termínem;
- přílohy: záznam běhu z Chaos Studia, úlohy Site Recovery a Azure Backup, metriky aplikace.

## Pravidla bezpečnosti testů

- Identita experimentu nebo workspace má role jen na testované zdroje. Scope workspace omezte na testovanou resource
  group a citlivé zdroje chraňte přes resource exclusions.
- Každý běh má vlastníka, který ho může zrušit (**Stop** u experimentu, **Cancel** u scénáře).
- Testy v produkci jen v ohlášeném okně a s připraveným návratem.
