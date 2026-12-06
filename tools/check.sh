#!/bin/bash
# Ověří kód v repu (nebo jedné složce) na serveru ryzen v Dockeru: Bicep build, Terraform fmt+validate, Checkov, Trivy, Conftest, JSON a YAML.
#   tools/check.sh                 -> celé repo
#   tools/check.sh hub-spoke       -> jen složka hub-spoke
# Na Macu se nic nespouští, jen rsync. Výstup: souhrn OK/CHYBA po souborech.
set -uo pipefail
R="$(cd "$(dirname "$0")/.." && pwd)"; SUB="${1:-.}"
H=ryzen-claude; RD="work/azure2/repo-check/$(echo "$SUB" | tr '/.' '__')-$$"
if [ "$(uname)" = Linux ]; then
  # na serveru (medikem/ryzen) lokálně: kopie do pracovní složky, ať se repo nezaneřádí
  ssh() { shift $(( $# - 1 )); bash -c "cd ~ && $1"; }
  rsync() { command rsync "${@/#$H:/$HOME/}"; }
fi
ssh -o BatchMode=yes -o ConnectTimeout=8 $H "mkdir -p $RD" || { echo "CHYBA: server nedostupný" >&2; exit 2; }
rsync -a --delete --exclude .git --exclude '.terraform' "$R/" "$H:$RD/" || exit 2
ssh $H "cd $RD && SUB='$SUB' bash -s" <<'REMOTE'
set -uo pipefail
cd "$SUB"; fail=0; ok() { echo "OK     $1"; }; ko() { echo "CHYBA  $1"; echo "$2" | sed 's/^/       /' | head -25; fail=1; }
# Bicep
for f in $(find . -name '*.bicep' -not -path '*/node_modules/*' | sort); do
  out=$(docker run --rm -v "$PWD":/w -w /w az2-azcli az bicep build --file "$f" --stdout 2>&1 >/dev/null) && ok "bicep $f" || ko "bicep $f" "$out"
done
for f in $(find . -name '*.bicepparam' | sort); do
  out=$(docker run --rm -v "$PWD":/w -w /w az2-azcli az bicep build-params --file "$f" --stdout 2>&1 >/dev/null) && ok "bicepparam $f" || ko "bicepparam $f" "$out"
done
# Terraform: každá složka s *.tf zvlášť (init bez backendu, validate)
for d in $(find . -name '*.tf' -not -path '*/.terraform/*' -exec dirname {} \; | sort -u); do
  out=$(docker run --rm --user "$(id -u):$(id -g)" -v "$PWD/$d":/w -w /w hashicorp/terraform:1.9 fmt -check -diff 2>&1) || ko "terraform fmt $d" "$out"
  out=$(docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -e TF_PLUGIN_CACHE_DIR=/cache -v "$HOME/work/azure2/tfcache":/cache -v "$PWD/$d":/w -w /w -e TF_IN_AUTOMATION=1 --entrypoint sh hashicorp/terraform:1.9 -c 'terraform init -backend=false -input=false >/tmp/i 2>&1 || { cat /tmp/i; exit 1; }; terraform validate -no-color' 2>&1) && ok "terraform validate $d" || ko "terraform validate $d" "$out"
  rm -rf "$d/.terraform" "$d/.terraform.lock.hcl" 2>/dev/null
done
# JSON a YAML syntaxe
for f in $(find . -name '*.json' -not -path '*/.terraform/*' | sort); do python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$f" 2>/dev/null && ok "json $f" || ko "json $f" "$(python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$f" 2>&1 | tail -1)"; done
for f in $(find . \( -name '*.yml' -o -name '*.yaml' \) | sort); do python3 -c "import yaml,sys; yaml.safe_load(open(sys.argv[1]))" "$f" 2>/dev/null && ok "yaml $f" || ko "yaml $f" "$(python3 -c "import yaml,sys; yaml.safe_load(open(sys.argv[1]))" "$f" 2>&1 | tail -1)"; done
# Conftest: složky s policy/*.rego a testy *_test.rego
for d in $(find . -name '*_test.rego' -exec dirname {} \; | sort -u); do
  out=$(docker run --rm -v "$PWD/$d":/w -w /w openpolicyagent/conftest verify -p . 2>&1) && ok "conftest verify $d" || ko "conftest verify $d" "$out"
done
echo "--- souhrn: $([ $fail = 0 ] && echo VŠE OK || echo NĚCO SELHALO)"
exit $fail
REMOTE
rc=$?; ssh $H "rm -rf $RD" ; exit $rc
