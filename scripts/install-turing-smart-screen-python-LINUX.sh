#!/bin/bash

# Turing Smart Screen Python installer for Linux - v1.2.1
# Codename: Alastor
# Original Python project: https://github.com/mathoudebine/turing-smart-screen-python
# Installer maintained by RichyKunBv

set -o errexit
set -o pipefail
set -o nounset

# Relative path to the Python version check file inside the cloned repository
PYTHON_CHECK_FILE="./library/pythoncheck.py"

clear

# ---------- Detect Linux distribution ----------
DISTRO=""
DISTRO_FAMILY=""

detect_distribution() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        local id="${ID:-}"
        local id_like="${ID_LIKE:-}"
        DISTRO="${id:-unknown}"
        # Determine distribution family for package manager selection
        if [[ "$id" == "debian" || "$id" == "ubuntu" || "$id_like" == *"debian"* || "$id_like" == *"ubuntu"* ]]; then
            DISTRO_FAMILY="debian"
        elif [[ "$id" == "fedora" || "$id" == "rhel" || "$id" == "centos" || "$id" == "rocky" || "$id" == "almalinux" || "$id_like" == *"fedora"* || "$id_like" == *"rhel"* ]]; then
            DISTRO_FAMILY="fedora"
        elif [[ "$id" == "arch" || "$id" == "manjaro" || "$id" == "endeavouros" || "$id" == "cachyos" || "$id_like" == *"arch"* ]]; then
            DISTRO_FAMILY="arch"
        else
            DISTRO_FAMILY="unknown"
        fi
    elif [ -f /etc/redhat-release ]; then
        DISTRO="redhat"
        DISTRO_FAMILY="fedora"
    elif [ -f /etc/arch-release ]; then
        DISTRO="arch"
        DISTRO_FAMILY="arch"
    else
        DISTRO="unknown"
        DISTRO_FAMILY="unknown"
    fi

    echo "Detected distribution: $DISTRO (Family: $DISTRO_FAMILY)"
}

detect_distribution

# ---------- Install required system packages ----------
echo -e "\nInstalling required packages from your package manager..."

case "$DISTRO_FAMILY" in
    debian)
        PACKAGES="git curl python3-tk python3-pil.imagetk"
        for pkg in $PACKAGES; do
            sudo apt-get install -y -qq --no-upgrade "$pkg" || echo "[Warning] Could not install $pkg, continuing..."
        done
        ;;
    fedora)
        sudo dnf install -y git curl python3-tkinter python3-pillow-tk --best --allowerasing
        ;;
    arch)
        sudo pacman -S --noconfirm --needed git curl tk python-pillow
        ;;
    *)
        echo "[Warning] Unsupported or unknown distribution ($DISTRO). Please install git, curl, tkinter, and pillow-tk manually."
        ;;
esac

# ---------- Clone or update the latest release ----------
REPO_URL="https://github.com/mathoudebine/turing-smart-screen-python.git"
REPO_DIR="turing-smart-screen-python"
LATEST_TAG=$(curl -s "https://api.github.com/repos/mathoudebine/turing-smart-screen-python/releases/latest" | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')

if [ -d "$REPO_DIR" ]; then
    echo "Directory $REPO_DIR already exists. Skipping clone..."
    cd "$REPO_DIR"
    if [ -d ".git" ] && [ -n "$LATEST_TAG" ]; then
        echo "Updating to latest release ($LATEST_TAG)..."
        git fetch --depth 1 origin tag "$LATEST_TAG" && git checkout "$LATEST_TAG" || echo "[Warning] Could not update to $LATEST_TAG, continuing with existing files..."
    fi
else
    git clone --branch "$LATEST_TAG" --depth 1 "$REPO_URL"
    cd "$REPO_DIR"
fi

# ---------- Fix Python version check if necessary ----------
if grep -qE 'MAX_PYTHON = \(3, (13|14)\)$' "$PYTHON_CHECK_FILE"; then
    echo "Detected outdated Python version check in $PYTHON_CHECK_FILE."
    echo "Updating to allow Python 3.15..."
    sed -i -E 's/MAX_PYTHON = \(3, (13|14)\)/MAX_PYTHON = (3, 15)/' "$PYTHON_CHECK_FILE"
    echo "Fixed."
else
    echo "Python version check is already up-to-date."
fi

# ---------- Set up Python virtual environment ----------
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
deactivate

# ---------- Determine desktop path for launcher ----------
DESKTOP_DIR=""
# 1. XDG standard
DESKTOP_DIR=$(xdg-user-dir DESKTOP 2>/dev/null || true)

# 2. Fallback to user-dirs config
if [ -z "$DESKTOP_DIR" ] || [ "$DESKTOP_DIR" = "$HOME" ]; then
    if [ -f "$HOME/.config/user-dirs.dirs" ]; then
        RELATIVE_PATH=$(grep "XDG_DESKTOP_DIR" "$HOME/.config/user-dirs.dirs" | cut -d'"' -f2 | sed 's/\$HOME//')
        DESKTOP_DIR="$HOME$RELATIVE_PATH"
    fi
fi

# 3. Try common desktop folder names
if [ -z "$DESKTOP_DIR" ] || [ ! -d "$DESKTOP_DIR" ]; then
    for dir in "Escritorio" "Desktop" "Schreibtisch" "Bureau"; do
        if [ -d "$HOME/$dir" ]; then
            DESKTOP_DIR="$HOME/$dir"
            break
        fi
    done
fi

# 4. Final fallback: home directory
: "${DESKTOP_DIR:=$HOME}"

echo "Installing launcher to: $DESKTOP_DIR"
cd "$DESKTOP_DIR"

# ---------- Create a desktop shortcut for the configuration GUI ----------
cat <<EOL > "$DESKTOP_DIR/Turing-Smart-Screen-Config.desktop"
[Desktop Entry]
Name=Turing Smart Screen Config
Comment=Configure your Turing Smart Screen
Exec=bash -c "cd $HOME/turing-smart-screen-python && source .venv/bin/activate && python3 configure.py"
Icon=utilities-terminal
Terminal=false
Type=Application
Categories=Utility;
EOL

chmod +x "$DESKTOP_DIR/Turing-Smart-Screen-Config.desktop"

echo -e "\nDesktop launcher created at: $DESKTOP_DIR"

# ---------- Optional systemd user service ----------
read -r -p $'\nDo you want to install a systemd service to run the screen automatically on login? (y/N) ' INSTALL_SERVICE
INSTALL_SERVICE="${INSTALL_SERVICE,,}"  # to lowercase

if [[ "$INSTALL_SERVICE" == "y" || "$INSTALL_SERVICE" == "yes" ]]; then
    echo "Setting up systemd user service..."

    # The repository includes a ready-made service file under res/
    if [ -f "$HOME/turing-smart-screen-python/res/turing-smart-screen.service" ]; then
        mkdir -p "$HOME/.config/systemd/user"
        cp "$HOME/turing-smart-screen-python/res/turing-smart-screen.service" "$HOME/.config/systemd/user/"

        # Reload systemd user daemon and enable the service
        systemctl --user daemon-reload
        systemctl --user enable turing-smart-screen.service
        systemctl --user start turing-smart-screen.service

        echo "Service installed and started. It will run automatically on next login."
    else
        echo "Service file not found in the repository. Please refer to the project documentation."
    fi
else
    echo "Skipping systemd service installation."
fi

echo -e "\nInstallation complete! Enjoy your Turing Smart Screen."



#History:
# - Version 1.0: Initial release with distribution detection, package installation, bug fix, and desktop shortcut creation.
# - Version 1.1: The reliability of the installation of required packages was improved and it was translated into English. And micronotes for me <3
# - Version 1.2: Added an optional systemd user service installation for automatic startup of the screen on login and more english :v
# - Version 1.2.1: improvements to distribution detection, a patch for Python 3.15, and an enhancement to `git clone`


# Mini personal notes from the installer's creator (for better personal management, sorry :v)
# Codename: Alastor