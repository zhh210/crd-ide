#!/bin/bash
# Local Docker entrypoint — mimics the GCP base image bootstrap
# for running outside Cloud Workstations.
#
# Usage: docker run --entrypoint /local-entrypoint.sh ...
set -e

TARGET_USER="user"

echo "=== local-entrypoint.sh: Initializing for local Docker mode ==="

# 1. Create user if not exists (GCP's 010_add-user.sh does this on Cloud Workstations)
if ! id "${TARGET_USER}" &>/dev/null; then
    useradd -m -s /bin/bash "${TARGET_USER}"
    echo "Created user: ${TARGET_USER}"
fi

# Grant passwordless sudo
echo "${TARGET_USER} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${TARGET_USER}
chmod 440 /etc/sudoers.d/${TARGET_USER}

# Set environment variables CRD expects
export USER="${TARGET_USER}"
export LOGNAME="${TARGET_USER}"
export HOME="/home/${TARGET_USER}"

# Fix home directory ownership (named volume may be root-owned on first run)
chown -R "${TARGET_USER}:${TARGET_USER}" "/home/${TARGET_USER}"

# 2. XDG runtime directory
USER_ID=$(id -u "${TARGET_USER}")
mkdir -p "/run/user/${USER_ID}"
chown "${TARGET_USER}:${TARGET_USER}" "/run/user/${USER_ID}"

# 3. Start SSH daemon if available
if command -v sshd &>/dev/null; then
    mkdir -p /run/sshd
    /usr/sbin/sshd 2>/dev/null || true
fi

# 4. Run our custom startup scripts
for script in /etc/workstation-startup.d/*.sh; do
    if [ -x "${script}" ]; then
        echo "Running ${script}..."
        "${script}"
    fi
done

echo "=== Startup complete. Container is running. ==="
echo "To set up CRD: docker exec -it -u ${TARGET_USER} <container> bash"

# Keep container alive
exec tail -f /dev/null
