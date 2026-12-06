#!/usr/bin/env bash
# Ověří mini-lab 3 (hub-spoke a Private Link). Jen čte, nic nemění.
#   bash labs/03-hub-spoke-private-link/overeni.sh s01
# Testy uvnitř VM (ping, nslookup, nc) pouští hub-spoke/cli/04-testy.sh, tady se kontroluje nastavení, které o nich rozhoduje.
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 3 – Hub-spoke a Private Link" "$@"

RG="rg-net-lab-$SUF"
HUB="vnet-hub-weu-$SUF"; ERP="vnet-erp-prod-weu-$SUF"; ESHOP="vnet-eshop-prod-weu-$SUF"
ZONE="privatelink.blob.core.windows.net"

if [ "$(az group exists -n "$RG" 2>/dev/null)" != "true" ]; then
  chyba "resource group $RG existuje" "založte ji (krok 1), nebo přepněte předplatné parametrem --sub"
  lab_souhrn; exit 1
fi

# 1. sítě a peering
for v in "$HUB" "$ERP" "$ESHOP"; do
  over_neprazdne "síť $v existuje" "$(az network vnet show -g "$RG" -n "$v" --query name -o tsv 2>/dev/null)" "krok 2, zkontrolujte název včetně přípony"
done
for v in "$ERP" "$ESHOP"; do
  over_rovno "peering hubu s $v je Connected" \
    "$(az network vnet peering list -g "$RG" --vnet-name "$HUB" --query "[?ends_with(remoteVirtualNetwork.id, '/$v')].peeringState | [0]" -o tsv 2>/dev/null)" \
    Connected "krok 3, peering musí existovat na obou stranách"
done
over_rovno "spoky ERP a e-shop spolu nemají přímý peering" \
  "$(az network vnet peering list -g "$RG" --vnet-name "$ERP" --query "length([?ends_with(remoteVirtualNetwork.id, '/$ESHOP')])" -o tsv 2>/dev/null)" \
  0 "smažte peering mezi spoky, test netranzitivity by jinak neplatil"
for v in "$ERP" "$ESHOP"; do
  over_rovno "subnet snet-app v $v je privátní" \
    "$(az network vnet subnet show -g "$RG" --vnet-name "$v" -n snet-app --query defaultOutboundAccess -o tsv 2>/dev/null)" \
    false "v nastavení subnetu nastavte Default outbound access na Disabled (az: --default-outbound-access false)"
done

# 2. storage account, Private Endpoint a DNS
ST=$(az storage account list -g "$RG" --query "[?starts_with(name, 'stlab')].name | [0]" -o tsv 2>/dev/null)
over_neprazdne "storage account stlab… existuje" "$ST" "krok 5"
if [ -n "$ST" ]; then
  over_rovno "storage account $ST má vypnutý veřejný přístup" \
    "$(az storage account show -g "$RG" -n "$ST" --query publicNetworkAccess -o tsv 2>/dev/null)" Disabled \
    "Storage account, Networking, Public network access = Disabled"
  over_rovno "Private Endpoint je schválený" \
    "$(az network private-endpoint list -g "$RG" --query "[?ends_with(privateLinkServiceConnections[0].privateLinkServiceId, '/$ST')].privateLinkServiceConnections[0].privateLinkServiceConnectionState.status | [0]" -o tsv 2>/dev/null)" \
    Approved "krok 5, přidejte endpoint se sub-resource blob"
  IP=$(az network private-dns record-set a show -g "$RG" -z "$ZONE" -n "$ST" --query "aRecords[0].ipv4Address" -o tsv 2>/dev/null)
  case "$IP" in
    10.1.2.*) ok "záznam A v privátní zóně ukazuje na $IP ze subnetu snet-pep" ;;
    *) chyba "záznam A v zóně $ZONE ukazuje na adresu 10.1.2.x (zjištěno: ${IP:-nic})" "zapněte u endpointu integraci s privátní DNS zónou" ;;
  esac
fi
over_aspon "DNS zóna je propojená se spokem ERP" \
  "$(az network private-dns link vnet list -g "$RG" -z "$ZONE" --query "length([?ends_with(virtualNetwork.id, '/$ERP')])" -o tsv 2>/dev/null)" \
  1 "zóna, DNS Management, Virtual Network Links, + Add"
if [ "$(az network private-dns link vnet list -g "$RG" -z "$ZONE" --query "length([?ends_with(virtualNetwork.id, '/$ESHOP')])" -o tsv 2>/dev/null)" = "1" ]; then
  info "zóna je propojená i se spokem e-shop, máte tedy hotový bonus (test E pak vrací privátní adresu)"
fi

# 3. virtuální počítače (ve sdíleném předplatném je zakládají jen dvě skupiny)
VM_ERP="vm-erp-$SUF"
if [ -z "$(az vm show -g "$RG" -n "$VM_ERP" --query name -o tsv 2>/dev/null)" ]; then
  info "$VM_ERP neexistuje, kontrola tras se přeskakuje (v pořádku, pokud VM dělá jiná skupina)"
else
  over_rovno "$VM_ERP běží" "$(az vm show -d -g "$RG" -n "$VM_ERP" --query powerState -o tsv 2>/dev/null)" "VM running" "spusťte VM tlačítkem Start"
  over_rovno "$VM_ERP nemá veřejnou IP" "$(az vm show -d -g "$RG" -n "$VM_ERP" --query publicIps -o tsv 2>/dev/null)" "" "odeberte veřejnou IP ze síťového rozhraní"
  over_rovno "z $VM_ERP nevede trasa do spoku e-shop (Next hop None)" \
    "$(az network watcher show-next-hop -g "$RG" --vm "$VM_ERP" --source-ip "$(az vm show -d -g "$RG" -n "$VM_ERP" --query privateIps -o tsv 2>/dev/null)" --dest-ip 10.2.1.4 --query nextHopType -o tsv 2>/dev/null)" \
    None "zkontrolujte, že spoky nemají společný peering ani vlastní route table; VM musí běžet"
  info "testy uvnitř VM spustíte příkazem: bash hub-spoke/cli/04-testy.sh $SUF"
fi
lab_souhrn
