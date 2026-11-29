#!/bin/bash
set -e
echo "tx:${TX_PASSWORD:?}" | chpasswd
mkdir -p /home/tx/.ssh
printf '%s\n' "${TX_PUBKEYS:-}" > /home/tx/.ssh/authorized_keys
chown -R tx:tx /home/tx/.ssh && chmod 700 /home/tx/.ssh && chmod 600 /home/tx/.ssh/authorized_keys
rm -f /etc/ssh/ssh_host_*; ssh-keygen -A >/dev/null
exec /usr/sbin/sshd -D -e
