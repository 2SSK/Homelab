#!/usr/bin/env bash

set -euo pipefail

if [ "$#" -eq 0 ]; then
	echo "WARNING: No playbook specified."
	echo "Usage: $0 <playbook>"
	exit 1
fi

PLAYBOOK="$1"

echo "Applying..."
make -s apply PLAYBOOK="$PLAYBOOK"

echo -e "Checking idempotency...\n"

output=$(make -s apply PLAYBOOK="$PLAYBOOK" 2>&1) || status=$?

if [[ ${status:-0} -ne 0 ]] || grep -qE 'changed=[1-9]|failed=[1-9]|unreachable=[1-9]' <<<"$output"; then
	echo "FAIL: Playbook failed or was not idempotent."
	echo "$output"
	exit 1
fi

echo "Pass: Playbook is idempotent."
