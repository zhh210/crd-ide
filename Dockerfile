FROM us-central1-docker.pkg.dev/cloud-workstations-images/predefined/base

ARG DEBIAN_FRONTEND=noninteractive

# 1. Install System Dependencies and XFCE
RUN apt-get update && apt-get install -y \
    xvfb \
    xfce4 \
    xfce4-goodies \
    xbase-clients \
    dbus-x11 \
    psmisc \
    python3-psutil \
    xserver-xorg-video-dummy \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# 2. Install Google Chrome and Chrome Remote Desktop
RUN wget -q -O - https://dl.google.com/linux/linux_signing_key.pub | gpg --dearmor -o /usr/share/keyrings/google-chrome-keyring.gpg && \
    echo "deb [arch=amd64 signed-by=/usr/share/keyrings/google-chrome-keyring.gpg] http://dl.google.com/linux/chrome/deb/ stable main" | tee /etc/apt/sources.list.d/google-chrome.list > /dev/null && \
    echo "deb [arch=amd64 signed-by=/usr/share/keyrings/google-chrome-keyring.gpg] https://dl.google.com/linux/chrome-remote-desktop/deb stable main" | tee /etc/apt/sources.list.d/chrome-remote-desktop.list > /dev/null && \
    apt-get update && \
    apt-get install -y google-chrome-stable chrome-remote-desktop && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Chrome Sandbox Fix
# Chrome will crash in Docker without --no-sandbox. 
# We divert the binary to force this flag.
RUN dpkg-divert --add --rename --divert /usr/bin/google-chrome-stable.real /usr/bin/google-chrome-stable && \
    echo '#!/bin/bash' > /usr/bin/google-chrome-stable && \
    echo 'exec /usr/bin/google-chrome-stable.real --no-sandbox --disable-dev-shm-usage "$@"' >> /usr/bin/google-chrome-stable && \
    chmod +x /usr/bin/google-chrome-stable

# 3. Mock systemctl
RUN echo '#!/bin/bash' > /usr/bin/systemctl \
    && echo 'echo "Mock systemctl: $@"' >> /usr/bin/systemctl \
    && echo 'exit 0' >> /usr/bin/systemctl \
    && chmod +x /usr/bin/systemctl

# 4. Install Antigravity
RUN mkdir -p /etc/apt/keyrings && \
    curl -fsSL https://us-central1-apt.pkg.dev/doc/repo-signing-key.gpg | gpg --dearmor -o /etc/apt/keyrings/antigravity-repo-key.gpg && \
    echo "deb [signed-by=/etc/apt/keyrings/antigravity-repo-key.gpg] https://us-central1-apt.pkg.dev/projects/antigravity-auto-updater-dev/ antigravity-debian main" | tee /etc/apt/sources.list.d/antigravity.list > /dev/null && \
    apt-get update && \
    apt-get install -y antigravity && \
    dpkg-divert --add --rename --divert /usr/bin/antigravity.real /usr/bin/antigravity && \
    echo '#!/bin/bash' > /usr/bin/antigravity && \
    echo 'exec /usr/bin/antigravity.real --no-sandbox --disable-dev-shm-usage --disable-gpu "$@"' >> /usr/bin/antigravity && \    
    chmod +x /usr/bin/antigravity

# 5. Install Zed
# RUN curl -f https://zed.dev/install.sh | sh

# 5b. Install Cursor (extract AppImage — FUSE unavailable in Docker)
RUN apt-get update && apt-get install -y --no-install-recommends jq && \
    apt-get clean && rm -rf /var/lib/apt/lists/* && \
    CURSOR_DOWNLOAD_URL=$(curl -fsSL "https://www.cursor.com/api/download?platform=linux-x64&releaseTrack=stable" | jq -r '.downloadUrl') && \
    curl --location --output /tmp/Cursor.AppImage "${CURSOR_DOWNLOAD_URL}" && \
    chmod +x /tmp/Cursor.AppImage && \
    cd /tmp && /tmp/Cursor.AppImage --appimage-extract && \
    mv /tmp/squashfs-root /opt/cursor && \
    rm /tmp/Cursor.AppImage && \
    echo '#!/bin/bash' > /usr/bin/cursor && \
    echo 'exec /opt/cursor/AppRun --no-sandbox "$@"' >> /usr/bin/cursor && \
    chmod +x /usr/bin/cursor

# 6. Runtime customization scripts
COPY startup-scripts/ /etc/workstation-startup.d/
RUN chmod +x /etc/workstation-startup.d/*

# ---------- Local Docker entrypoint ----------
COPY local-entrypoint.sh /local-entrypoint.sh
RUN chmod +x /local-entrypoint.sh

# No ENTRYPOINT override — inherit base image's /google/scripts/entrypoint.sh for GCP mode.
# For local Docker, use: docker run --entrypoint /local-entrypoint.sh