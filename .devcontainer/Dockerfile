FROM mcr.microsoft.com/devcontainers/javascript-node:1-22-bookworm

# Install Azure CLI and supporting packages
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    gnupg \
    lsb-release \
    apt-transport-https \
    && curl -sL https://aka.ms/InstallAzureCLIDeb | bash \
    && rm -rf /var/lib/apt/lists/*

# Install Azure Developer CLI (azd) and place it in a global path
RUN curl -fsSL https://aka.ms/install-azd.sh | bash \
    && if [ -f /root/.azd/bin/azd ]; then cp /root/.azd/bin/azd /usr/local/bin/azd; fi \
    && chmod +x /usr/local/bin/azd
