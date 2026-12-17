#!/usr/bin/env bash
set -Eeuo pipefail

IP="${1:?Usage: $0 <vm-ip>}"
probe_started=false

cleanup() {
	if [[ "$probe_started" == true ]]; then
		ssh "$IP" 'sudo systemctl stop probe.service' ||
			echo "WARNING: Could not stop probe.service" >&2
	fi
}
trap cleanup EXIT

echo "Starting probe on $IP..."

ssh "$IP" \
	'sudo systemd-run --unit=probe --collect timeout 30 python3 -m http.server 8080'

probe_started=true

# Wait until the listener is ready on the VM.
ssh "$IP" '
    for _ in {1..10}; do
        python3 -c "import socket; socket.create_connection((\"127.0.0.1\", 8080), 1).close()" \
            && exit 0
        sleep 0.5
    done
    echo "FAIL: Probe did not start" >&2
    exit 1
'

# Port 8080 must time out (nftables drop).
# shellcheck disable=SC2016
if timeout 5 bash -c 'echo > /dev/tcp/$1/8080' _ "$IP" 2>/dev/null; then
	echo "FAIL: Port 8080 is reachable"
	exit 1
else
	status=$?
	if [[ "$status" -ne 124 ]]; then
		echo "FAIL: Port 8080 returned unexpected exit code $status"
		exit 1
	fi
	echo "PASS: Port 8080 is blocked"
fi

# Port 9100 (node_exporter) must time out from outside.
# shellcheck disable=SC2016
if timeout 5 bash -c 'echo > /dev/tcp/$1/9100' _ "$IP" 2>/dev/null; then
	echo "FAIL: Port 9100 is reachable"
	exit 1
else
	status=$?
	if [[ "$status" -ne 124 ]]; then
		echo "FAIL: Port 9100 returned unexpected exit code $status"
		exit 1
	fi
	echo "PASS: Port 9100 is blocked"
fi

# Port 22 must be reachable.
# shellcheck disable=SC2016
if timeout 5 bash -c 'echo > /dev/tcp/$1/22' _ "$IP" 2>/dev/null; then
	echo "PASS: Port 22 is reachable"
else
	echo "FAIL: Port 22 is unreachable"
	exit 1
fi

echo "Firewall tests passed"
