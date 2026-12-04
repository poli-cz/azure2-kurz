# Mini-lab 3 – Hub-spoke a Private Link

**Čas:** 40 minut (Den 1, kapitola Pokročilý networking).
**Cena:** kolem 0,22 USD za hodinu, tedy řádově 5 Kč (orientační kurz 21 Kč za dolar). Počítá se ze dvou VM
Standard_B2s_v2 po 0,096 USD, jejich disků a Private Endpointu za 0,01 USD za hodinu. DNS zóna přidá 0,50 USD za měsíc
(Azure Retail Prices API, West Europe, prosinec 2026). Zapomenutý lab stojí kolem 110 Kč denně, proto ho na konci smažte.

Kód k cvičení je ve složce [`hub-spoke/cli/`](../hub-spoke/cli/README.md). Ve všech názvech nahraďte `s01` svou příponou.

## Výchozí stav

- Máte své předplatné `AZURE-TRAIN-XX` (nebo sdílené `AZURE-TRAIN-01`), region West Europe.
- Ve sdíleném předplatném pracujete jen ve své resource group `rg-net-lab-s01`.
- Nové subnety jsou ve výchozím stavu privátní, VM tedy nemají přístup do internetu. Testy uvnitř VM spouštíte
  přes **Run command** v portálu, SSH ani veřejná IP nejsou potřeba.
- Azure Firewall a VPN Gateway jsou jen ukázka lektora (Firewall Standard, Premium a VPN Gateway blokuje pojistka
  na MG AZ2). Route tables na firewall bez firewallu nemají smysl, proto je lab nezakládá.
- Pokud platí vaše iniciativa z Workshopu 1, dávejte zdrojům povinné tagy AcmeSoft a nepřidávejte veřejné IP.
- Ve sdíleném předplatném je kvóta 10 vCPU řady Bsv2 společná, tedy nejvýš 5 VM Standard_B2s_v2 pro všechny.
  Lab zakládá dvě VM, proto VM (krok 4) a testy dělají jen dvě skupiny určené lektorem, ostatní postaví sítě
  a Private Endpoint a testy sledují u nich.

## Předpoklady

| Co | Jak to ověřit v Cloud Shellu |
|---|---|
| role **Owner** nebo **Contributor** na předplatném (ve sdílené variantě na vlastní resource group) | `az role assignment list --assignee $(az ad signed-in-user show --query id -o tsv) --all --include-groups -o table` |
| zaregistrované providery `Microsoft.Network`, `Microsoft.Compute` a `Microsoft.Storage` | `az provider show -n Microsoft.Compute --query registrationState -o tsv` vrátí `Registered` |
| volné 4 vCPU řady Bsv2 ve West Europe (limit je 10) | `az vm list-usage -l westeurope --query "[?name.value=='standardBsv2Family'].{limit:limit, pouzito:currentValue}" -o table` |
| region **West Europe** | v North Europe je kvóta řady Bsv2 nulová a VM tam nevznikne |

Nezaregistrovaný provider zapnete příkazem `az provider register -n Microsoft.Compute`, trvá to několik minut.

VM zakládejte vždy **bez zóny** (v portálu **No infrastructure redundancy required**, v CLI bez parametru `--zone`).
Část zón je pro velikost Standard_B2s_v2 zablokovaná a v každém předplatném jde o jiné.

## Cíl

Postavíte zmenšenou síť AcmeSoft a ověříte dvě vlastnosti, na kterých stojí celý návrh:

1. hub `vnet-hub-weu-s01` (10.0.0.0/22) a dva spoky, ERP `vnet-erp-prod-weu-s01` (10.1.0.0/16) a e-shop
   `vnet-eshop-prod-weu-s01` (10.2.0.0/16), propojené peeringem jen s hubem;
2. **peering je netranzitivní**, VM ve spoku ERP nedosáhne na VM ve spoku e-shop;
3. storage account bez veřejného přístupu je dostupný jen přes **Private Endpoint** a jen tam, kde se jeho název
   přeloží přes privátní DNS zónu na privátní IP;
4. v bonusu uvidíte, že správné DNS nestačí, když k endpointu nevede trasa.

## Časový plán

| Minuty | Co děláte |
|---|---|
| 0–8 | resource group, tři VNet s privátními subnety |
| 8–13 | peering hub ↔ ERP a hub ↔ e-shop |
| 13–18 | dvě VM (vznikají na pozadí, mezitím pokračujte) |
| 18–28 | storage account, Private Endpoint a privátní DNS zóna |
| 28–38 | testy přes Run command a efektivní trasy |
| 38–40 | úklid nebo zastavení VM |

Celý lab postaví a zkontroluje jeden příkaz, `bash hub-spoke/cli/vse.sh s01` (asi 15 minut).
Kdo chce ušetřit čas jen částečně, pustí v Cloud Shellu `bash 01-site.sh s01` a `bash 02-vm.sh s01` (kroky 1 až 4) a v portálu udělá jen kroky 5 a 6.

## Kroky v portálu

### 1. Resource group

1. **Resource groups** → **+ Create**. **Resource group** `rg-net-lab-s01`, **Region** `(Europe) West Europe`.
2. Na kartě **Tags** vyplňte `CostCenter` = `CC-PLATFORM`, `Owner` = `platform@acmesoft.example`, `Environment` = `sandbox`, `Application` = `internal`,
   `DataClass` = `internal`. **Review + create** → **Create**.

### 2. Tři virtuální sítě

Pro každou síť: **Virtual networks** → **+ Create**.

| Karta | Hub | Spoke ERP | Spoke e-shop |
|---|---|---|---|
| Basics, **Virtual network name** | `vnet-hub-weu-s01` | `vnet-erp-prod-weu-s01` | `vnet-eshop-prod-weu-s01` |
| IP addresses, adresní prostor | `10.0.0.0/22` | `10.1.0.0/16` | `10.2.0.0/16` |
| IP addresses, subnety | `snet-shared` 10.0.2.0/24 | `snet-app` 10.1.1.0/24, `snet-pep` 10.1.2.0/24 | `snet-app` 10.2.1.0/24 |

- Výchozí subnet `default` smažte nebo přejmenujte (ikona tužky), adresní prostor upravte přímo v tabulce.
- U každého subnetu nechte zaškrtnuté **Enable private subnet (no default outbound access)**.
- Na kartě **Security** nic nezapínejte (Bastion, Firewall a DDoS jsou v tomto cvičení vypnuté).

### 3. Peering hub ↔ spoke

1. Otevřete `vnet-hub-weu-s01` → **Settings** → **Peerings** → **+ Add**.
2. **Remote virtual network summary**: **Peering link name** `peer-erp-to-hub`, **Virtual network** `vnet-erp-prod-weu-s01`.
   Nechte zaškrtnuté **Allow 'vnet-erp-prod-weu-s01' to access 'vnet-hub-weu-s01'**.
3. **Local virtual network summary**: **Peering link name** `peer-hub-to-erp`, opět povolený přístup.
   Zaškrtněte i **Allow … to receive forwarded traffic** na obou stranách (pro budoucí firewall). **Add**.
4. Totéž pro e-shop (`peer-eshop-to-hub` a `peer-hub-to-eshop`).
5. V seznamu **Peerings** musí mít oba záznamy **Peering status** `Connected`.

Mezi spoky ERP a e-shop peering **nezakládejte**.

### 4. Dvě testovací VM

**Virtual machines** → **+ Create** → **Azure virtual machine**, dvakrát:

| Pole | vm-erp-s01 | vm-eshop-s01 |
|---|---|---|
| **Availability options** | No infrastructure redundancy required | totéž |
| **Image** | Ubuntu Server 24.04 LTS – x64 Gen2 | totéž |
| **Size** | Standard_B2s_v2 | totéž |
| **Authentication type** | SSH public key, **Generate new key pair** | totéž |
| **Public inbound ports** | None | None |
| Networking, **Virtual network** / **Subnet** | `vnet-erp-prod-weu-s01` / `snet-app` | `vnet-eshop-prod-weu-s01` / `snet-app` |
| Networking, **Public IP** | None | None |
| Networking, **NIC network security group** | Basic, bez příchozích portů | totéž |

Stažený privátní klíč nebudete potřebovat. VM se zakládá několik minut, mezitím pokračujte krokem 5.

### 5. Storage account s Private Endpointem

1. **Storage accounts** → **+ Create**. **Storage account name** `stlabs01` a několik vlastních znaků (jen malá
   písmena a číslice, celkem nejvýš 24 znaků), **Region** West Europe, **Primary service** nevybírejte,
   **Performance** Standard, **Redundancy** LRS.
2. Karta **Networking**: **Public network access** `Disabled`. V části **Private endpoint** zvolte **+ Add private endpoint**:
   **Name** `pep-stlabs01…`, **Storage sub-resource** `blob`, **Virtual network** `vnet-erp-prod-weu-s01`,
   **Subnet** `snet-pep`, **Integrate with private DNS zone** `Yes`, zóna `privatelink.blob.core.windows.net`
   (nová, v `rg-net-lab-s01`). **OK**.
3. **Review + create** → **Create**.
4. Po nasazení otevřete **Private DNS zones** → `privatelink.blob.core.windows.net`:
   - **Recordsets** obsahuje záznam A s názvem vašeho účtu a IP z 10.1.2.0/24 (typicky 10.1.2.4);
   - **DNS Management** → **Virtual Network Links** obsahuje link na `vnet-erp-prod-weu-s01`. Přidejte ještě link na hub
     (**+ Add**, **Link name** `link-hub`, **Virtual network** `vnet-hub-weu-s01`, bez auto-registrace).

### 6. Testy

Run command spustíte takto: VM → **Operations** → **Run command** → **RunShellScript**, vložte příkaz, **Run**. Výsledek se objeví
asi za minutu. Na jedné VM běží vždy jen jeden Run command.

| Test | Kde | Příkaz | Očekávaný výsledek |
|---|---|---|---|
| A | vm-erp-s01 | `ping -c 3 -W 2 10.2.1.4` | `100% packet loss` |
| B | síťové rozhraní vm-erp-s01 → **Help** → **Effective routes** | – | trasa 10.0.0.0/22 s typem `VNet peering`, trasa na 10.2.0.0/16 chybí |
| C | vm-erp-s01 | `nslookup <účet>.blob.core.windows.net` | CNAME `<účet>.privatelink.blob.core.windows.net` a adresa 10.1.2.x |
| D | vm-erp-s01 | `nc -zvw 5 <účet>.blob.core.windows.net 443` | `Connection to … 443 port [tcp/https] succeeded!` |
| E | vm-eshop-s01 | oba příkazy z C a D | veřejná IP služby a po 5 s chyba spojení |

Alternativa k testu B: **Network Watcher** → **Next hop**, zdroj `vm-erp-s01`, **Source IP** 10.1.1.4,
**Destination IP** 10.2.1.4. Výsledek **Next hop type** `None`.

### 7. Bonus: DNS bez trasy

Přidejte v zóně `privatelink.blob.core.windows.net` link i na `vnet-eshop-prod-weu-s01` a zopakujte test E.
`nslookup` teď vrátí 10.1.2.x, `nc` ale dál selže. Proč, odpovídá oddíl Řešení.

## Alternativa v Cloud Shellu

```bash
git clone https://github.com/poli-cz/azure2-kurz ~/azure2-kurz     # pokud ještě nemáte (labs/00-priprava.md)
cd ~/azure2-kurz/hub-spoke/cli
bash 01-site.sh s01
bash 02-vm.sh s01
bash 03-private-link.sh s01
bash 04-testy.sh s01
bash 05-bonus-dns-link.sh s01   # volitelně
```

Nebo všechno najednou včetně kontroly a testů příkazem `bash vse.sh s01`.

## Hotovo, když

- `ping` z `vm-erp-s01` na 10.2.1.4 končí `100% packet loss` a efektivní trasy NIC nemají trasu na 10.2.0.0/16;
- `nslookup` z `vm-erp-s01` vrací CNAME `privatelink` a privátní adresu z 10.1.2.0/24;
- `nc` z `vm-erp-s01` na port 443 účtu hlásí `succeeded!`;
- `nslookup` z `vm-eshop-s01` (bez DNS linku) vrací veřejnou adresu a `nc` selže.

Nastavení za vás zkontroluje skript, který jen čte. U každého bodu vypíše `OK`, nebo `CHYBA` s radou:

```bash
cd ~/azure2-kurz
bash labs/03-hub-spoke-private-link/overeni.sh s01
```

Když VM zakládá jiná skupina, skript kontrolu tras přeskočí a ostatní body ověří.

## Pasti

- **Run command skončí bez výstupu nebo dlouho visí.** Microsoft pro vrácení výsledku uvádí odchozí spojení na port 443
  a VM v tomto labu do internetu nevidí. Počkejte nejdřív pět minut. Když výstup nepřijde, použijte místo testu A
  **Network Watcher** → **Next hop**, místo testu B **Effective routes** a místo testu C záznam A v privátní DNS zóně.
  Všechny tři kontroluje i `overeni.sh`.
- **`SkuNotAvailable` u VM.** Vybrali jste zónu nebo jinou velikost. Zvolte **No infrastructure redundancy required** a Standard_B2s_v2.
- **`QuotaExceeded` u VM.** V předplatném už běží pět VM řady Bsv2. Smažte nepotřebné, nebo sledujte testy u jiné skupiny.

- **Název storage accountu je obsazený.** Musí být jedinečný v celém Azure. Přidejte další znaky.
- **Run command visí.** První běh na nové VM trvá déle, než se nastartuje agent. Počkejte, až VM ukazuje stav
  `Running` a v **Properties** je **Agent status** `Ready`.
- **`nslookup` z ERP vrací veřejnou IP.** Při vytváření endpointu nebyla zapnutá integrace s DNS zónou, nebo zóna
  nemá link na `vnet-erp-prod-weu-s01`. Doplňte link a záznam A (**+ Record set**, typ A, IP endpointu).
- **Peering je ve stavu `Initiated`.** Chybí druhá strana. Portál zakládá obě, CLI vyžaduje dva příkazy.
- **`RequestDisallowedByPolicy`.** Zdroj porušil region (jen West Europe a North Europe) nebo zákaz veřejné IP
  (přiřazení `corp-deny-pip` na `az2-s01-corp`), nejčastěji když průvodce VM nabídne novou veřejnou IP. Lab je
  postavený bez veřejné IP a bez NAT Gateway, přiřazení proto nechte zapnuté a u VM zvolte **Public IP** `None`.
- **`apt install` ve VM nefunguje.** Subnet je privátní a VM nemá cestu do internetu. Pro test to nevadí,
  `ping`, `nslookup` a `nc` jsou v Ubuntu už nainstalované.

## Úklid

```bash
cd ~/azure2-kurz
bash labs/03-hub-spoke-private-link/uklid.sh s01              # jen vypíše, co by smazal
bash labs/03-hub-spoke-private-link/uklid.sh s01 --provest    # smaže resource group rg-net-lab-s01
```

Pokud chcete výsledek ukázat ještě zítra, VM aspoň zastavte (**Stop**, stav `Stopped (deallocated)`), platit pak
budete jen disky a endpoint. Ve sdíleném předplatném smažte svou `rg-net-lab-s01`. Pokud ji ale založil lektor
a máte roli jen na ní, smažte jen zdroje v ní (VM, disky, síťová rozhraní, endpoint, sítě, zónu, storage)
a skupinu nechte, `uklid.sh --provest` ani `99-uklid.sh` v tom případě nespouštějte.

## Řešení

Očekávané výstupy (`stlabs01a1b2c3` je příklad názvu účtu):

```text
# test A, vm-erp-s01
3 packets transmitted, 0 received, 100% packet loss, time 2050ms

# test B, efektivní trasy NIC vm-erp-s01 (výběr)
Source   State   Address Prefix   Next Hop Type
Default  Active  10.1.0.0/16      VnetLocal
Default  Active  10.0.0.0/22      VNetPeering
Default  Active  10.0.0.0/8       None
Default  Active  0.0.0.0/0        Internet

# test C a D, vm-erp-s01
stlabs01a1b2c3.blob.core.windows.net  canonical name = stlabs01a1b2c3.privatelink.blob.core.windows.net.
Name:   stlabs01a1b2c3.privatelink.blob.core.windows.net
Address: 10.1.2.4
Connection to stlabs01a1b2c3.blob.core.windows.net (10.1.2.4) 443 port [tcp/https] succeeded!

# test E, vm-eshop-s01
stlabs01a1b2c3.blob.core.windows.net  canonical name = stlabs01a1b2c3.privatelink.blob.core.windows.net.
stlabs01a1b2c3.privatelink.blob.core.windows.net  canonical name = blob.<cluster>.store.core.windows.net.
Address: <veřejná IP>
nc: connect to stlabs01a1b2c3.blob.core.windows.net port 443 (tcp) timed out: Operation now in progress
```

Proč to tak dopadlo:

1. **Test A a B.** Peering spojuje jen dvě sítě. ERP zná hub (10.0.0.0/22) a sebe, trasu na 10.2.0.0/16 nemá.
   Paket do 10.2.1.4 padne na systémovou trasu 10.0.0.0/8 s dalším skokem `None` a zahodí se.
   V produkci AcmeSoft cestu mezi spoky vytvoří UDR 0.0.0.0/0 → 10.0.0.4 a pravidlo ve firewallu.
2. **Test C a D.** Azure DNS odpoví na veřejný název CNAME do zóny `privatelink`. Protože je zóna propojená se spokem
   ERP, odpoví záznamem A s IP endpointu. Spojení jde po páteři Azure na 10.1.2.4.
3. **Test E.** Spoke e-shop nemá link na privátní zónu, takže dostane veřejnou odpověď. Na veřejnou IP se nedostane
   ze dvou důvodů. Subnet je privátní (bez výchozího odchozího přístupu) a účet má vypnutý veřejný přístup.
4. **Bonus.** Po přidání linku vrátí DNS 10.1.2.4, ale mezi spokem e-shop a spokem ERP nevede trasa. Private Endpoint
   je obyčejná IP ve spoku ERP a platí pro něj stejná netranzitivita. Proto v cílové architektuře AcmeSoft
   leží Private Endpoints sdílených služeb ve spoku data nebo v hubu a provoz k nim jde přes firewall.

Kontrola z Cloud Shellu bez VM:

```bash
az network vnet peering list -g rg-net-lab-s01 --vnet-name vnet-hub-weu-s01 --query "[].{n:name,s:peeringState}" -o table
az network private-dns record-set a list -g rg-net-lab-s01 -z privatelink.blob.core.windows.net -o table
az network watcher show-next-hop -g rg-net-lab-s01 --vm vm-erp-s01 --source-ip 10.1.1.4 --dest-ip 10.2.1.4 -o table
```
