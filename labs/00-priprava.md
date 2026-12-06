# Lab 00 – příprava: přihlášení, MFA a start v Cloud Shellu

**Čas:** 15 minut na začátku prvního dne. **Cena:** nic.

## Předpoklady

Účet studentXX je zapnutý, má roli Owner s podmínkou na `AZ2-sXX` a lektor umístil předplatné do této management
group. Kvóty ani resource providery tento lab nepotřebuje.

## Výchozí stav

Od lektora máte přihlašovací jméno `studentXX@<váš tenant>.onmicrosoft.com` a dočasné heslo. XX je vaše číslo
účastníka, například 01; v celém kurzu ho píšete jako příponu `-s01`.

## Cíl

Jste přihlášení do Azure portálu s MFA a v Cloud Shellu máte funkční `az`, vybrané své předplatné a naklonované repo
kurzu. Od této chvíle pouštíte všechny kroky cvičení jako příkazy v Cloud Shellu (Bash), portál slouží ke kontrole efektu.

## Kroky

1. Otevřete **portal.azure.com** v anonymním okně prohlížeče (nebude se plést s vaším pracovním účtem).
2. Přihlaste se účtem `studentXX@…` a dočasným heslem. Portál vás vyzve ke změně hesla, zvolte vlastní.
3. Portál chce zaregistrovat ověření (MFA). Nainstalujte si do telefonu **Microsoft Authenticator**, zvolte
   „Add account“ > „Work or school account“ a naskenujte QR kód z obrazovky.
4. Spusťte **Cloud Shell** (ikona terminálu v horní liště), zvolte **Bash** a v dialogu o úložišti
   „No storage account required“. Takové sezení je bez úložiště: soubory se smažou krátce po zavření okna a repo si
   pak naklonujete znovu. Se storage accountem by Cloud Shell ukládal `$HOME` do 5GB sdílené složky. Po 20 minutách
   nečinnosti se sezení ukončí.
5. Nastavte si proměnné, které používají všechna cvičení (číslo podle sebe):

   ```bash
   SUF=s01
   N=${SUF#s}
   ```

6. Ověřte verzi az a podívejte se, která předplatná vidíte. Cloud Shell je přihlášený sám, `az login` tu nepotřebujete:

   ```bash
   az version
   az account list -o table
   ```

7. Vyberte své předplatné a ověřte účet:

   ```bash
   az account set --subscription "AZURE-TRAIN-$N"
   az account show --query "{ucet:user.name, sub:name}" -o table
   ```

   V portálu uvidíte totéž předplatné v **Subscriptions**.

8. Ověřte svou management group:

   ```bash
   az account management-group show --name "AZ2-$SUF" --query displayName -o tsv
   ```

   V portálu uvidíte **Management groups** › `TRAINING` › `AZ2` › `AZ2-s01` (s vaším číslem).

9. Naklonujte repo kurzu a přejděte do něj:

   ```bash
   cd ~ && git clone https://github.com/poli-cz/azure2-kurz
   cd azure2-kurz && ls
   ```

   Načtěte společné proměnné všech cvičení. Skript `labs/promenne.sh` nastaví příponu, předplatné, region, názvy
   skupin a povinné tagy, přepne `az` na vaše předplatné, přejde do složky repa a vypíše, co nastavil. Nic nezakládá.
   **Po každém otevření Cloud Shellu ho načtěte znovu**, Cloud Shell proměnné po odpojení zapomene:

   ```bash
   source ~/azure2-kurz/labs/promenne.sh $SUF
   ```

10. Nechte si přípravu zkontrolovat. Skript jen čte a ke každému bodu vypíše OK nebo CHYBA (kontroluje účet,
    předplatné, management group, roli Owner s podmínkou a nástroje az, git a terraform):

    ```bash
    bash labs/00-priprava/overeni.sh $SUF
    ```

Mimo Cloud Shell (na vlastním notebooku s nainstalovaným az) se nejdřív přihlaste `az login`, bez prohlížeče
`az login --use-device-code`.

Repo na GitHubu nemusí být dostupné. V tom případě vám lektor pošle zip, v Cloud Shellu ho nahrajte přes
**Manage files** → **Upload** a rozbalte příkazem `unzip azure2-kurz.zip`.

## Hotovo, když

- `az account show` vypíše váš účet `studentXX@…` a předplatné `AZURE-TRAIN-XX`;
- `az account management-group show` vypíše `AZ2-sXX` a v portálu na ní v Access control (IAM) vidíte roli **Owner**
  s podmínkou;
- `overeni.sh` vypíše u všech bodů OK a `ls` ve složce repa vypíše `labs`, `landing-zone`, `hub-spoke` a další složky.

## Pasti

- **`az account list` nevypíše vaše předplatné:** práva se projevují až několik minut. Počkejte a příkaz zopakujte,
  v portálu zkontrolujte filtr předplatných (ozubené kolo > Directories + subscriptions, „All subscriptions“).
- **Přihlašujete se do jiného tenantu:** v anonymním okně se to nestane. Jinak vpravo nahoře > Switch directory.
- **Cloud Shell hlásí chybu úložiště:** zavřete ho a znovu zvolte „No storage account required“.
- **Cloud Shell se nespustí kvůli resource provideru:** předplatné potřebuje registrovaný `Microsoft.CloudShell`,
  o registraci požádejte lektora.
- **Sdílené předplatné:** pokud lektor oznámí, že pracujete všichni v jednom `AZURE-TRAIN-01`, předplatné
  neuvidíte pod svou MG, ale přímo pod `AZ2`. Ve cvičeních pak pracujete jen ve svých resource groups s příponou.

## Úklid

Nic, v tomto labu se nic nezakládá, proto nemá skript `uklid.sh`.

## Řešení

Kontrola v Cloud Shellu, že máte správnou roli na své management group:

```bash
az role assignment list --assignee "$(az account show --query user.name -o tsv)" \
  --scope "/providers/Microsoft.Management/managementGroups/AZ2-s01" \
  --query "[].{role:roleDefinitionName, condition:condition!=null}" -o table
```

Výsledek obsahuje řádek `Owner  True` (role Owner s podmínkou). Podmínka znamená, že smíte přidělovat všechny role
kromě Owner, User Access Administrator a Role Based Access Control Administrator.
