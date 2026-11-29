#!/bin/bash
# Starts two sshd containers (tx-a on :2201, tx-b on :2202, shared network),
# runs the integration tests, tears everything down. Run from the rust/ dir
# on a Linux box with Docker (never on the Mac).
set -euo pipefail
cd "$(dirname "$0")/../.."
W=$(mktemp -d); trap 'docker rm -f tx-a tx-b >/dev/null 2>&1 || true; docker network rm txnet >/dev/null 2>&1 || true; rm -rf "$W"' EXIT
ssh-keygen -q -t ed25519 -N "" -f "$W/key" -C tx-key
ssh-keygen -q -t ed25519 -N "s3cret-pass" -f "$W/key_enc" -C tx-key-enc
PUBS="$(cat "$W/key.pub")
$(cat "$W/key_enc.pub")"
docker build -q -t termiux-test-sshd tests/docker >/dev/null
docker network create txnet >/dev/null
for n in a b; do
  p=$([ $n = a ] && echo 2201 || echo 2202)
  docker run -d --name tx-$n --hostname tx-$n --network txnet -p 127.0.0.1:$p:22 \
    -e TX_PASSWORD=pw-$n-123 -e "TX_PUBKEYS=$PUBS" termiux-test-sshd >/dev/null
done
for p in 2201 2202; do for i in $(seq 1 30); do (echo > /dev/tcp/127.0.0.1/$p) 2>/dev/null && break; sleep 1; done; done
sleep 1
export TX_A_PORT=2201 TX_B_PORT=2202 TX_USER=tx TX_PASS_A=pw-a-123 TX_PASS_B=pw-b-123
export TX_KEY="$W/key" TX_KEY_ENC="$W/key_enc" TX_KEY_PASS=s3cret-pass
export TX_A_HOSTKEY="$(docker exec tx-a cat /etc/ssh/ssh_host_ed25519_key.pub | awk '{print $1" "$2}')"
export TX_B_HOSTKEY="$(docker exec tx-b cat /etc/ssh/ssh_host_ed25519_key.pub | awk '{print $1" "$2}')"
export TX_A_FP="$(docker exec tx-a ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub | awk '{print $2}')"
cargo test --test integration -- --test-threads=1 --nocapture "$@"
