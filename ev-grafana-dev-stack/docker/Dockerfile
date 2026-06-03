FROM debian:12-slim

ARG SSH_PUBLIC_KEY

RUN apt-get update && apt-get install -y --no-install-recommends \
    openssh-server \
    sudo \
    curl \
    ca-certificates \
    iptables \
    iproute2 \
    procps \
    && rm -rf /var/lib/apt/lists/*

# Create SSH run directory (Debian 12 uses /run/sshd for privilege separation)
RUN mkdir -p /run/sshd /var/run/sshd

# Create a non-root user with passwordless sudo (mirrors ec2-user on EC2)
RUN useradd -m -s /bin/bash k3s-user \
    && echo "k3s-user ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers

# Authorize the generated SSH key
RUN mkdir -p /home/k3s-user/.ssh && chmod 700 /home/k3s-user/.ssh
RUN echo "${SSH_PUBLIC_KEY}" > /home/k3s-user/.ssh/authorized_keys \
    && chmod 600 /home/k3s-user/.ssh/authorized_keys \
    && chown -R k3s-user:k3s-user /home/k3s-user/.ssh

# Harden SSH: disable password auth, disable root login
RUN sed -i 's/#PasswordAuthentication yes/PasswordAuthentication no/' /etc/ssh/sshd_config \
    && sed -i 's/PermitRootLogin prohibit-password/PermitRootLogin no/' /etc/ssh/sshd_config \
    && echo "AllowUsers k3s-user" >> /etc/ssh/sshd_config

# k3s requires /sys/fs/cgroup to be writable — expose via volume in compose
# Port 22 for SSH, 6443 for k3s API
EXPOSE 22 6443

CMD ["/usr/sbin/sshd", "-D", "-e"]
