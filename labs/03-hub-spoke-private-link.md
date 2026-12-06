# Mini-lab 3 – Hub-spoke a Private Link

**Čas:** 40 minut (Den 1, kapitola Pokročilý networking).
**Cena:** kolem 0,22 USD za hodinu, tedy řádově 5 Kč (orientační kurz 21 Kč za dolar). Počítá se ze dvou VM
Standard_B2s_v2 po 0,096 USD, jejich disků a Private Endpointu za 0,01 USD za hodinu. DNS zóna přidá 0,50 USD za měsíc
(Azure Retail Prices API, West Europe, prosinec 2026). Zapomenutý lab stojí kolem 110 Kč denně, proto ho na konci smažte.

Všechny kroky jsou příkazy az pro Cloud Shell (Bash), portál slouží jen ke kontrole efektu. Příponu `s01` nastavíte jednou v proměnné `SUF`.

## Výchozí stav

- Máte své předplatné `AZURE-TRAIN-XX` (nebo sdílené `AZURE-TRAIN-01`), region West Europe.
- Ve sdíleném předplatném pracujete jen ve své resource group `rg-net-lab-s01`.
- Subnety zakládáte jako privátní, VM tedy nemají přístup do internetu. Testy uvnitř VM spouštíte
  příkazem `az vm run-command invoke`, SSH ani veřejná IP nejsou potřeba.
- Azure Firewall Basic a VPN Gateway jsou jen ukázka lektora (VPN Gateway a SKU firewallu Standard a Premium blokuje
  pojistka na MG AZ2). Route tables na firewall bez firewallu nemají smysl, proto je lab nezakládá.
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

VM zakládejte vždy **bez zóny** (bez parametru `--zone`).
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
| 28–38 | testy přes `az vm run-command invoke` a efektivní trasy |
| 38–40 | úklid nebo zastavení VM |

Celý lab postaví a zkontroluje jeden příkaz, `bash labs/03-hub-spoke-private-link/nasad.sh s01` (asi 15 minut).
Příkazy níže dělají totéž po krocích a používají stejné názvy, takže `overeni.sh` a `uklid.sh` sedí na obě cesty.

## Kroky v Cloud Shellu

Otevřete Cloud Shell (Bash) a nastavte proměnné. Celé cvičení pak běží v jednom okně; když se Cloud Shell odpojí,
blok spusťte znovu (ST zjistíte příkazem v kroku 5). Společné proměnné (`SUF`, `LOC`, povinné tagy `TAGS`) načte
první řádek, zbytek je jen pro tento lab.

```bash
source ~/azure2-kurz/labs/promenne.sh s01   # po každém otevření Cloud Shellu znovu
RG=rg-net-lab-$SUF
HUB=vnet-hub-weu-$SUF; ERP=vnet-erp-prod-weu-$SUF; ESHOP=vnet-eshop-prod-weu-$SUF
VM_ERP=vm-erp-$SUF; VM_ESHOP=vm-eshop-$SUF
ZONE=privatelink.blob.core.windows.net
```

### 1. Resource group

Ve sdíleném předplatném ji mohl založit lektor, pak krok přeskočte.

```bash
az group create -n $RG -l $LOC --tags "${TAGS[@]}" -o none
```

### 2. Tři virtuální sítě s privátními subnety

`--default-outbound-access false` udělá subnet privátní (bez výchozího odchozího přístupu do internetu).

```bash
az network vnet create -g $RG -n $HUB   -l $LOC --address-prefixes 10.0.0.0/22 --tags "${TAGS[@]}" -o none
az network vnet create -g $RG -n $ERP   -l $LOC --address-prefixes 10.1.0.0/16 --tags "${TAGS[@]}" -o none
az network vnet create -g $RG -n $ESHOP -l $LOC --address-prefixes 10.2.0.0/16 --tags "${TAGS[@]}" -o none

az network vnet subnet create -g $RG --vnet-name $HUB   -n snet-shared --address-prefixes 10.0.2.0/24 --default-outbound-access false -o none
az network vnet subnet create -g $RG --vnet-name $ERP   -n snet-app    --address-prefixes 10.1.1.0/24 --default-outbound-access false -o none
az network vnet subnet create -g $RG --vnet-name $ERP   -n snet-pep    --address-prefixes 10.1.2.0/24 --default-outbound-access false -o none
az network vnet subnet create -g $RG --vnet-name $ESHOP -n snet-app    --address-prefixes 10.2.1.0/24 --default-outbound-access false -o none
```

### 3. Peering hub ↔ spoke

CLI zakládá každou stranu zvlášť, proto čtyři příkazy. `--allow-forwarded-traffic` je pro budoucí firewall.
Mezi spoky ERP a e-shop peering **nezakládejte**.

```bash
az network vnet peering create -g $RG -n peer-hub-to-erp   --vnet-name $HUB   --remote-vnet $ERP   --allow-vnet-access true --allow-forwarded-traffic true -o none
az network vnet peering create -g $RG -n peer-erp-to-hub   --vnet-name $ERP   --remote-vnet $HUB   --allow-vnet-access true --allow-forwarded-traffic true -o none
az network vnet peering create -g $RG -n peer-hub-to-eshop --vnet-name $HUB   --remote-vnet $ESHOP --allow-vnet-access true --allow-forwarded-traffic true -o none
az network vnet peering create -g $RG -n peer-eshop-to-hub --vnet-name $ESHOP --remote-vnet $HUB   --allow-vnet-access true --allow-forwarded-traffic true -o none
az network vnet peering list -g $RG --vnet-name $HUB --query "[].{peering:name, stav:peeringState}" -o table
```

V portálu uvidíte: `vnet-hub-weu-s01` › **Settings** › **Peerings**, oba záznamy s **Peering status** `Connected`.

### 4. Dvě testovací VM

Jen skupiny určené lektorem. VM bez zóny (parametr `--zone` nezadávejte), bez veřejné IP a bez příchozích pravidel.
`--no-wait` vrátí řízení hned, VM vznikají na pozadí a vy pokračujete krokem 5.

```bash
for pair in "$VM_ERP:$ERP:10.1.1.4" "$VM_ESHOP:$ESHOP:10.2.1.4"; do
  IFS=: read -r vm vnet ip <<< "$pair"
  az vm create -g $RG -n $vm -l $LOC \
    --image Canonical:ubuntu-24_04-lts:server:latest --size Standard_B2s_v2 \
    --vnet-name $vnet --subnet snet-app --private-ip-address $ip \
    --public-ip-address "" --nsg-rule NONE \
    --admin-username azureuser --generate-ssh-keys \
    --tags "${TAGS[@]}" --no-wait -o none
done
```

### 5. Storage account s Private Endpointem a DNS zónou

Název účtu musí být jedinečný v celém Azure, proto náhodná koncovka. Zone group (poslední příkaz) zapíše záznam A
do zóny sama a při smazání endpointu ho zase odstraní.

```bash
ST=$(az storage account list -g $RG --query "[?starts_with(name, 'stlab')].name | [0]" -o tsv)
[ -z "$ST" ] && ST=stlab$SUF$(openssl rand -hex 3)
echo $ST

az storage account create -g $RG -n $ST -l $LOC --sku Standard_LRS --kind StorageV2 \
  --public-network-access Disabled --allow-blob-public-access false --min-tls-version TLS1_2 \
  --tags "${TAGS[@]}" -o none
STID=$(az storage account show -g $RG -n $ST --query id -o tsv)

az network private-endpoint create -g $RG -n pep-$ST -l $LOC \
  --vnet-name $ERP --subnet snet-pep \
  --private-connection-resource-id "$STID" --group-id blob --connection-name pep-$ST-conn -o none

az network private-dns zone create -g $RG -n $ZONE -o none
az network private-dns link vnet create -g $RG --zone-name $ZONE -n link-erp \
  --virtual-network $ERP --registration-enabled false -o none
az network private-dns link vnet create -g $RG --zone-name $ZONE -n link-hub \
  --virtual-network $HUB --registration-enabled false -o none
az network private-endpoint dns-zone-group create -g $RG --endpoint-name pep-$ST -n default \
  --private-dns-zone $ZONE --zone-name blob -o none

az network private-dns record-set a list -g $RG -z $ZONE --query "[].{zaznam:name, ip:aRecords[0].ipv4Address}" -o table
```

V portálu uvidíte: **Private DNS zones** › `privatelink.blob.core.windows.net` › **Recordsets** se záznamem A vašeho
účtu (typicky 10.1.2.4) a **Virtual Network Links** `link-erp` a `link-hub`.

### 6. Testy

Příkazy uvnitř VM pouští `az vm run-command invoke`, SSH ani veřejná IP nejsou potřeba. Výsledek přijde asi za minutu,
na jedné VM běží vždy jen jeden Run command. Než příkaz spustíte, tipněte si výsledek.

```bash
az vm wait -g $RG -n $VM_ERP --created; az vm wait -g $RG -n $VM_ESHOP --created
FQDN=$ST.blob.core.windows.net

# A: dosáhne ERP na e-shop?
az vm run-command invoke -g $RG -n $VM_ERP --command-id RunShellScript \
  --scripts "ping -c 3 -W 2 10.2.1.4" --query "value[0].message" -o tsv

# B: kterou trasu VM nemá?
NIC_ID=$(az vm show -g $RG -n $VM_ERP --query "networkProfile.networkInterfaces[0].id" -o tsv)
az network nic show-effective-route-table --ids "$NIC_ID" -o table
az network watcher show-next-hop -g $RG --vm $VM_ERP --source-ip 10.1.1.4 --dest-ip 10.2.1.4 -o table

# C a D: jakou adresu vrátí DNS a přijme úložiště spojení?
az vm run-command invoke -g $RG -n $VM_ERP --command-id RunShellScript \
  --scripts "nslookup $FQDN; nc -zvw 5 $FQDN 443" --query "value[0].message" -o tsv

# E: co se změní ve spoku bez DNS linku? (curl vypíše odpověď úložiště)
az vm run-command invoke -g $RG -n $VM_ESHOP --command-id RunShellScript \
  --scripts "nslookup $FQDN; nc -zvw 5 $FQDN 443; curl -s -m 8 https://$FQDN/?comp=list" --query "value[0].message" -o tsv
```

| Test | Očekávaný výsledek |
|---|---|
| A | `100% packet loss` |
| B | trasa 10.0.0.0/22 s typem `VNetPeering`, trasa na 10.2.0.0/16 chybí, Next hop `None` |
| C | CNAME `<účet>.privatelink.blob.core.windows.net` a adresa 10.1.2.x |
| D | `Connection to … 443 port [tcp/https] succeeded!` |
| E | veřejná IP služby, `nc` uspěje, `curl` vrátí chybu `AuthorizationFailure` (úložiště spojení přijme a požadavek odmítne) |

V portálu uvidíte: síťové rozhraní `vm-erp-s01` › **Help** › **Effective routes** (stejný výpis jako test B) a
**Network Watcher** › **Next hop** se stejnými adresami.

### 7. Bonus: DNS bez trasy

Přidejte link zóny i na spoke e-shop a zopakujte test E. `nslookup` teď vrátí 10.1.2.x, `nc` ale dál selže.
Proč, odpovídá oddíl Řešení.

```bash
az network private-dns link vnet create -g $RG --zone-name $ZONE -n link-eshop \
  --virtual-network $ESHOP --registration-enabled false -o none
az vm run-command invoke -g $RG -n $VM_ESHOP --command-id RunShellScript \
  --scripts "nslookup $FQDN; nc -zvw 5 $FQDN 443" --query "value[0].message" -o tsv
```

Stejné kroky jsou i jako skripty ve složce [`hub-spoke/cli/`](../hub-spoke/cli/README.md) (`01-site.sh` až
`05-bonus-dns-link.sh`), které spouští `nasad.sh`.

## Hotovo, když

- `ping` z `vm-erp-s01` na 10.2.1.4 končí `100% packet loss` a efektivní trasy NIC nemají trasu na 10.2.0.0/16
  (v portálu síťové rozhraní › **Help** › **Effective routes**);
- `nslookup` z `vm-erp-s01` vrací CNAME `privatelink` a privátní adresu z 10.1.2.0/24 (v portálu záznam A
  v **Private DNS zones** › `privatelink.blob.core.windows.net` › **Recordsets**);
- `nc` z `vm-erp-s01` na port 443 účtu hlásí `succeeded!`;
- `nslookup` z `vm-eshop-s01` (bez DNS linku) vrací veřejnou adresu a úložiště požadavek odmítne (`AuthorizationFailure`).

Nastavení za vás zkontroluje skript, který jen čte. U každého bodu vypíše `OK`, nebo `CHYBA` s radou:

```bash
cd ~/azure2-kurz
bash labs/03-hub-spoke-private-link/overeni.sh s01
```

Když VM zakládá jiná skupina, skript kontrolu tras přeskočí a ostatní body ověří.

## Pasti

- **Run command skončí bez výstupu nebo dlouho visí.** Microsoft pro vrácení výsledku uvádí odchozí spojení na port 443
  a VM v tomto labu do internetu nevidí. Počkejte nejdřív pět minut. Když výstup nepřijde, použijte místo testu A
  `az network watcher show-next-hop`, místo testu C výpis záznamů A z kroku 5.
  Všechny tři kontroluje i `overeni.sh`.
- **`SkuNotAvailable` u VM.** Zadali jste zónu nebo jinou velikost. Příkaz z kroku 4 je bez `--zone` a se Standard_B2s_v2.
- **`QuotaExceeded` u VM.** V předplatném už běží pět VM řady Bsv2. Smažte nepotřebné, nebo sledujte testy u jiné skupiny.

- **Název storage accountu je obsazený.** Musí být jedinečný v celém Azure. Přidejte další znaky.
- **Run command visí.** První běh na nové VM trvá déle, než se nastartuje agent. Počkejte, až
  `az vm get-instance-view -g $RG -n $VM_ERP --query instanceView.vmAgent.statuses[0].displayStatus -o tsv` vrátí `Ready`.
- **`nslookup` z ERP vrací veřejnou IP.** Při vytváření endpointu nebyla zapnutá integrace s DNS zónou, nebo zóna
  nemá link na `vnet-erp-prod-weu-s01`. Zopakujte z kroku 5 příkazy `link vnet create` a `dns-zone-group create`.
- **Peering je ve stavu `Initiated`.** Chybí druhá strana, CLI ji zakládá samostatným příkazem (krok 3).
- **`RequestDisallowedByPolicy`.** Zdroj porušil region (jen West Europe a North Europe) nebo zákaz veřejné IP
  (přiřazení `corp-deny-pip` na `az2-s01-corp`), nejčastěji když `az vm create` dostane bez `--public-ip-address ""`
  novou veřejnou IP. Lab je postavený bez veřejné IP a bez NAT Gateway, přiřazení proto nechte zapnuté.
- **`nc` ve spoku e-shop (test E) uspěje.** Správně, spojení na veřejný endpoint úložiště ve stejném regionu
  projde i z privátního subnetu. Rozhoduje odpověď `curl`: `AuthorizationFailure` znamená, že účet veřejný přístup odmítá.
- **`apt install` ve VM nefunguje.** Subnet je privátní a VM nemá cestu do internetu. Pro test to nevadí,
  `ping`, `nslookup` a `nc` jsou v Ubuntu už nainstalované.

## Úklid

```bash
cd ~/azure2-kurz
bash labs/03-hub-spoke-private-link/uklid.sh s01              # jen vypíše, co by smazal
bash labs/03-hub-spoke-private-link/uklid.sh s01 --provest    # smaže resource group rg-net-lab-s01
```

Pokud chcete výsledek ukázat ještě zítra, VM aspoň zastavte (`az vm deallocate -g $RG -n $VM_ERP`, stav `Stopped (deallocated)`), platit pak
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
Connection to stlabs01a1b2c3.blob.core.windows.net (<veřejná IP>) 443 port [tcp/https] succeeded!
<Error><Code>AuthorizationFailure</Code><Message>This request is not authorized to perform this operation.
```

Proč to tak dopadlo:

1. **Test A a B.** Peering spojuje jen dvě sítě. ERP zná hub (10.0.0.0/22) a sebe, trasu na 10.2.0.0/16 nemá.
   Paket do 10.2.1.4 padne na systémovou trasu 10.0.0.0/8 s dalším skokem `None` a zahodí se.
   V produkci AcmeSoft cestu mezi spoky vytvoří UDR 0.0.0.0/0 → 10.0.0.4 a pravidlo ve firewallu.
2. **Test C a D.** Azure DNS odpoví na veřejný název CNAME do zóny `privatelink`. Protože je zóna propojená se spokem
   ERP, odpoví záznamem A s IP endpointu. Spojení jde po páteři Azure na 10.1.2.4.
3. **Test E.** Spoke e-shop nemá link na privátní zónu, takže dostane veřejnou odpověď. Do internetu se z privátního
   subnetu nedostane (zkuste `curl https://www.microsoft.com`), veřejný endpoint úložiště ve stejném regionu ale
   spojení přijme (zkouška 5. 12. 2026). Data přesto nedostane: účet má vypnutý veřejný přístup a požadavek odmítne
   chybou `AuthorizationFailure` (HTTP 403). Privátní subnet tedy úložiště nechrání, chrání ho až
   `--public-network-access Disabled`.
4. **Bonus.** Po přidání linku vrátí DNS 10.1.2.4, ale mezi spokem e-shop a spokem ERP nevede trasa. Private Endpoint
   je obyčejná IP ve spoku ERP a platí pro něj stejná netranzitivita. Proto v cílové architektuře AcmeSoft
   leží Private Endpoints sdílených služeb ve spoku data nebo v hubu a provoz k nim jde přes firewall.

Kontrola z Cloud Shellu bez VM:

```bash
az network vnet peering list -g rg-net-lab-s01 --vnet-name vnet-hub-weu-s01 --query "[].{n:name,s:peeringState}" -o table
az network private-dns record-set a list -g rg-net-lab-s01 -z privatelink.blob.core.windows.net -o table
az network watcher show-next-hop -g rg-net-lab-s01 --vm vm-erp-s01 --source-ip 10.1.1.4 --dest-ip 10.2.1.4 -o table
```
