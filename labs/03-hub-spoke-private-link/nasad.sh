#!/usr/bin/env bash
# Mini-lab 3, hotové řešení jedním během (asi 15 minut i s testy uvnitř VM).
#   bash labs/03-hub-spoke-private-link/nasad.sh s01
. "$(dirname "$0")/../lib/lab.sh"
lab_start "Mini-lab 3, hotové řešení" "$@"
exec bash "$(dirname "$0")/../../hub-spoke/cli/vse.sh" "$SUF"
