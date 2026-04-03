FROM mcr.microsoft.com/devcontainers/javascript-node:1-22-bookworm

# Ensure the expected non-root devcontainer user exists (required by remoteUser in devcontainer.json)
RUN if ! id -u vscode >/dev/null 2>&1; then useradd -m -s /bin/bash vscode; fi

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
