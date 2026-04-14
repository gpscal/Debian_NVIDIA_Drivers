#!/bin/bash
#
# Debian Server Setup for ML/LLM Development & Web Hosting
# Run as root or with sudo: sudo bash debian-setup.sh
#
set -e

echo "=========================================="
echo "Debian ML/Web Hosting Setup Script"
echo "=========================================="

# Check if running as root
if [ "$EUID" -ne 0 ]; then
    echo "Please run as root: sudo bash debian-setup.sh"
    exit 1
fi

# Get the actual user (not root) for user-specific installs
ACTUAL_USER=${SUDO_USER:-$USER}
ACTUAL_HOME=$(getent passwd "$ACTUAL_USER" | cut -d: -f6)

echo ""
echo "[1/10] Enabling non-free repositories..."
echo "=========================================="
# Backup original sources.list
cp /etc/apt/sources.list /etc/apt/sources.list.backup

# Add non-free and contrib to all existing entries
# Handle both "main" alone and "main non-free-firmware" patterns
sed -i 's/main non-free-firmware$/main contrib non-free non-free-firmware/' /etc/apt/sources.list
sed -i 's/main$/main contrib non-free non-free-firmware/' /etc/apt/sources.list

echo ""
echo "[2/10] Updating system packages..."
echo "=========================================="
apt update && apt upgrade -y

echo ""
echo "[3/10] Installing essential build tools..."
echo "=========================================="
apt install -y \
    build-essential \
    gcc \
    g++ \
    make \
    cmake \
    git \
    curl \
    wget \
    vim \
    nano \
    htop \
    tree \
    unzip \
    apt-transport-https \
    ca-certificates \
    gnupg \
    lsb-release

echo ""
echo "[4/10] Installing Python 3.12 and development packages..."
echo "=========================================="
# Debian 13 (Trixie) should have Python 3.12
# For Debian 12, you may need to build from source or use pyenv
apt install -y \
    python3 \
    python3-pip \
    python3-venv \
    python3-dev \
    python3-setuptools \
    python3-wheel \
    libpython3-dev

# Check Python version
PYTHON_VERSION=$(python3 --version)
echo "Installed: $PYTHON_VERSION"

echo ""
echo "[5/10] Installing web server and networking tools..."
echo "=========================================="
apt install -y \
    nginx \
    certbot \
    python3-certbot-nginx \
    openssh-server \
    ufw \
    net-tools \
    dnsutils \
    rsync

echo ""
echo "[6/10] Configuring firewall (UFW)..."
echo "=========================================="
ufw --force reset
ufw default deny incoming
ufw default allow outgoing
ufw allow ssh
ufw allow http
ufw allow https
ufw allow 5000/tcp  # Flask/Gunicorn
ufw allow 11434/tcp # Ollama (if used locally)
echo "y" | ufw enable
ufw status

echo ""
echo "[7/10] Installing ML/Data Science dependencies..."
echo "=========================================="
apt install -y \
    libopenblas-dev \
    liblapack-dev \
    libhdf5-dev \
    libffi-dev \
    libssl-dev \
    libjpeg-dev \
    libpng-dev \
    zlib1g-dev \
    libbz2-dev \
    libreadline-dev \
    libsqlite3-dev \
    libncurses5-dev \
    libncursesw5-dev \
    xz-utils \
    tk-dev \
    libxml2-dev \
    libxmlsec1-dev \
    libffi-dev \
    liblzma-dev

echo ""
echo "[8/10] Installing NVIDIA drivers (if GPU present)..."
echo "=========================================="
# Check if NVIDIA GPU is present
if lspci | grep -i nvidia > /dev/null 2>&1; then
    echo "NVIDIA GPU detected. Installing proprietary drivers..."

    # Install kernel headers and DKMS for building kernel modules
    DEBIAN_FRONTEND=noninteractive apt install -y linux-headers-$(uname -r) dkms

    # Install proprietary NVIDIA driver (includes nvidia-smi)
    DEBIAN_FRONTEND=noninteractive apt install -y \
        nvidia-driver \
        nvidia-kernel-dkms \
        firmware-misc-nonfree

    # Install CUDA toolkit (optional, may fail on some systems)
    DEBIAN_FRONTEND=noninteractive apt install -y nvidia-cuda-toolkit nvidia-cuda-dev || \
        echo "Warning: CUDA toolkit installation failed (optional component)"

    # Load the nvidia module if possible (will work fully after reboot)
    modprobe nvidia 2>/dev/null || true

    echo ""
    echo "NVIDIA proprietary drivers installed."
    echo "IMPORTANT: A reboot is required for nvidia-smi to work."
    echo "After reboot, verify with: nvidia-smi"
else
    echo "No NVIDIA GPU detected. Skipping driver installation."
fi

echo ""
echo "[9/10] Installing Ollama (optional local LLM)..."
echo "=========================================="
read -p "Install Ollama for local LLM hosting? (y/n): " INSTALL_OLLAMA
if [ "$INSTALL_OLLAMA" = "y" ]; then
    curl -fsSL https://ollama.com/install.sh | sh
    systemctl enable ollama
    systemctl start ollama
    echo "Ollama installed and running."
fi

echo ""
echo "[10/10] Setting up ResearchBuddy environment..."
echo "=========================================="
# Create project directory structure
PROJECT_DIR="$ACTUAL_HOME/ResearchBuddy.org-Website"
if [ -d "$PROJECT_DIR" ]; then
    echo "Project directory exists: $PROJECT_DIR"
else
    mkdir -p "$PROJECT_DIR"
    chown "$ACTUAL_USER:$ACTUAL_USER" "$PROJECT_DIR"
fi

# Create virtual environment as the actual user
sudo -u "$ACTUAL_USER" bash << EOF
cd "$PROJECT_DIR"
if [ ! -d "venv" ]; then
    python3 -m venv venv
    echo "Virtual environment created."
fi

# Activate and install base packages
source venv/bin/activate
pip install --upgrade pip setuptools wheel

# Install ML/Web packages
pip install \
    flask \
    gunicorn \
    python-dotenv \
    requests \
    anthropic \
    openai \
    langchain \
    langchain-community \
    chromadb \
    sentence-transformers \
    PyPDF2 \
    tiktoken

echo "Python packages installed."
EOF

echo ""
echo "=========================================="
echo "Setup Complete!"
echo "=========================================="
echo ""
echo "Next steps:"
echo "1. Reboot if NVIDIA drivers were installed: sudo reboot"
echo "2. Clone/copy your ResearchBuddy code to: $PROJECT_DIR"
echo "3. Configure your .env file with API keys"
echo "4. Set up systemd service for production"
echo "5. Configure nginx reverse proxy (optional)"
echo ""
echo "Quick start:"
echo "  cd $PROJECT_DIR"
echo "  source venv/bin/activate"
echo "  python app.py"
echo ""
echo "Useful commands:"
echo "  nvidia-smi          # Check GPU status (after reboot)"
echo "  ollama list         # List Ollama models"
echo "  ufw status          # Check firewall"
echo "  systemctl status nginx"
echo ""
