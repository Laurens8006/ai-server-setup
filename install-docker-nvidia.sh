#!/usr/bin/env bash
# =====================================================================
#  Installatiescript voor Ubuntu 24.04
#  - Docker Engine + compose-plugin (officiële Docker-repository)
#  - NVIDIA-driver voor GTX 1080 Ti (Pascal)
#  - NVIDIA Container Toolkit (zodat Docker de GPU kan gebruiken)
#
#  Gebruik:
#     chmod +x install-docker-nvidia.sh
#     sudo ./install-docker-nvidia.sh
#
#  Na afloop moet de server opnieuw opstarten.
# =====================================================================
set -euo pipefail

# ---------- instellingen ----------
# 580 is de laatste driver-reeks die Pascal-kaarten (GTX 10xx) ondersteunt.
NVIDIA_DRIVER_BRANCH="580"

# ---------- hulpfuncties ----------
groen() { echo -e "\e[32m$*\e[0m"; }
geel()  { echo -e "\e[33m$*\e[0m"; }
rood()  { echo -e "\e[31m$*\e[0m"; }
stap()  { echo; groen "==> $*"; }

# ---------- controles ----------
if [[ $EUID -ne 0 ]]; then
  rood "Start dit script met sudo:  sudo ./install-docker-nvidia.sh"
  exit 1
fi

. /etc/os-release
if [[ "${ID}" != "ubuntu" || "${VERSION_ID}" != "24.04" ]]; then
  geel "Let op: dit script is gemaakt voor Ubuntu 24.04 (gevonden: ${PRETTY_NAME})."
  read -rp "Toch doorgaan? [j/N] " antwoord
  [[ "${antwoord,,}" == "j" ]] || exit 1
fi

# De gebruiker die sudo aanriep (voor de docker-groep)
DOEL_GEBRUIKER="${SUDO_USER:-}"

export DEBIAN_FRONTEND=noninteractive

# =====================================================================
#  1. Docker
# =====================================================================
stap "Oude/conflicterende Docker-pakketten verwijderen"
for pkg in docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc; do
  apt-get remove -y "$pkg" >/dev/null 2>&1 || true
done

stap "Benodigde pakketten installeren"
apt-get update
apt-get install -y ca-certificates curl gnupg

stap "Docker GPG-sleutel en repository toevoegen"
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
  ${UBUNTU_CODENAME:-$VERSION_CODENAME} stable" \
  > /etc/apt/sources.list.d/docker.list

stap "Docker installeren"
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

if [[ -n "${DOEL_GEBRUIKER}" && "${DOEL_GEBRUIKER}" != "root" ]]; then
  stap "Gebruiker '${DOEL_GEBRUIKER}' toevoegen aan de docker-groep"
  usermod -aG docker "${DOEL_GEBRUIKER}"
fi

# =====================================================================
#  2. NVIDIA-driver (GTX 1080 Ti)
# =====================================================================
stap "Controleren of er een NVIDIA-kaart in zit"
if ! lspci | grep -qi nvidia; then
  geel "Geen NVIDIA-kaart gevonden via lspci. Driver-installatie wordt toch geprobeerd."
fi

# Secure Boot waarschuwing
if command -v mokutil >/dev/null 2>&1 && mokutil --sb-state 2>/dev/null | grep -qi "enabled"; then
  geel "Secure Boot staat AAN."
  geel "Tijdens de installatie kan om een wachtwoord worden gevraagd. Na de herstart"
  geel "verschijnt dan een blauw scherm (MOK Manager): kies 'Enroll MOK' en vul dat"
  geel "wachtwoord in. Doe je dat niet, dan laadt de NVIDIA-driver niet."
  geel "Makkelijker alternatief: zet Secure Boot uit in het BIOS."
  read -rp "Druk op Enter om door te gaan..."
fi

stap "NVIDIA-driver ${NVIDIA_DRIVER_BRANCH} installeren"
apt-get install -y ubuntu-drivers-common
apt-get update
if apt-cache show "nvidia-driver-${NVIDIA_DRIVER_BRANCH}" >/dev/null 2>&1; then
  apt-get install -y "nvidia-driver-${NVIDIA_DRIVER_BRANCH}"
else
  geel "Pakket nvidia-driver-${NVIDIA_DRIVER_BRANCH} niet gevonden, Ubuntu kiest zelf een passende driver..."
  ubuntu-drivers install
fi

# =====================================================================
#  3. NVIDIA Container Toolkit (GPU in Docker)
# =====================================================================
stap "NVIDIA Container Toolkit repository toevoegen"
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
  | gpg --dearmor --yes -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
curl -fsSL https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
  | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' \
  > /etc/apt/sources.list.d/nvidia-container-toolkit.list

stap "NVIDIA Container Toolkit installeren en koppelen aan Docker"
apt-get update
apt-get install -y nvidia-container-toolkit
nvidia-ctk runtime configure --runtime=docker
systemctl restart docker

# =====================================================================
#  Klaar
# =====================================================================
echo
groen "======================================================"
groen " Installatie klaar!"
groen "======================================================"
echo
echo "1. Start de server opnieuw op:      sudo reboot"
echo "2. Test na de herstart de driver:   nvidia-smi"
echo "3. Test GPU in Docker:              docker run --rm --gpus all ubuntu nvidia-smi"
echo "4. Daarna in de ai-server map:      docker compose up -d"
echo
if [[ -n "${DOEL_GEBRUIKER}" && "${DOEL_GEBRUIKER}" != "root" ]]; then
  echo "(Na de herstart kan '${DOEL_GEBRUIKER}' docker gebruiken zonder sudo.)"
fi
