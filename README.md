# CRD IDE Container

A Docker image that runs a full graphical desktop environment accessible via [Chrome Remote Desktop](https://remotedesktop.google.com/access), pre-loaded with the [Antigravity](https://cloud.google.com/blog/products/application-development/antigravity-is-a-new-ide-for-cloud-workstations) and [Cursor](https://www.cursor.com/) IDEs.

Inspired by: [Using Chrome Remote Desktop to run Antigravity on a Cloud Workstation (or just in a container)](https://medium.com/google-cloud/using-chrome-remote-desktop-to-run-antigravity-on-a-cloud-workstation-or-just-in-a-container-d00296425a0f)

---

## What's in the container

### Base image

Built on `us-central1-docker.pkg.dev/cloud-workstations-images/predefined/base` — Google's official Cloud Workstations base image. This means the image runs natively on Google Cloud Workstations (using the standard `/google/scripts/entrypoint.sh`) **and** locally via Docker (using the custom `local-entrypoint.sh`).

---

### Desktop environment: XFCE4

| Package | Purpose |
|---|---|
| `xvfb` | Virtual framebuffer — provides a headless X display |
| `xfce4` + `xfce4-goodies` | Lightweight desktop environment |
| `xbase-clients` | Core X11 client utilities |
| `dbus-x11` | D-Bus integration for X sessions |
| `xserver-xorg-video-dummy` | Dummy X video driver for headless rendering |
| `python3-psutil`, `psmisc` | Process management utilities used by CRD |

The XFCE session is launched inside a `dbus-launch` wrapper to ensure `xfconfd` can always reach the session bus (see `startup-scripts/launch.sh`).

---

### Google Chrome + Chrome Remote Desktop

Installed from Google's official `dl.google.com` APT repositories.

**Chrome sandbox fix** — Chrome requires kernel namespaces that are unavailable inside Docker. The `google-chrome-stable` binary is diverted via `dpkg-divert` and replaced with a wrapper that unconditionally appends `--no-sandbox --disable-dev-shm-usage`.

---

### Mock `systemctl`

Chrome Remote Desktop calls `systemctl` at startup. Since Docker containers have no init system, `systemctl` is replaced with a no-op stub that logs its arguments and exits 0, preventing service-start failures.

---

### Antigravity IDE

Google's cloud-native IDE, installed from the Google Cloud Artifact Registry (`us-central1-apt.pkg.dev`). Like Chrome, the `antigravity` binary is diverted and wrapped to add `--no-sandbox --disable-dev-shm-usage --disable-gpu`, which are required to run Electron apps inside Docker.

---

### Cursor IDE

The latest stable Cursor release is fetched at build time from `cursor.com/api/download`. Because FUSE is unavailable in Docker, the AppImage is extracted with `--appimage-extract` rather than mounted. The extracted bundle is placed at `/opt/cursor` and a `/usr/bin/cursor` wrapper adds `--no-sandbox`.

> **Note:** Zed editor (`curl -f https://zed.dev/install.sh | sh`) is present in the Dockerfile as a commented-out alternative to Cursor.

---

### Startup scripts (`startup-scripts/launch.sh`)

Copied to `/etc/workstation-startup.d/` and executed at container boot. Handles runtime setup that cannot be done at image-build time:

1. **PKI/NSS database** — creates `~/.pki/nssdb` with correct ownership for Chrome.
2. **CRD group membership** — creates the `chrome-remote-desktop` group and adds `user` to it.
3. **XFCE session file** — writes `~/.chrome-remote-desktop-session` (if absent) with a clean XFCE startup sequence using `dbus-launch --exit-with-session startxfce4`.
4. **D-Bus machine-id persistence** — the machine-id is saved to the user's home volume so the CRD host identity stays stable across container restarts.
5. **D-Bus system daemon** — starts `dbus-daemon --system` so desktop services can communicate.
6. **CRD service start** — starts `chrome-remote-desktop --start` if a host config JSON exists in `~/.config/chrome-remote-desktop/`. On first run the config does not exist yet; the script skips startup and prints instructions for the one-time registration step.

---

### Local entrypoint (`local-entrypoint.sh`)

Used when running outside of Google Cloud Workstations (`docker run --entrypoint /local-entrypoint.sh ...`). Mimics the bootstrap that the GCP base image normally performs:

- Creates the `user` account with a home directory (if absent).
- Grants passwordless `sudo`.
- Sets `USER`, `LOGNAME`, `HOME` environment variables that CRD expects.
- Fixes home directory ownership (a named volume may be root-owned on first run).
- Creates the XDG runtime directory (`/run/user/<uid>`).
- Starts `sshd` if available.
- Runs all scripts in `/etc/workstation-startup.d/`.
- Keeps the container alive with `tail -f /dev/null`.

---

## Volumes (local Docker)

| Volume | Mount point | Purpose |
|---|---|---|
| `crd-home` | `/home/user` | Persists user home directory and CRD configuration across restarts |
| `/home/jupyter/workspace` | `/workspace` | Bind-mounts a host workspace directory into the container |

---

## Quick start (local Docker)

```bash
# Build, (re)create, and start the container
./launch_crd.sh
```

### First-time Chrome Remote Desktop setup

```bash
# Open a shell into the running container
docker exec -it -u user antigravity-crd bash

# Follow the headless setup instructions at:
# https://remotedesktop.google.com/headless
```

### Connect

After completing the CRD setup, connect from any browser at:  
<https://remotedesktop.google.com/access>

---

## Deployment on Google Cloud Workstations

Use the image directly as a custom Cloud Workstations image. The base image's standard `/google/scripts/entrypoint.sh` is preserved (no `ENTRYPOINT` override in the Dockerfile), so the GCP bootstrap runs normally and executes the scripts in `/etc/workstation-startup.d/` automatically.
