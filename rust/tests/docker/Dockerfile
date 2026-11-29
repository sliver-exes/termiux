# Test SSH server: sshd with password, pubkey and keyboard-interactive (PAM)
# auth, plus the tools the server-to-server transfer needs on a source host.
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
      openssh-server openssh-client rsync bash coreutils util-linux procps ca-certificates \
    && rm -rf /var/lib/apt/lists/* && mkdir -p /run/sshd \
    && useradd -m -s /bin/bash tx
COPY sshd_extra.conf /etc/ssh/sshd_config.d/termiux.conf
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
EXPOSE 22
ENTRYPOINT ["/entrypoint.sh"]
