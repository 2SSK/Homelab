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

output=$(make -s check PLAYBOOK="$PLAYBOOK" 2>&1)
if grep -qE 'changed=[1-9]' <<<"$output"; then
	echo "FAIL: Playbook is not idempotent."
	exit 1
fi

echo "Pass: Playbook is idempotent."
