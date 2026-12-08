#!/usr/bin/env bash
# ==============================================================================
# AIC Wi-Fi driver Master Setup Script
# Automatically compiles, installs, loads, and configures the AIC8800DC USB Wi-Fi card.
# ==============================================================================

# Ensure script is run with root privileges
if [ "$EUID" -ne 0 ]; then
    echo -e "\e[31m[ERROR] Please run this script with sudo or as root!\e[0m"
    exit 1
fi

set -e # Exit immediately on error

echo "##################################################"
echo "AIC Wi-Fi Driver Auto-Compiler & Installer"
echo "##################################################"

# Get the directory where the script is located
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# 1. Install dependencies
echo -e "\n\e[33m[1/7] Installing build dependencies...\e[0m"
if command -v apt >/dev/null 2>&1; then
    apt update -y || true
    apt install -y build-essential linux-headers-$(uname -r) dkms bc gcc g++ make cmake git
elif command -v dnf >/dev/null 2>&1; then
    dnf install -y gcc gcc-c++ make cmake git bc dkms "kernel-devel-$(uname -r)" "kernel-headers-$(uname -r)" || true
fi

# 2. Compile the driver
echo -e "\n\e[33m[2/7] Compiling wireless driver for kernel $(uname -r)...\e[0m"
make -C "${SCRIPT_DIR}/drivers/aic8800" clean
make -C "${SCRIPT_DIR}/drivers/aic8800"

# 3. Install kernel modules
echo -e "\n\e[33m[3/7] Installing kernel modules into the system...\e[0m"
make -C "${SCRIPT_DIR}/drivers/aic8800" install

# 4. Deploy firmware files
echo -e "\n\e[33m[4/7] Deploying firmware files to /lib/firmware/...\e[0m"
mkdir -p /lib/firmware/
rm -rf /lib/firmware/aic8800D80
cp -rf "${SCRIPT_DIR}/fw/"* /lib/firmware/

# 5. Deploy udev rules
echo -e "\n\e[33m[5/7] Deploying udev mode-switching rules...\e[0m"
cp -f "${SCRIPT_DIR}/tools/aic.rules" /lib/udev/rules.d/
cp -f "${SCRIPT_DIR}/tools/aic.rules" /etc/udev/rules.d/

# 6. Reload udev and trigger mode switch
echo -e "\n\e[33m[6/7] Reloading udev and triggering USB mode switch...\e[0m"
udevadm control --reload-rules
udevadm trigger

# Eject virtual CD-ROM to force Wi-Fi mode
for disk in /dev/aicudisk /dev/aicudiskv2 /dev/ugreenax900 /dev/tendaudisk* /dev/cudydisk*; do
    if [ -L "$disk" ] || [ -e "$disk" ]; then
        echo "[INFO] Ejecting storage interface $disk..."
        eject "$disk" || true
    fi
done

# 7. Reload kernel modules
echo -e "\n\e[33m[7/7] Reloading kernel driver modules...\e[0m"
modprobe -r aic8800_fdrv || true
modprobe -r aic_load_fw || true
modprobe aic_load_fw
modprobe aic8800_fdrv

echo -e "\n##################################################"
echo -e "\e[32mThe Setup Script is completed successfully!\e[0m"
echo "##################################################"

# Find the new network interface name
INTERFACE=$(ip link show | grep -E 'wl[x0-9a-fA-F]+' | awk -F': ' '{print $2}' | tail -n 1)

if [ -n "$INTERFACE" ]; then
    echo -e "\e[36m[SUCCESS] Found active wireless interface: $INTERFACE\e[0m"
    echo -e "\e[36m[SUCCESS] Bringing interface $INTERFACE up...\e[0m"
    ip link set "$INTERFACE" up || true
    
    echo -e "\n\e[35m[TIPS] How to connect to your Wi-Fi:\e[0m"
    echo -e "  * Interactive UI (Terminal):  \e[33msudo nmtui\e[0m"
    echo -e "  * CLI Connect Command:       \e[33msudo nmcli dev wifi connect \"SSID\" password \"PASSWORD\"\e[0m"
    echo -e "  * Desktop UI:                Click the network icon in the top right corner."
else
    echo -e "\e[33m[NOTICE] No active wireless interface was detected automatically yet.\e[0m"
    echo -e "\e[33m         Please replug your USB Wi-Fi adapter to trigger automatic mode-switching.\e[0m"
fi
