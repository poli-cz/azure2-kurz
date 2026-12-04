# Lab 06 – Hub-spoke z kódu a pipeline s kontrolou a schválením (volitelný)

**Čas:** 60–90 minut (Den 2, rezerva po 16:50 nebo samostudium). **Cena:** do 1 Kč. Virtuální sítě, peering
bez provozu, NSG, managed identita a federovaná přihlášení jsou zdarma. Účet úložiště pro stav (Hot GRS) stojí
0,0392 USD za GB a měsíc (listopad 2026), soubor stavu má desítky kB.
Firewall zůstává vypnutý. **Potřebujete vlastní účet na GitHubu** (zdarma).

Kód: [`hub-spoke/bicep/`](../hub-spoke/bicep/), [`hub-spoke/terraform/`](../hub-spoke/terraform/),
[`pipelines/github-actions/`](../pipelines/github-actions/), [`policy-as-code/`](../policy-as-code/).
Ve všech názvech nahraďte `s01` svou příponou.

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

1. hub-spoke stojí v Azure z Bicep (hub + 3 spoky, peering, NSG, tagy), nasazený z Cloud Shellu;
2. Terraform pro stejnou síť projde `plan` a vaše vlastní pravidla v conftestu;
3. ve vašem repu na GitHubu běží workflow, které se do Azure přihlásí **bez tajemství** (OIDC přes user-assigned
   managed identity), udělá what-if, kontrolu Checkov a nasadí až po schválení v environment `production`.

## Časový plán

| Minuty | Co děláte |
|---|---|
| 0–15 | Část A: Bicep z Cloud Shellu (what-if, nasazení, kontrola v portálu) |
| 15–30 | Část B: Terraform plan a conftest nad vlastním plánem |
| 30–45 | Část C: vlastní repo, identita pro GitHub, federovaná přihlášení, role |
| 45–75 | Část D: workflow, pull request s what-if, schválení a nasazení |
| 75–90 | Část E (pro rychlé): nález v pull requestu a jeho oprava, úklid |

## Část A – Bicep z Cloud Shellu (15 min)

1. V Cloud Shellu otevřete parametry: `code ~/azure2-kurz/hub-spoke/bicep/main.bicepparam` (nebo `nano` a stejná cesta). Přepište `suffix` na své číslo
   a `ownerEmail` na libovolný e-mail týmu. Uložte (Ctrl+S).
2. Podívejte se, co by se stalo:

   ```bash
   cd ~/azure2-kurz/hub-spoke/bicep
   az deployment sub what-if --location westeurope --name hub-spoke-s01 \
     --template-file main.bicep --parameters main.bicepparam
   ```

   Příkaz nic nemění, jen vypíše, co by nasazení udělalo. Výstup musí končit řádkem
   `Resource changes: 21 to create.` (4 resource groups, 4 sítě, 7 NSG a 6 peeringů).
3. Nasaďte: stejný příkaz s `az deployment sub create`. Trvá 2–4 minuty.
4. **V portálu:** **Subscriptions** → vaše předplatné → **Settings** → **Deployments** → `hub-spoke-s01`
   (stav *Succeeded*, vnořená nasazení `hub-vnet`, `spoke-erp`, …). Pak **Virtual networks** → `vnet-hub-weu-s01`
   → **Settings** → **Peerings**: tři peeringy ve stavu *Connected*.
5. Spusťte what-if znovu. Nesmí ukazovat žádné **Create** ani **Delete**: kód a Azure se shodují. Sítě se mohou objevit
   jako **Modify** s vlastnostmi, které v kódu nejsou (například `privateEndpointNetworkPolicies`). Jsou to výchozí
   hodnoty doplněné Azure, dokumentace tomu říká šum (*noise*) a nasazení je nezmění.

**Jedním příkazem:** celou část A nasadí i `bash ~/azure2-kurz/labs/06-iac-hub-spoke-pipeline/nasad.sh s01`. GitHub ani
úpravu parametrů nepotřebuje a jde pustit opakovaně.

## Část B – Terraform plan a conftest (15 min)

Terraform varianta nasazuje prostředí `dev` (`rg-hub-dev-weu-s01` …), aby se nepletla s Bicep sítí `prod`.

```bash
cd ~/azure2-kurz/hub-spoke/terraform
code s01.tfvars                                   # suffix a owner_email
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
cat > backend_override.tf <<'EOF'
terraform {
  backend "local" {}
}
EOF
terraform init                                    # stav jen místně, vzdálený používá až pipeline
terraform plan -var-file=s01.tfvars -out=tfplan   # očekávejte "Plan: 38 to add, 0 to change, 0 to destroy"
terraform show -json tfplan > plan.json
```

Soubor `backend_override.tf` přepíše vzdálený stav z `versions.tf` místním. Bez něj `plan` skončí chybou
`Backend initialization required`. Do gitu se nedostane, vynechává ho `.gitignore` v této složce.

Stáhněte conftest (jeden binární soubor) a pusťte pravidla AcmeSoft na svůj plán:

```bash
cd ~ && curl -sL https://github.com/open-policy-agent/conftest/releases/download/v0.71.1/conftest_0.71.1_Linux_x86_64.tar.gz | tar xz conftest
~/conftest verify -p ~/azure2-kurz/policy-as-code/conftest/policy                       # testy pravidel
~/conftest test -p ~/azure2-kurz/policy-as-code/conftest/policy ~/azure2-kurz/hub-spoke/terraform/plan.json
```

Výsledek musí být `0 failures`. Pak zkuste chybu: v `s01.tfvars` nastavte `location = "eastus"` a spusťte `plan`.
Terraform odmítne už `validation` v `variables.tf` („AcmeSoft používá jen West Europe a North Europe.“).
Vraťte `westeurope`. Teď otestujte vadný výřez plánu z repa:

```bash
~/conftest test -p ~/azure2-kurz/policy-as-code/conftest/policy ~/azure2-kurz/policy-as-code/conftest/examples/plan-bad.json
```

Čtyři nálezy (`FAIL`): veřejná IP mimo firewall, podsíť bez NSG, podsíť s výchozím odchozím přístupem, chybí tag
`CostCenter`. Pravidla najdete v `policy-as-code/conftest/policy/*.rego`, testy k nim v `*_test.rego`.

Terraform v této části **nenasazujte** (`apply` ne), stačí plán.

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
Contributor na předplatné a účet úložiště `sttfstateweus01` pro Terraform state (když je název v Azure obsazený, přidá k němu čtyři znaky).
Trvá 2–5 minut a na konci vypíše pět hodnot pro GitHub.

**Varianta v portálu (pro pochopení, stačí jedno přihlášení):**

1. **Managed Identities** → **+ Create**: Resource group `rg-iac-prod-weu-s01`, Region *West Europe*,
   Name `mi-github-hubspoke-weu-s01` → **Review + create**.
2. Otevřete `https://api.github.com/repos/<váš-účet>/azure2-kurz` a opište dvě čísla: `id` úplně nahoře (číslo repa)
   a `id` v bloku `owner` (číslo účtu).
3. Identita → **Settings** → **Federated credentials** → **+ Add Credential**. Federated credential scenario
   **Other issuer**. Issuer `https://token.actions.githubusercontent.com`, Subject identifier
   `repo:<účet>@<číslo účtu>/azure2-kurz@<číslo repa>:environment:production`, Name `github-production`, Audience
   `api://AzureADTokenExchange` → **Add**. Scénář *GitHub Actions deploying Azure resources* skládá subject za vás.
   Pokud v něm po vyplnění chybějí čísla za `@`, pro nové repo nebude fungovat.
   Stejně přidejte subject s koncovkou `:pull_request` (Name `github-pr`) a `:ref:refs/heads/main` (Name `github-main`).
4. **Subscriptions** → vaše předplatné → **Access control (IAM)** → **+ Add** → **Add role assignment** →
   **Privileged administrator roles** → **Contributor** → **Members**: *Managed identity*, vyberte
   `mi-github-hubspoke-weu-s01` → **Review + assign**.

**Ve sdíleném předplatném** přidejte skriptu třetí parametr s názvem své RG
(`./setup-oidc.sh s01 <účet>/azure2-kurz <vaše-rg>`): role pak platí jen na vaši RG. Bicep pipeline nasazuje na
úrovni předplatného a s takovou rolí skončí chybou `AuthorizationFailed`; použijte Terraform pipeline
(`hub-spoke-terraform.yml`) s `single_resource_group = "<vaše-rg>"` v `s01.tfvars`.

## Část D – workflow, pull request, schválení (30 min)

Všechno v této části děláte ve webovém rozhraní GitHubu ve svém repu.

1. **Jen fork:** **Actions** → **I understand my workflows, go ahead and enable them** (ve forku jsou workflow vypnuté).
2. **Settings** → **Secrets and variables** → **Actions** → záložka **Variables** → **New repository variable**.
   Založte `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `TFSTATE_RG`, `TFSTATE_SA` s hodnotami
   ze skriptu. Jsou to identifikátory bez hesla, proto patří do Variables.
3. **Settings** → **Environments** → **New environment** → `production` → zaškrtněte **Required reviewers**, přidejte
   sebe → **Save protection rules**.
4. **Code** → **Add file** → **Create new file**. Název `.github/workflows/hub-spoke-bicep.yml`, obsah zkopírujte
   z `pipelines/github-actions/hub-spoke-bicep.yml`. V `hub-spoke/bicep/main.bicepparam` (tlačítko tužky) přepište
   `suffix` a `ownerEmail` stejně jako v části A. Obojí **Commit changes** přímo do `main`. Změna parametrů spustí
   první běh na `main`; jeho úloha **Nasazení (po schválení)** čeká na schválení. Můžete ji schválit (what-if neukáže
   žádné Create ani Delete, síť už stojí z části A) nebo běh zrušit (**Cancel workflow**).
   Ve variantě C2 už parametry upravené máte, první běh tam spustí až pull request v kroku 5.
5. Změnu udělejte přes pull request: otevřete `hub-spoke/bicep/main.bicep`, tužka, a do spoku `eshop` přidejte podsíť
   `{ name: 'snet-web', prefix: '10.2.2.0/24', nsg: true, routeTable: false }`. **Commit changes** →
   **Create a new branch** `pridat-snet-web` → **Propose changes** → **Create pull request**. Ve forku nejdřív zkontrolujte
   pole **base repository**. Musí v něm být vaše repo, GitHub nabízí původní repo kurzu.
6. V pull requestu sledujte **Checks**: `Build, lint a Checkov` a `What-if` musí být zelené. Otevřete log úlohy
   What-if: ukazuje **Modify** na `vnet-eshop-prod-weu-s01` (přidaná podsíť) a **Create** NSG, u ostatních sítí nejvýš šum.
7. **Merge pull request**. Spustí se workflow na `main`, úloha **Nasazení (po schválení)** čeká se stavem
   *Waiting*. **Review deployments** → zaškrtněte `production` → **Approve and deploy**.
8. Ověřte v portálu: `vnet-eshop-prod-weu-s01` → **Subnets** obsahuje `snet-web`.

## Část E – nález v pull requestu a oprava (pro rychlé, 15 min)

1. Vytvořte i druhý workflow `.github/workflows/hub-spoke-terraform.yml` (obsah z `pipelines/github-actions/`),
   v `hub-spoke/terraform/s01.tfvars` přepište `suffix` a `owner_email`, commit do `main`. Běh na `main` udělá plán
   a úloha **Apply (po schválení)** čeká. Neschvalujte ji (**Cancel workflow**), jinak se nasadí síť `dev`.
2. Nová větev a pull request: do `hub-spoke/terraform/main.tf` přidejte na konec

   ```hcl
   resource "azurerm_public_ip" "jump" {
     name                = "pip-jump-erp-dev-weu-s01"
     resource_group_name = local.spoke_rg_names["erp"]
     location            = var.location
     allocation_method   = "Static"
     sku                 = "Standard"
     tags                = local.spoke_tags["erp"]
   }
   ```

3. Úloha `plan` skončí červeně v kroku **conftest nad plánem** s hláškou
   `azurerm_public_ip.jump: veřejná IP je povolená jen pro firewall v hubu (pip-afw-*)`.
   Chyba se našla v pull requestu, dřív než by ji v Azure zastavila Azure Policy z Workshopu 1.
4. Opravte: blok smažte v téže větvi (commit). Kontrola zezelená. Pull request zavřete bez merge (**Close pull request**).

## Hotovo, když

- opakovaný `az deployment sub what-if … main.bicepparam` v části A (před pull requestem) neukazuje žádné Create ani Delete;
- `conftest test … plan.json` z vašeho Terraform plánu končí `0 failures`;
- v GitHubu **Actions** běh `hub-spoke-bicep` na `main` má zelenou úlohu **Nasazení (po schválení)** se záznamem
  o schválení (*approved by* vy);
- `az network vnet subnet list -g rg-eshop-prod-weu-s01 --vnet-name vnet-eshop-prod-weu-s01 --query "[].name" -o tsv`
  vypíše i `snet-web`;
- ve **Variables** ani **Secrets** vašeho repa není žádné heslo ani klientský tajný klíč.

Vše, co je vidět v Azure, zkontroluje skript (jen čte, u každého bodu vypíše OK nebo CHYBA s radou):

```bash
bash ~/azure2-kurz/labs/06-iac-hub-spoke-pipeline/overeni.sh s01
```

Síť z části A kontroluje vždy. Pipeline (části C a D) přeskočí, dokud neexistuje identita pro GitHub.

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
- **`AuthorizationFailed` při what-if**: chybí role Contributor pro identitu, nebo je přiřazená jen na RG
  (sdílené předplatné, viz část C). Nové přiřazení role se projeví do několika minut.
- **`RequestDisallowedByPolicy`**: platí na vás iniciativa z Workshopu 1 a pojistka lektora. Zkontrolujte region
  a tagy, firewall nezapínejte.
- **Workflow se nespustil:** ve forku musíte Actions nejdřív povolit (část D, krok 1); filtr `paths` spouští workflow
  jen při změně v `hub-spoke/bicep/**`. Ručně: **Actions** → workflow → **Run workflow**.
- **Terraform: `subscription_id is a required provider property`**: azurerm 4 a novější chce
  `ARM_SUBSCRIPTION_ID` (v Cloud Shellu `export`, v pipeline je v `env`).
- **`AnotherOperationInProgress` u peeringu**: dvě změny peeringu na téže síti najednou; Bicep má proto
  `@batchSize(1)`, stačí nasazení zopakovat.

## Varianta pro sdílené předplatné

Ve sdíleném předplatném nastavte `singleResourceGroup` (Bicep) nebo `single_resource_group` (Terraform) na svou
resource group; vše se nasadí do ní. Pipeline dělejte s Terraformem a rolí na vaši RG (část C).

## Úklid

```bash
bash ~/azure2-kurz/labs/06-iac-hub-spoke-pipeline/uklid.sh s01              # jen vypíše, co by smazal
bash ~/azure2-kurz/labs/06-iac-hub-spoke-pipeline/uklid.sh s01 --provest    # opravdu smaže
gh auth logout                                                             # jen když jste použili variantu C2
```

Skript smaže resource groups `rg-{hub,erp,eshop,data}-{prod,dev}-weu-s01`, skupinu `rg-iac-prod-weu-s01` s identitou
a stavem a přiřazení role identity. Ve sdíleném předplatném smažte sítě ručně ze své resource group.
Repo na GitHubu můžete ponechat, bez identity se do Azure nepřihlásí.

## Řešení

### Část A

What-if prvního nasazení vypíše jako **Create** 4 resource groups, 4 sítě (podsítě jsou jejich součástí), 7 NSG
(2 v hubu pro `snet-dns-in` a `snet-dns-out`, 5 ve spocích) a 6 peeringů. Dohromady 21. Opakovaný what-if: žádné **Create**
ani **Delete**, **NoChange** nebo šum u sítí, případně **Ignore** u zdrojů, které šablona nespravuje.

### Část B

`Plan: 38 to add`: 4 RG, 4 sítě, 10 podsítí (Terraform je vede jako samostatné zdroje), 7 NSG, 7 asociací NSG
s podsítí a 6 peeringů. Conftest na vlastním plánu: `0 failures`.
Na `plan-bad.json`: `10 tests, 6 passed, 0 warnings, 4 failures`.

### Části C a D

```text
az identity federated-credential list -g rg-iac-prod-weu-s01 --identity-name mi-github-hubspoke-weu-s01 --query "[].subject" -o tsv
repo:<účet>@<číslo účtu>/azure2-kurz@<číslo repa>:pull_request
repo:<účet>@<číslo účtu>/azure2-kurz@<číslo repa>:ref:refs/heads/main
repo:<účet>@<číslo účtu>/azure2-kurz@<číslo repa>:environment:production
```

What-if v pull requestu: `~ Microsoft.Network/virtualNetworks/vnet-eshop-prod-weu-s01` s přidanou podsítí
`snet-web` a `+ Microsoft.Network/networkSecurityGroups/nsg-eshop-prod-weu-s01-snet-web`.

### Část E

```text
FAIL - hub-spoke/terraform/plan.json - main - azurerm_public_ip.jump: veřejná IP je povolená jen pro firewall v hubu (pip-afw-*)
```

### Časté chyby

- Hodnoty zadané jako **Secrets** místo **Variables**: workflow čte `vars.AZURE_CLIENT_ID`, prázdná hodnota skončí
  chybou `Login failed … client-id`. Buď přesuňte do Variables, nebo v YAML změňte `vars.` na `secrets.`.
- Environment pojmenovaný `Production` s velkým P: subject je pak `environment:Production` a neodpovídá
  federovanému přihlášení.
- Bicep i Terraform do stejných RG: Terraform pak hlásí `a resource with the ID … already exists - to be managed via
  Terraform this resource needs to be imported`. Proto Terraform varianta používá `dev`.
