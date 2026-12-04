# Bonus – hybrid, aplikační platforma a Well-Architected

Papírový kvíz a odkazy ke druhé části bonusové kapitoly kurzu AZURE2. V Azure se nic nezakládá. První část kapitoly
o AI ve službě Microsoft Foundry má vlastní lab [labs/10-foundry.md](../labs/10-foundry.md).
Ceny jsou ceníkové v USD z Azure Retail Prices API pro region West Europe, ověřené v listopadu a prosinci 2026.
Před použitím si je ověřte znovu, ceny i stav služeb se mění.

## Co v téhle části je

| Blok | Otázka, na kterou odpovídá | Slidy v decku |
|---|---|---|
| Hybrid a multicloud | Jak spravovat servery v Brně a zdroje v jiných cloudech stejně jako zdroje v Azure? | Azure Arc pro servery v Brně až Který hybridní nástroj zvolit |
| Aplikační platforma | Kde mohou aplikace běžet a kdy opustit virtuální počítače? | Kde mohou aplikace běžet, AKS baseline ve spoke síti |
| Well-Architected | Jak pravidelně ověřit kvalitu architektury? | Kontrola návrhu a provozu e-shopu |

Otázky kvízu jdou místy hlouběji než slidy, odpověď najdete v odkazech na konci stránky.

Aplikace AcmeSoft dnes běží takto: e-shop v App Service, ERP na virtuálních počítačích v Azure s databází v Brně.
App Service nebo kontejnery jsou pro ERP možná budoucí modernizace.

## Papírový kvíz

| | |
|---|---|
| Cíl | ověřit si, co si z bonusové kapitoly pamatujete |
| Čas | 10 minut kvíz, 5 minut kontrola |
| Náklad | 0 Kč, nic se nezakládá |
| Předpoklady | přečtená kapitola, papír a tužka; účet v Azure není potřeba |
| Výstup | deset zapsaných písmen |
| Hotovo, když | máte aspoň osm správných odpovědí |

Postup:

1. Odpovězte zpaměti na všech deset otázek, vždy je správná jedna možnost.
2. Porovnejte odpovědi s oddílem [Řešení](#řešení).
3. U chybné odpovědi otevřete odkaz ke stejnému tématu v oddílu Užitečné odkazy.

Časté chyby: záměna subnetů /23 a /27 (otázka 6), SLA bez zón dostupnosti (otázka 7) a představa, že Azure Arc stojí
paušál (otázka 2).

Skripty `overeni.sh` a `uklid.sh` tu chybí záměrně, protože kvíz v Azure nic nevytváří a není co kontrolovat ani mazat.

### Otázky

1. Jaké spojení potřebuje Azure Connected Machine agent? a) příchozí TCP 3389, b) odchozí TCP 443, c) vždy VPN Gateway
2. Za co se u Arc-enabled servers platí? a) paušál za připojení, b) jen za zapnuté služby, c) za každé rozšíření
3. Po kolika dnech odpojení může stroj v Arc přejít do stavu Expired? a) 7, b) 45, c) 90
4. Jak se účtuje Azure Local? a) za každou VM, b) za fyzické jádro, c) za GB úložiště
5. Který nástroj zrcadlí zdroje AWS do Azure Resource Graphu? a) nativní konektor Defender for Cloud, b) Multicloud connector enabled by Azure Arc, c) Azure Lighthouse
6. Jaký nejmenší subnet potřebuje prostředí Container Apps s workload profiles? a) /23, b) /27, c) /29
7. Jakou SLA má API server AKS v tieru Standard se zónami dostupnosti? a) žádnou, b) 99,9 %, c) 99,95 %
8. Jak se obvykle počítá celkové Advisor score? a) průměr pěti kategorií, b) nejhorší kategorie, c) jen secure score
9. Co Azure Copilot provede bez vašeho potvrzení? a) nic z akcí, b) restart VM, c) přiřazení role
10. Kdy končí podpora Windows Server 2016? a) 13. 10. 2026, b) 12. 1. 2027, c) 31. 12. 2030

## Užitečné odkazy

Hybrid a multicloud
- Azure Arc overview: https://learn.microsoft.com/azure/azure-arc/overview
- Arc-enabled servers: https://learn.microsoft.com/azure/azure-arc/servers/overview
- Síťové požadavky agenta: https://learn.microsoft.com/azure/azure-arc/servers/network-requirements
- Připojení serveru z portálu: https://learn.microsoft.com/azure/azure-arc/servers/onboard-portal
- Azure Arc gateway: https://learn.microsoft.com/azure/azure-arc/servers/arc-gateway
- ESU přes Arc: https://learn.microsoft.com/azure/azure-arc/servers/prepare-extended-security-updates
- ESU pro servery v Azure: https://learn.microsoft.com/windows-server/get-started/extended-security-updates-overview
- Windows Server Management enabled by Azure Arc: https://learn.microsoft.com/azure/azure-arc/servers/windows-server-management-overview
- Ceny Update Manageru pro Arc (FAQ): https://learn.microsoft.com/azure/update-manager/update-manager-faq
- Arc-enabled Kubernetes: https://learn.microsoft.com/azure/azure-arc/kubernetes/overview
- Arc-enabled data services: https://learn.microsoft.com/azure/azure-arc/data/overview
- Azure Local a jeho účtování: https://learn.microsoft.com/azure/azure-local/overview, https://learn.microsoft.com/azure/azure-local/concepts/billing
- Multicloud connector enabled by Azure Arc: https://learn.microsoft.com/azure/azure-arc/multicloud-connector/overview
- Defender for Cloud a AWS: https://learn.microsoft.com/azure/defender-for-cloud/quickstart-onboard-aws
- Defender for Cloud a GCP: https://learn.microsoft.com/azure/defender-for-cloud/quickstart-onboard-gcp

Aplikační platforma
- AKS pricing tiers a SLA: https://learn.microsoft.com/azure/aks/free-standard-pricing-tiers
- AKS Automatic: https://learn.microsoft.com/azure/aks/intro-aks-automatic
- AKS landing zone accelerator: https://learn.microsoft.com/azure/cloud-adoption-framework/scenarios/app-platform/aks/landing-zone-accelerator
- AKS baseline: https://learn.microsoft.com/azure/architecture/reference-architectures/containers/aks/baseline-aks
- Container Apps networking: https://learn.microsoft.com/azure/container-apps/networking
- Container Apps billing: https://learn.microsoft.com/azure/container-apps/billing
- App Service Environment: https://learn.microsoft.com/azure/app-service/environment/overview
- Baseline zónově redundantní webové aplikace: https://learn.microsoft.com/azure/architecture/web-apps/app-service/architectures/baseline-zone-redundant

Well-Architected a Advisor
- Well-Architected Framework: https://learn.microsoft.com/azure/well-architected/what-is-well-architected-framework
- Azure Well-Architected Review: https://learn.microsoft.com/assessments/azure-architecture-review/
- Advisor score: https://learn.microsoft.com/azure/advisor/azure-advisor-score

Azure Copilot
- Přehled: https://learn.microsoft.com/azure/copilot/overview
- Co umí: https://learn.microsoft.com/azure/copilot/capabilities
- Agenti: https://learn.microsoft.com/azure/copilot/agents-preview

Ceny
- Azure Retail Prices API: https://prices.azure.com/api/retail/prices (filtry například `serviceName eq 'Azure Local'`)

## Řešení

1. b) Agent komunikuje jen odchozím spojením na TCP 443; proxy, Arc gateway i Private Link Scope jsou volitelné.
2. b) Řídicí rovina Arc je zdarma, platí se služby jako Defender for Servers, Azure Update Manager nebo Machine configuration.
3. b) Disconnected nastane za 15 až 30 minut bez heartbeatu, Expired po 45 dnech odpojení.
4. b) Pevná sazba za fyzické jádro, počet VM cenu nemění; úrovně L1, L2 a L3 mají různou sazbu.
5. b) Řešení Inventory v multicloud connectoru zrcadlí zdroje AWS a GCP včetně tagů.
6. b) /27; velikost /23 platí pro starší prostředí Consumption only, které nepodporuje UDR.
7. c) 99,95 %; bez zón 99,9 %, tier Free nemá finančně krytou SLA.
8. a) Průměr pěti kategorií, které odpovídají pilířům Well-Architected.
9. a) Copilot i agenti akce jen navrhují, provedou je po potvrzení a s oprávněními uživatele.
10. b) 12. 1. 2027; ESU přes Arc lze nastavit od 3. 8. 2026 a účtuje se od 13. 1. 2027.
