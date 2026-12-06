# Lab 06 – Hub-spoke z kódu a pipeline s kontrolou a schválením (volitelný)

**Čas:** 60–90 minut (Den 2, rezerva po 16:50 nebo samostudium). **Cena:** do 1 Kč. Virtuální sítě, peering
bez provozu, NSG, managed identita a federovaná přihlášení jsou zdarma. Účet úložiště pro stav (Hot GRS) stojí
0,0392 USD za GB a měsíc (listopad 2026), soubor stavu má desítky kB.
Firewall zůstává vypnutý. **Potřebujete vlastní účet na GitHubu** (zdarma).

Kód: [`hub-spoke/terraform/`](../hub-spoke/terraform/),
[`pipelines/github-actions/`](../pipelines/github-actions/), [`policy-as-code/`](../policy-as-code/).
Ve všech názvech nahraďte `s01` svou příponou. Lab stojí na Terraformu. Složka `hub-spoke/bicep/` je jen srovnání
ze slidu „Kdy Bicep, kdy Terraform“, v labu ji nepoužijete.

## Výchozí stav

- Předplatné `AZURE-TRAIN-01` (vaše číslo) ve vaší MG `az2-s01-corp` z Workshopu 1. Platí na něm iniciativa
  AcmeSoft baseline (povolené regiony, tag `CostCenter`) a v Corp zákaz veřejných IP (`corp-deny-pip`).
- V Cloud Shellu (Bash) máte složku `~/azure2-kurz` (z `git clone`, nebo ze zipu od lektora, viz Předpoklady).
- Hub-spoke z mini-labu 03 (`hub-spoke/cli/`) je smazaný. Pokud ne, smažte ho podle úklidu v labu 03,
  jinak se budou plést sítě se stejnými názvy.

## Předpoklady

| Co | Jak ověřit nebo splnit |
|---|---|
| Role **Owner** na předplatném (zděděná z `AZ2-s01`) | potřebujete ji pro přiřazení role Contributor identitě pipeline |
| Resource providery `Microsoft.Network`, `Microsoft.ManagedIdentity`, `Microsoft.Storage` | `az provider show -n Microsoft.Network --query registrationState -o tsv` vypíše `Registered`; jinak `az provider register -n …` (trvá minuty) |
| Kvóty | lab nezakládá žádnou VM ani veřejnou IP, kvóta vCPU se nečerpá |
| Region | **West Europe**, jiný než West a North Europe odmítne pojistka lektora |
| GitHub | vlastní účet (stačí Free), přihlášený v prohlížeči. Části A a B fungují i bez něj |

**Když repo kurzu na GitHubu není** (`git clone` hlásí *Repository not found*): od lektora dostanete soubor
`azure2-kurz.zip`. V Cloud Shellu otevřete **Manage files** → **Upload**, vyberte ho a pak spusťte
`cd ~ && unzip -q azure2-kurz.zip && ls azure2-kurz`. Všechny další cesty v labu platí beze změny.

## Cíl

AcmeSoft chce síť platformy nasazovat jen z gitu: každá změna projde kontrolou kódu, ukáže, co v Azure změní,
a nasadí se až po schválení člověkem. Na konci:

1. hub-spoke stojí v Azure z Terraformu (hub + 3 spoky, peering, NSG, tagy), nasazený z Cloud Shellu;
2. plán Terraformu projde vašimi vlastními pravidly v conftestu;
3. stav Terraformu leží v Azure Storage a ve vašem repu na GitHubu běží workflow, které se do Azure přihlásí
   **bez tajemství** (OIDC přes user-assigned managed identity), udělá `terraform plan`, kontrolu Checkov a conftest
   a nasadí (`terraform apply`) až po schválení v environment `production`.

## Časový plán

| Minuty | Co děláte |
|---|---|
| 0–15 | Část A: Terraform z Cloud Shellu (plan, apply, kontrola v portálu) |
| 15–30 | Část B: conftest nad vlastním plánem a dvě chyby |
| 30–45 | Část C: vlastní repo, identita pro GitHub, role, přesun stavu do Azure Storage |
| 45–75 | Část D: workflow, pull request s plánem, schválení a nasazení |
| 75–90 | Část E (pro rychlé): nález v pull requestu a jeho oprava, úklid |

## Část A – Terraform z Cloud Shellu (15 min)

1. V Cloud Shellu otevřete parametry: `code ~/azure2-kurz/hub-spoke/terraform/s01.tfvars` (nebo `nano` a stejná cesta).
   Přepište `suffix` na své číslo a `owner_email` na libovolný e-mail týmu. Uložte (Ctrl+S).
2. Připravte Terraform. Stav zatím povede místně v Cloud Shellu, do Azure Storage ho přesunete v části C.

   ```bash
   source ~/azure2-kurz/labs/promenne.sh s01   # po každém otevření Cloud Shellu znovu
   cd ~/azure2-kurz/hub-spoke/terraform
   export ARM_SUBSCRIPTION_ID=$SUB_ID
   cat > backend_override.tf <<'EOT'
   terraform {
     backend "local" {}
   }
   EOT
   terraform init
   ```

   Soubor `backend_override.tf` přepíše vzdálený stav z `versions.tf` místním. Bez něj `init` čeká údaje o účtu
   úložiště. Do gitu se nedostane, vynechává ho `.gitignore` v této složce.
3. Podívejte se, co by se stalo, a plán uložte:

   ```bash
   terraform plan -var-file=s01.tfvars -out=tfplan
   terraform show -json tfplan > plan.json      # pro část B
   ```

   Příkaz v Azure nic nemění. Výstup musí končit řádkem `Plan: 38 to add, 0 to change, 0 to destroy.`
   (4 resource groups, 4 sítě, 10 podsítí, 7 NSG, 7 přiřazení NSG k podsíti a 6 peeringů).
4. Nasaďte přesně uložený plán: `terraform apply tfplan`. Trvá 3–5 minut.
5. Kontrola: `az network vnet peering list -g rg-hub-prod-weu-s01 --vnet-name vnet-hub-weu-s01 --query "[].[name,peeringState]" -o tsv`
   vypíše tři peeringy ve stavu `Connected`. V portálu uvidíte `vnet-hub-weu-s01` › **Settings** › **Peerings** a v
   **Tags** sítě tagy `CostCenter`, `Owner` a `Environment`.
6. Spusťte `terraform plan -var-file=s01.tfvars` znovu. Musí skončit `No changes. Your infrastructure matches the
   configuration.`: kód, stav a Azure se shodují.

**Jedním příkazem:** celou část A nasadí i `bash ~/azure2-kurz/labs/06-iac-hub-spoke-pipeline/nasad.sh s01`. GitHub ani
úpravu parametrů nepotřebuje a jde pustit opakovaně. Soubor `plan.json` pro část B pak vytvořte příkazy z kroku 3.

## Část B – conftest nad plánem (15 min)

Stáhněte conftest (jeden binární soubor) a pusťte pravidla AcmeSoft na plán z části A:

```bash
cd ~ && curl -sL https://github.com/open-policy-agent/conftest/releases/download/v0.71.1/conftest_0.71.1_Linux_x86_64.tar.gz | tar xz conftest
~/conftest verify -p ~/azure2-kurz/policy-as-code/conftest/policy                       # testy pravidel
~/conftest test -p ~/azure2-kurz/policy-as-code/conftest/policy ~/azure2-kurz/hub-spoke/terraform/plan.json
```

Výsledek musí být `0 failures`. Pak zkuste chybu: v `s01.tfvars` nastavte `location = "eastus"` a spusťte
`terraform plan -var-file=s01.tfvars`. Terraform odmítne už `validation` v `variables.tf` („AcmeSoft používá jen
West Europe a North Europe.“). Vraťte `westeurope`. Teď otestujte vadný výřez plánu z repa:

```bash
~/conftest test -p ~/azure2-kurz/policy-as-code/conftest/policy ~/azure2-kurz/policy-as-code/conftest/examples/plan-bad.json
```

Čtyři nálezy (`FAIL`): veřejná IP mimo firewall, podsíť bez NSG, podsíť s výchozím odchozím přístupem, chybí tag
`CostCenter`. Pravidla najdete v `policy-as-code/conftest/policy/*.rego`, testy k nim v `*_test.rego`.

## Část C – identita pro GitHub bez tajemství (15 min)

GitHub Actions se do Azure přihlásí přes **user-assigned managed identity s federovaným přihlášením**: GitHub vydá
krátkodobý token, Entra ID ho přijme, protože identita „věří“ přesně danému repu, větvi nebo environmentu.

Nejdřív potřebujete na GitHubu vlastní **veřejné** repo s kódem. Zvolte jednu variantu:

**C1. Fork** (repo kurzu na GitHubu existuje): otevřete `https://github.com/poli-cz/azure2-kurz`, vpravo nahoře
**Fork** → **Create fork**. Vznikne `https://github.com/<váš-účet>/azure2-kurz`.

**C2. Vlastní repo z kopie od lektora** (repo kurzu neexistuje): v Cloud Shellu zkopírujte tři složky do nového repa
a nahrajte je. `gh auth login` vypíše kód, který zadáte na `https://github.com/login/device`.

```bash
mkdir -p ~/moje-repo && cd ~/moje-repo
cp -r ~/azure2-kurz/hub-spoke ~/azure2-kurz/pipelines ~/azure2-kurz/policy-as-code .
git init -q -b main && git add .
git -c user.name="student" -c user.email="student@acmesoft.example" commit -qm "Kopie kódu z kurzu AZURE2"
gh auth login --hostname github.com --git-protocol https --web
gh repo create azure2-kurz --public --source . --remote origin --push
```

Bez `gh`: na GitHubu **New repository** `azure2-kurz`, **Public**, **Add a README file**, pak **Add file** →
**Upload files** a přetáhněte složky `hub-spoke`, `pipelines`, `policy-as-code` (nejvýš 100 souborů najednou).
Zkontrolujte, že se nahrál i skrytý soubor `policy-as-code/checkov/.checkov.yaml`. Prohlížeč skryté soubory může
vynechat, pak ho vytvořte ručně přes **Create new file**, jinak selže krok Checkov.

Od této chvíle je postup pro obě varianty stejný, „vaše repo“ znamená `<váš-účet>/azure2-kurz`.

**Varianta skriptem (doporučená):**

```bash
cd ~/azure2-kurz
./pipelines/github-actions/setup-oidc.sh s01 <váš-účet>/azure2-kurz
```

Skript zjistí z GitHubu čísla vašeho účtu a repa, protože je nová repa mají v tokenu. Pak vytvoří RG `rg-iac-prod-weu-s01`, identitu `mi-github-hubspoke-weu-s01`, tři federovaná přihlášení, roli
Contributor na předplatné a účet úložiště `sttfstateweus01` pro stav Terraformu (když je název v Azure obsazený, přidá k němu čtyři znaky).
Trvá 2–5 minut a na konci vypíše pět hodnot pro GitHub.

**Varianta po krocích příkazy az (pro pochopení, dělá totéž co skript):**

```bash
RG=rg-iac-prod-weu-$SUF; MI=mi-github-hubspoke-weu-$SUF     # SUF a LOC z promenne.sh
REPO=<váš-účet>/azure2-kurz
az group create -n $RG -l $LOC
az identity create -g $RG -n $MI -l $LOC
OWNER_ID=$(curl -s https://api.github.com/repos/$REPO | python3 -c 'import sys,json; print(json.load(sys.stdin)["owner"]["id"])')
REPO_ID=$(curl -s https://api.github.com/repos/$REPO | python3 -c 'import sys,json; print(json.load(sys.stdin)["id"])')
P="repo:${REPO%%/*}@$OWNER_ID/${REPO#*/}@$REPO_ID"
for fc in production:environment:production pr:pull_request main:ref:refs/heads/main; do
  az identity federated-credential create -g $RG --identity-name $MI --name github-${fc%%:*} \
    --issuer https://token.actions.githubusercontent.com --subject "$P:${fc#*:}" \
    --audiences api://AzureADTokenExchange
done
PID=$(az identity show -g $RG -n $MI --query principalId -o tsv)
az role assignment create --role Contributor --assignee-principal-type ServicePrincipal \
  --assignee-object-id "$PID" --scope /subscriptions/$(az account show --query id -o tsv)
```

1. Identita `mi-github-hubspoke-weu-s01` je user-assigned managed identity, GitHub se za ni přihlásí bez hesla.
2. Čísla účtu a repa (`owner.id`, `id`) vrací veřejné API GitHubu. Nová repa je mají v subjectu tokenu, bez nich
   federované přihlášení nefunguje.
3. Tři federovaná přihlášení: environment `production`, pull request a větev `main`. Issuer a audience jsou pevné
   hodnoty GitHubu a Entra ID.
4. Role Contributor na předplatné, aby pipeline mohla nasazovat. Účet úložiště pro stav Terraformu založí jen skript.

V portálu uvidíte **Managed Identities › mi-github-hubspoke-weu-s01 › Settings › Federated credentials** tři záznamy
a v **Subscriptions › Access control (IAM) › Role assignments** roli Contributor pro tuto identitu.

**Ve sdíleném předplatném** přidejte skriptu třetí parametr s názvem své RG
(`./setup-oidc.sh s01 <účet>/azure2-kurz <vaše-rg>`): role pak platí jen na vaši RG. s `single_resource_group = "<vaše-rg>"` v `s01.tfvars` Terraform zakládá vše jen ve vaší RG a role na ní stačí.

**Přesun stavu do Azure Storage.** Pipeline musí vidět stejný stav jako vy, jinak by síť chtěla založit znovu.
V Cloud Shellu (hodnotu `TFSTATE_SA` vypsal skript):

```bash
cd ~/azure2-kurz/hub-spoke/terraform
rm backend_override.tf
terraform init -migrate-state -force-copy \
  -backend-config="resource_group_name=rg-iac-prod-weu-s01" \
  -backend-config="storage_account_name=<TFSTATE_SA>" \
  -backend-config="container_name=tfstate" -backend-config="key=hub-spoke.tfstate" \
  -backend-config="use_azuread_auth=true"
terraform plan -var-file=s01.tfvars          # No changes, teď už nad stavem v Azure Storage
```

Kontrola: `az storage blob list --account-name <TFSTATE_SA> -c tfstate --auth-mode login --query [].name -o tsv` vypíše
`hub-spoke.tfstate`. V portálu uvidíte účet úložiště › **Data storage** › **Containers** › `tfstate` s tímto blobem.
Místní `terraform.tfstate` můžete smazat.

## Část D – workflow, pull request, schválení (30 min)

Všechno v této části děláte ve webovém rozhraní GitHubu ve svém repu.

1. **Jen fork:** **Actions** → **I understand my workflows, go ahead and enable them** (ve forku jsou workflow vypnuté).
2. **Settings** → **Secrets and variables** → **Actions** → záložka **Variables** → **New repository variable**.
   Založte `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `TFSTATE_RG`, `TFSTATE_SA` s hodnotami
   ze skriptu. Jsou to identifikátory bez hesla, proto patří do Variables.
3. **Settings** → **Environments** → **New environment** → `production` → zaškrtněte **Required reviewers**, přidejte
   sebe → **Save protection rules**.
4. **Code** → **Add file** → **Create new file**. Název `.github/workflows/hub-spoke-terraform.yml`, obsah zkopírujte
   z `pipelines/github-actions/hub-spoke-terraform.yml`. V `hub-spoke/terraform/s01.tfvars` (tlačítko tužky) přepište
   `suffix` a `owner_email` stejně jako v části A. Obojí **Commit changes** přímo do `main`. Změna parametrů spustí
   první běh na `main`. Plán končí `No changes` (síť už stojí z části A a stav je v Azure Storage), úloha
   **Apply (po schválení)** čeká na schválení. Můžete ji schválit, nebo běh zrušit (**Cancel workflow**).
   Ve variantě C2 už parametry upravené máte, první běh tam spustí až pull request v kroku 5.
5. Změnu udělejte přes pull request: otevřete `hub-spoke/terraform/variables.tf`, tužka, a ve výchozí hodnotě
   proměnné `spokes` přidejte spoku `eshop` do `subnets` řádek
   `snet-web = { prefix = "10.2.2.0/24", route_table = false }`. **Commit changes** →
   **Create a new branch** `pridat-snet-web` → **Propose changes** → **Create pull request**. Ve forku nejdřív zkontrolujte
   pole **base repository**. Musí v něm být vaše repo, GitHub nabízí původní repo kurzu.
6. V pull requestu sledujte **Checks**: úloha `Fmt, validate, Checkov, plan a conftest` musí být zelená. Otevřete její
   log, krok **terraform plan**: `Plan: 3 to add, 0 to change, 0 to destroy` (podsíť `snet-web`, její NSG a jejich
   přiřazení).
7. **Merge pull request**. Spustí se workflow na `main`, úloha **Apply (po schválení)** čeká se stavem
   *Waiting*. **Review deployments** → zaškrtněte `production` → **Approve and deploy**.
8. Ověřte: `az network vnet subnet list -g rg-eshop-prod-weu-s01 --vnet-name vnet-eshop-prod-weu-s01 --query [].name -o tsv`
   vypíše i `snet-web`. V portálu uvidíte `vnet-eshop-prod-weu-s01` › **Subnets** s podsítí `snet-web`.

## Část E – nález v pull requestu a oprava (pro rychlé, 15 min)

1. Nová větev a pull request: do `hub-spoke/terraform/main.tf` přidejte na konec

   ```hcl
   resource "azurerm_public_ip" "jump" {
     name                = "pip-jump-erp-prod-weu-s01"
     resource_group_name = local.spoke_rg_names["erp"]
     location            = var.location
     allocation_method   = "Static"
     sku                 = "Standard"
     tags                = local.spoke_tags["erp"]
   }
   ```

2. Úloha `plan` skončí červeně v kroku **conftest nad plánem** s hláškou
   `azurerm_public_ip.jump: veřejná IP je povolená jen pro firewall v hubu (pip-afw-*)`.
   Chyba se našla v pull requestu, dřív než by ji v Azure zastavila Azure Policy z Workshopu 1.
3. Opravte: blok smažte v téže větvi (commit). Kontrola zezelená. Pull request zavřete bez merge (**Close pull request**).

## Hotovo, když

- opakovaný `terraform plan -var-file=s01.tfvars` v části A končí `No changes`;
- `conftest test … plan.json` z vašeho plánu končí `0 failures`;
- kontejner `tfstate` ve vašem účtu úložiště obsahuje blob `hub-spoke.tfstate`;
- v GitHubu **Actions** běh `hub-spoke-terraform` na `main` má zelenou úlohu **Apply (po schválení)** se záznamem
  o schválení (*approved by* vy);
- `az network vnet subnet list -g rg-eshop-prod-weu-s01 --vnet-name vnet-eshop-prod-weu-s01 --query "[].name" -o tsv`
  vypíše i `snet-web`;
- ve **Variables** ani **Secrets** vašeho repa není žádné heslo ani klientský tajný klíč.

Vše, co je vidět v Azure, zkontroluje skript (jen čte, u každého bodu vypíše OK nebo CHYBA s radou):

```bash
bash ~/azure2-kurz/labs/06-iac-hub-spoke-pipeline/overeni.sh s01
```

Síť z části A kontroluje vždy. Stav v Azure Storage a pipeline (části C a D) přeskočí, dokud neexistuje identita pro GitHub.

## Pasti

- **`AADSTS700213` / „No matching federated identity record found“**: subject neodpovídá. Hláška obsahuje subject, který
  GitHub opravdu poslal (*presented assertion subject*). Zkopírujte ho a vložte do federovaného přihlášení identity.
  Repa vytvořená, přejmenovaná nebo převedená po 15. 7. 2026 mají tvar
  `repo:<účet>@<číslo účtu>/azure2-kurz@<číslo repa>:environment:production`, starší repa tvar bez čísel. Koncovka je
  u pull requestu `:pull_request`, u push na `main` `:ref:refs/heads/main`. Zástupné znaky nejsou podporované.
- **Smazali jste repo a vytvořili nové se stejným názvem:** má nové číslo, spusťte znovu `setup-oidc.sh`.
- **Úloha nečeká na schválení:** Required reviewers jsou na plánech GitHub Free, Pro a Team jen ve veřejných repech.
  Repo nechte veřejné (v něm žádné tajemství není).
- **`AADSTS70021`** hned po vytvoření federovaného přihlášení: propagace trvá několik minut, spusťte znovu.
- **`AuthorizationFailed` při plan nebo apply**: chybí role Contributor pro identitu, nebo je přiřazená jen na RG
  (sdílené předplatné, viz část C). Nové přiřazení role se projeví do několika minut.
- **`RequestDisallowedByPolicy`**: platí na vás iniciativa z Workshopu 1 a pojistka lektora. Zkontrolujte region
  a tagy, firewall nezapínejte.
- **Workflow se nespustil:** ve forku musíte Actions nejdřív povolit (část D, krok 1); filtr `paths` spouští workflow
  jen při změně v `hub-spoke/terraform/**`. Ručně: **Actions** → workflow → **Run workflow**.
- **Terraform: `subscription_id is a required provider property`**: azurerm 4 a novější chce
  `ARM_SUBSCRIPTION_ID` (v Cloud Shellu `export`, v pipeline je v `env`).
- **`AnotherOperationInProgress` u peeringu**: dvě změny peeringu na téže síti najednou, stačí `terraform apply` zopakovat.
- **Plán v pipeline chce založit 38 zdrojů**, přestože síť stojí: stav zůstal místně v Cloud Shellu. Udělejte přesun
  stavu z části C a běh spusťte znovu.
- **`Error acquiring the state lock`**: stav právě zamkl jiný běh (pipeline, nebo váš Cloud Shell). Počkejte, až doběhne.
  Po spadlém běhu ho uvolní `terraform force-unlock <ID z hlášky>`.

## Varianta pro sdílené předplatné

Ve sdíleném předplatném nastavte `single_resource_group` v `s01.tfvars` na svou resource group, vše se nasadí do ní.
Identitě pro GitHub stačí role na vaši RG (část C).

## Úklid

```bash
bash ~/azure2-kurz/labs/06-iac-hub-spoke-pipeline/uklid.sh s01              # jen vypíše, co by smazal
bash ~/azure2-kurz/labs/06-iac-hub-spoke-pipeline/uklid.sh s01 --provest    # opravdu smaže
gh auth logout                                                             # jen když jste použili variantu C2
```

Skript smaže resource groups `rg-{hub,erp,eshop,data}-{prod,dev}-weu-s01`, skupinu `rg-iac-prod-weu-s01` s identitou
a stavem a přiřazení role identity. Místní soubory stavu v Cloud Shellu smažte sami:
`rm -f ~/azure2-kurz/hub-spoke/terraform/{terraform.tfstate*,backend_override.tf,tfplan,plan.json}`. Ve sdíleném předplatném smažte sítě ručně ze své resource group.
Repo na GitHubu můžete ponechat, bez identity se do Azure nepřihlásí.

## Řešení

### Část A

`Plan: 38 to add`: 4 RG, 4 sítě, 10 podsítí (Terraform je vede jako samostatné zdroje), 7 NSG (2 v hubu pro
`snet-dns-in` a `snet-dns-out`, 5 ve spocích), 7 přiřazení NSG k podsíti a 6 peeringů. Opakovaný plán: `No changes`.

### Část B

Conftest na vlastním plánu: `0 failures`. Na `plan-bad.json`: `10 tests, 6 passed, 0 warnings, 4 failures`.

### Části C a D

```text
az identity federated-credential list -g rg-iac-prod-weu-s01 --identity-name mi-github-hubspoke-weu-s01 --query "[].subject" -o tsv
repo:<účet>@<číslo účtu>/azure2-kurz@<číslo repa>:pull_request
repo:<účet>@<číslo účtu>/azure2-kurz@<číslo repa>:ref:refs/heads/main
repo:<účet>@<číslo účtu>/azure2-kurz@<číslo repa>:environment:production
```

Plán v pull requestu: `Plan: 3 to add, 0 to change, 0 to destroy`, tedy
`module.spoke["eshop"].azurerm_subnet.this["snet-web"]`, `…azurerm_network_security_group.this["snet-web"]`
a `…azurerm_subnet_network_security_group_association.this["snet-web"]`.

### Část E

```text
FAIL - hub-spoke/terraform/plan.json - main - azurerm_public_ip.jump: veřejná IP je povolená jen pro firewall v hubu (pip-afw-*)
```

### Časté chyby

- Hodnoty zadané jako **Secrets** místo **Variables**: workflow čte `vars.AZURE_CLIENT_ID`, prázdná hodnota skončí
  chybou `Login failed … client-id`. Buď přesuňte do Variables, nebo v YAML změňte `vars.` na `secrets.`.
- Environment pojmenovaný `Production` s velkým P: subject je pak `environment:Production` a neodpovídá
  federovanému přihlášení.
- Pipeline spuštěná dřív než přesun stavu: plán chce zakládat zdroje a apply hlásí `a resource with the ID … already
  exists - to be managed via Terraform this resource needs to be imported`. Udělejte přesun stavu z části C.
