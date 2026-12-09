#!/usr/bin/env bash

set -euo pipefail

VM="${1:-ansible-lab}"

echo "Check VM status..."
vm status "$VM"
echo ""

echo "Check VM snaps..."
vm snaps "$VM"
echo ""

echo "check for file in Home dir..."
echo -e "ls ~/\n"
ssh "$VM" "ls ~/"

echo "Create a file in the Home dir..."
echo 'echo "Hello, World!!" >> ~/test.txt'
ssh "$VM" 'echo "Hello, World!!" >> ~/test.txt'

echo -e "\nVerfiy the file change..."
echo "cat ~/test.txt"
ssh "$VM" "cat ~/test.txt"
echo ""

echo -e "Reset the VM...\n"
make -s reset VM="$VM"
echo ""

echo "Verify the reset..."
if ssh "$VM" "test -e ~/test.txt"; then
	echo "FAIL: ~/test.txt survived the reset"
	exit 1
fi
echo "PASS: VM is back at the fresh snapshot"
