#!/bin/bash

set -e

VM="$1"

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
make reset VM="$VM"
echo ""

echo "Verify the Reset..."
echo "ls ~/"
ssh "$VM" "test -e ~/test.txt"
