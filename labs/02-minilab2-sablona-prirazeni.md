# Mini-lab 2 – šablona politiky, přiřazení a náprava

**Čas:** 10 minut (Den 1, kapitola Governance, před Workshopem 1) a 2 minuty na kontrolu nápravy o čtvrt hodiny později.
**Cena:** 0 Kč. Azure Policy, managed identity i prázdné resource groups jsou zdarma.

Zopakujete ve své skupině `AZ2-s01` postup, který lektor ukázal na `acmesoft`: uložíte šablonu politiky (definici),
přiřadíte ji na své předplatné s hodnotami parametrů a starou resource group opravíte úlohou nápravy. Všechny kroky
jsou příkazy az v Cloud Shellu (Bash), portál slouží jen ke kontrole. V textu píšeme příponu `s01`, vy dosaďte svou.

## Výchozí stav

- Vaše předplatné `AZURE-TRAIN-01` leží ve vaší management group `AZ2-s01`, máte na ní roli Owner s podmínkou.
- V Cloud Shellu máte repo kurzu v `~/azure2-kurz` (`labs/00-priprava.md`).
- Šablona `landing-zone/policies/acme-rg-costcenter-modify.rules.json` je stejná, jakou ve Workshopu 1 použijete
  pro tag `CostCenter`. Tady ji přiřadíte s jiným tagem, `Owner`.

## Předpoklady

| Co | Požadavek |
|---|---|
| Role | Owner s podmínkou na `AZ2-s01` (zakládání definic a přiřazení, role Tag Contributor pro identitu přiřazení) |
| Resource providery | `Microsoft.PolicyInsights` (registruje lektor předem) |
| Region a kvóty | West Europe, nic se neplatí, žádná kvóta |
| Sdílené předplatné | Mini-lab nedělejte, jen sledujte lektora. Přiřazení více lidí na tentýž tag by si navzájem odporovala. |

## Cíl

1. Na `AZ2-s01` leží šablona `acme-rg-costcenter-modify` (efekt Modify, doplní tag resource group).
2. Na předplatném je přiřazení `owner-tag-s01` s parametry `tagName = Owner` a `tagValue = erp@acmesoft.example`
   a s identitou, která má roli Tag Contributor.
3. Nová resource group dostane tag `Owner` sama, starou opraví úloha nápravy `rem-owner-s01`.

## Kroky

### 1. Proměnné a šablona

```bash
source ~/azure2-kurz/labs/promenne.sh s01   # po každém otevření Cloud Shellu znovu
cd $LZ
az policy definition create --name acme-rg-costcenter-modify \
  --management-group AZ2-$SUF --mode All \
  --display-name "AcmeSoft: tag CostCenter na resource group (Modify)" \
  --rules policies/acme-rg-costcenter-modify.rules.json \
  --params policies/acme-rg-costcenter-modify.params.json -o none
```

1. `promenne.sh` nastaví `SUF`, `MG`, `SUB_ID` (ID vašeho předplatného) a `LZ` a přepne `az` na `AZURE-TRAIN-01`.
2. Šablona se uloží na vaši `AZ2-s01`. Přiřadit ji pak jde tam i na cokoli pod ní, tedy i na vaše předplatné.
3. Tentýž příkaz pustíte znovu ve Workshopu 1 (krok B1). Definici se stejným názvem jen přepíše.

V portálu uvidíte **Policy › Authoring › Definitions**, Scope `AZ2-s01`, Type Custom.

### 2. Stará skupina, pak přiřazení

```bash
az group create -n rg-old-$SUF -l westeurope -o none
DEF=$MG/AZ2-$SUF/providers/Microsoft.Authorization/policyDefinitions
az policy assignment create --name owner-tag-$SUF \
  --scope /subscriptions/$SUB_ID \
  --policy $DEF/acme-rg-costcenter-modify \
  -p '{"tagName":{"value":"Owner"},"tagValue":{"value":"erp@acmesoft.example"}}' \
  --mi-system-assigned --location westeurope \
  --identity-scope /subscriptions/$SUB_ID --role "Tag Contributor" -o none
az policy assignment show --name owner-tag-$SUF --scope /subscriptions/$SUB_ID --query identity.type -o tsv
```

1. `rg-old-s01` vznikne dřív než pravidlo, proto tag nedostane.
2. Přiřazení dá šabloně rozsah (vaše předplatné) a hodnoty parametrů. Tatáž šablona tak hlídá jednou `CostCenter`,
   jindy `Owner`.
3. `--mi-system-assigned` založí identitu přiřazení a `--role "Tag Contributor"` jí dá roli na předplatném. Owner by
   vám podmínka nedovolila přidělit, Tag Contributor ano.
4. Poslední příkaz vypíše `SystemAssigned`.

V portálu uvidíte **Policy › Assignments › owner-tag-s01** a v záložce **Managed Identity** roli Tag Contributor.

### 3. Test

Asi minutu po přiřazení:

```bash
az group create -n rg-test-$SUF -l westeurope --query tags.Owner
az group show -n rg-old-$SUF --query tags.Owner
```

První příkaz vypíše `"erp@acmesoft.example"`, ačkoli jste žádný tag nezadali. Druhý nevypíše nic: Modify mění jen
zdroje, které právě vznikají nebo se mění. V portálu uvidíte **rg-test-s01 › Tags**.

### 4. Náprava staré skupiny

```bash
A=$(az policy assignment show --name owner-tag-$SUF \
  --scope /subscriptions/$SUB_ID --query id -o tsv)
az policy remediation create --name rem-owner-$SUF -g rg-old-$SUF \
  --policy-assignment $A --resource-discovery-mode ReEvaluateCompliance -o none
az policy remediation show --name rem-owner-$SUF -g rg-old-$SUF --query provisioningState -o tsv
```

1. Úloha nápravy projde zdroje, které pravidlo nesplňují, a tag doplní identitou přiřazení, ne vaším účtem.
2. `ReEvaluateCompliance` nechá skupinu nejdřív znovu vyhodnotit, nemusíte čekat na pravidelné hodnocení. Trvá to
   asi 15 minut, stav přejde z `Accepted` přes `Evaluating` na `Succeeded`.

Mezitím pokračuje výklad. Po čtvrt hodině:

```bash
az group show -n rg-old-$SUF --query tags.Owner
```

V portálu uvidíte **Policy › Remediation › Remediation tasks** s úlohou `rem-owner-s01`.

## Hotovo, když

- `az policy assignment show --name owner-tag-s01 --scope /subscriptions/<ID předplatného> --query identity.type -o tsv`
  vypíše `SystemAssigned`;
- `rg-test-s01` má tag `Owner` s hodnotou `erp@acmesoft.example`, ačkoli jste ho nezadali;
- `rg-old-s01` má po nápravě tentýž tag.

Kontrola skriptem, který jen čte a u každého bodu vypíše OK nebo CHYBA s radou:

```bash
cd ~/azure2-kurz
bash labs/02-minilab2-sablona-prirazeni/overeni.sh $SUF
```

## Pasti

- **`AuthorizationFailed` u šablony:** máte jinou příponu, ověřte `echo $SUF`.
- **Test vrátí prázdno:** přiřazení ještě neplatí. Za minutu pusťte `az group create` znovu, i opakované založení je zápis
  a Modify ho zachytí.
- **Úloha nápravy skončila s 0 opravami:** vznikla bez `--resource-discovery-mode ReEvaluateCompliance` dřív, než Azure
  Policy starou skupinu vyhodnotila. Založte novou úlohu s jiným názvem a s tímto parametrem.
- **`RoleAssignmentExists` nebo chyba podmínky u role:** podmínka vám nedovolí přidělit Owner, User Access Administrator
  ani Role Based Access Control Administrator. Šablona proto v `roleDefinitionIds` chce Tag Contributor.
- **Úklid před koncem nápravy:** smazání přiřazení úlohu zastaví. Uklízejte až po kontrole tagu na `rg-old-s01`.

## Úklid

Workshop 1 z tohoto mini-labu nic nepotřebuje kromě šablony, tu nechte:

```bash
az policy assignment delete --name owner-tag-$SUF --scope /subscriptions/$SUB_ID
az group delete -n rg-old-$SUF --yes --no-wait
az group delete -n rg-test-$SUF --yes --no-wait
```

Totéž udělá skript, bez `--provest` jen vypíše, co by smazal:

```bash
bash labs/02-minilab2-sablona-prirazeni/uklid.sh $SUF
bash labs/02-minilab2-sablona-prirazeni/uklid.sh $SUF --provest
```

Skript smaže i roli Tag Contributor identity přiřazení (jinak by po smazaném přiřazení zůstala jako „Unknown“)
a záznam úlohy nápravy. Šablonu `acme-rg-costcenter-modify` nechá, smaže ji až úklid Workshopu 1.

## Řešení

Kroky 1 až 4 jsou celé řešení. Očekávané výstupy:

```text
# krok 2
SystemAssigned
# krok 3
"erp@acmesoft.example"
(prázdný řádek, stará skupina tag nemá)
# krok 4 po čtvrt hodině
Succeeded
"erp@acmesoft.example"
```

Proč to tak dopadlo: definice popisuje, *co* se kontroluje a jak se to opraví (resource group bez tagu, operace `add`).
Přiřazení určuje, *kde* a *s jakými hodnotami* (vaše předplatné, tag `Owner`). Efekt Modify upravuje jen požadavky,
které právě procházejí Resource Managerem, proto nová skupina tag dostane a stará ne. Starou opraví až úloha nápravy,
která běží pod identitou přiřazení. Proto ta identita potřebuje roli Tag Contributor, kterou šablona uvádí
v `roleDefinitionIds`.
