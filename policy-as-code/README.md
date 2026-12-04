# policy-as-code – kontroly infrastruktury před nasazením

Pravidla AcmeSoft jako kód, která běží v pipeline dřív, než se cokoli nasadí. Doplňují Azure Policy
(ta platí v Azure při nasazení, tyhle kontroly chytí chybu už v pull requestu).

| Složka | Nástroj | Co kontroluje |
|---|---|---|
| [`checkov/.checkov.yaml`](checkov/.checkov.yaml) | Checkov | konfigurace pro celé repo: frameworky, výjimky s důvodem, SARIF výstup |
| [`checkov/.trivyignore.yaml`](checkov/.trivyignore.yaml) | Trivy | výjimky pro `trivy config` (nástupce tfsec) |
| [`conftest/policy/`](conftest/policy/) | Conftest (OPA, jazyk Rego) | vlastní pravidla nad Terraform plánem: tagy, regiony, NSG, privátní podsítě, veřejné IP, účty úložiště |
| [`conftest/examples/`](conftest/examples/) | Conftest | výřez plánu (`terraform show -json`) s chybami a bez chyb |
| [`examples/tfstate-nalez/`](examples/tfstate-nalez/) | Checkov, Trivy | účet úložiště pro Terraform state s typickými chybami |
| [`examples/tfstate-oprava/`](examples/tfstate-oprava/) | Checkov, Trivy | totéž opravené, zbylé výjimky s důvodem v komentáři |
| [`vystupy/`](vystupy/) | – | skutečné výstupy nástrojů z 27. 11. 2026 (Checkov 3.4.11, Trivy 0.76.2, Conftest 0.71.1) |

## Jak spustit (lokálně v Dockeru nebo v Cloud Shellu)

```bash
cd azure2-kurz
# Checkov: statická kontrola Terraform a Bicep
docker run --rm -v "$PWD":/w -w /w bridgecrew/checkov --config-file policy-as-code/checkov/.checkov.yaml -d hub-spoke
docker run --rm -v "$PWD":/w bridgecrew/checkov -d /w/policy-as-code/examples/tfstate-nalez --compact
# Trivy (tfsec je dnes součástí Trivy)
docker run --rm -v "$PWD":/w aquasec/trivy config /w/policy-as-code/examples/tfstate-nalez
# Conftest: testy pravidel a kontrola plánu
cd policy-as-code/conftest
docker run --rm -v "$PWD":/w -w /w openpolicyagent/conftest verify -p policy
docker run --rm -v "$PWD":/w -w /w openpolicyagent/conftest test -p policy examples/plan-bad.json
```

V Cloud Shellu Docker není. Checkov nainstalujete do uživatelského profilu (`pip install --user checkov`,
pak `~/.local/bin/checkov -d hub-spoke`), conftest stáhnete jako jeden binární soubor z GitHubu (Releases projektu
open-policy-agent/conftest). Nejjednodušší je nechat kontroly běžet v pipeline.

## Nález a oprava (krátce)

Checkov na `examples/tfstate-nalez` hlásí 13 neúspěšných kontrol z 18 (anonymní přístup k blobům, sdílené klíče,
chybí soft delete, chybí zásada vypršení SAS, LRS…), Trivy 6 nálezů. Opravená verze projde: Checkov 13 úspěšných,
0 neúspěšných, 5 výjimek s důvodem; Trivy 0 nálezů. Každá výjimka (`#checkov:skip=…`, `#trivy:ignore:…`) má v kódu
důvod, výjimka bez důvodu v code review neprojde.

## Kolik to stojí a úklid

Nic se nenasazuje, kontroly běží lokálně nebo v pipeline. Úklid není potřeba.
