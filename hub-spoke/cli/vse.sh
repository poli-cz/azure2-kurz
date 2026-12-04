#!/usr/bin/env bash
# Celý mini-lab 3 jedním během: sítě, VM, Private Link, kontrola nastavení a testy uvnitř VM (asi 15 minut).
# Spuštění: bash vse.sh s01        bez testů uvnitř VM: bash vse.sh s01 --bez-testu
set -euo pipefail
cd "$(dirname "$0")"
S="${1:?přípona účastníka, například s01}"
for k in 01-site.sh 02-vm.sh 03-private-link.sh; do echo; echo "##### $k"; bash "$k" "$S"; done
echo; echo "##### kontrola nastavení"
bash ../../labs/03-hub-spoke-private-link/overeni.sh "$S" || true
if [ "${2:-}" != "--bez-testu" ]; then echo; echo "##### testy uvnitř VM"; bash 04-testy.sh "$S"; fi
