#!/usr/bin/env bash
# Checks inbound nftables policy from outside the host.
# A dropped port times out (exit 124); an open or merely closed port answers at once.
set -Eeuo pipefail

IP="${1:?Usage: $0 <vm-ip>}"

# Exit status of a 3s TCP connect: 0 = connected, 1 = refused, 124 = no answer (dropped).
probe() {
	# shellcheck disable=SC2016  # $1/$2 expand in the inner bash
	timeout 3 bash -c 'echo > "/dev/tcp/$1/$2"' _ "$IP" "$1" 2>/dev/null
}

# Reachable first: if the host is down, every port would "time out" and pass.
for port in 22 80 3000; do
	if probe "$port"; then
		echo "PASS: $port reachable"
	else
		echo "FAIL: $port unreachable"
		exit 1
	fi
done

for port in 8080 3100 9090 9093 9100 12345; do
	status=0
	probe "$port" || status=$?
	if [[ $status -ne 124 ]]; then
		echo "FAIL: $port answered (exit $status), expected drop"
		exit 1
	fi
	echo "PASS: $port dropped"
done
