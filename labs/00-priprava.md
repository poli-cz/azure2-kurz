# Lab 00 – příprava: přihlášení, MFA, Cloud Shell a repo

**Čas:** 15 minut na začátku prvního dne. **Cena:** nic.

## Předpoklady

Účet studentXX je zapnutý, má roli Owner s podmínkou na `AZ2-sXX` a lektor umístil předplatné do této management
group. Kvóty ani resource providery tento lab nepotřebuje.

## Výchozí stav

Od lektora máte přihlašovací jméno `studentXX@<váš tenant>.onmicrosoft.com` a dočasné heslo. XX je vaše číslo
účastníka, například 01; v celém kurzu ho píšete jako příponu `-s01`.

## Cíl

Jste přihlášení do Azure portálu s MFA, vidíte svou management group a své předplatné a v Cloud Shellu máte
naklonované repo kurzu.

## Kroky

1. Otevřete **portal.azure.com** v anonymním okně prohlížeče (nebude se plést s vaším pracovním účtem).
2. Přihlaste se účtem `studentXX@…` a dočasným heslem. Portál vás vyzve ke změně hesla, zvolte vlastní.
3. Portál chce zaregistrovat ověření (MFA). Nainstalujte si do telefonu **Microsoft Authenticator**, zvolte
   „Add account“ > „Work or school account“ a naskenujte QR kód z obrazovky.
4. Do vyhledávání nahoře napište **Management groups**. Rozbalte `TRAINING` > `AZ2` > `AZ2-s01` (s vaším číslem).
5. Otevřete **Subscriptions**. Měli byste vidět své předplatné `AZURE-TRAIN-01` (s vaším číslem).
6. Spusťte **Cloud Shell** (ikona terminálu v horní liště). Zvolte **Bash** a v dialogu o úložišti
   „No storage account required“ (soubory se pak po zavření ztratí, repo si naklonujete znovu).
7. V Cloud Shellu ověřte přihlášení a nastavte své předplatné:

   ```bash
   az account show --query "{user:user.name, subscription:name}" -o table
   az account set --subscription "AZURE-TRAIN-01"     # vaše číslo
   ```

8. Naklonujte repo kurzu a přejděte do něj:

   ```bash
   git clone https://github.com/poli-cz/azure2-kurz
   cd azure2-kurz && ls
   ```

9. Ověřte nástroje, které cvičení používají (v Cloud Shellu jsou předinstalované):

   ```bash
   az bicep version; terraform version | head -1; git --version
   ```

10. Nechte si přípravu zkontrolovat. Skript jen čte a ke každému bodu vypíše OK nebo CHYBA:

   ```bash
   bash labs/00-priprava/overeni.sh s01     # vaše přípona
   ```

Repo na GitHubu nemusí být dostupné. V tom případě vám lektor pošle zip, v Cloud Shellu ho nahrajte přes
**Manage files** → **Upload** a rozbalte příkazem `unzip azure2-kurz.zip`.

## Hotovo, když

- `az account show` vypíše váš účet `studentXX@…` a předplatné `AZURE-TRAIN-XX`;
- v Management groups vidíte `AZ2-sXX` a v Access control (IAM) na ní roli **Owner** s podmínkou;
- `ls` ve složce repa vypíše `labs`, `landing-zone`, `hub-spoke` a další složky.

## Pasti

- **Portál vás pustí, ale nevidíte předplatné:** v nastavení portálu (ozubené kolo > Directories + subscriptions)
  je filtr předplatných. Zvolte „All subscriptions“.
- **Přihlašujete se do jiného tenantu:** v anonymním okně se to nestane. Jinak vpravo nahoře > Switch directory.
- **Cloud Shell hlásí chybu úložiště:** zavřete ho a znovu zvolte „No storage account required“.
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
