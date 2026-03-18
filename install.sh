#!/bin/bash
# ============================================================
#  TawkIt — Amazon Linux 2 Setup Script
#  Run as root or with sudo: bash install.sh
# ============================================================

set -e

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

info()    { echo -e "${GREEN}[TawkIt]${NC} $1"; }
warning() { echo -e "${YELLOW}[WARN]${NC}  $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

echo ""
echo "  ████████╗ █████╗ ██╗    ██╗██╗  ██╗██╗████████╗"
echo "     ██╔══╝██╔══██╗██║    ██║██║ ██╔╝██║╚══██╔══╝"
echo "     ██║   ███████║██║ █╗ ██║█████╔╝ ██║   ██║   "
echo "     ██║   ██╔══██║██║███╗██║██╔═██╗ ██║   ██║   "
echo "     ██║   ██║  ██║╚███╔███╔╝██║  ██╗██║   ██║   "
echo "     ╚═╝   ╚═╝  ╚═╝ ╚══╝╚══╝ ╚═╝  ╚═╝╚═╝   ╚═╝   "
echo ""
info "One-to-one WebRTC Video Chat — Amazon Linux 2 Installer"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# ── Check root ──
if [[ $EUID -ne 0 ]]; then error "Please run as root: sudo bash install.sh"; fi

APP_DIR="/opt/tawkit"
APP_USER="tawkit"
PORT=3000

# ── 1. Node.js ──
info "Checking Node.js..."
if ! command -v node &>/dev/null; then
  info "Installing Node.js 18 via NodeSource..."
  curl -fsSL https://rpm.nodesource.com/setup_18.x | bash -
  yum install -y nodejs
else
  NODE_VER=$(node -v | cut -d'v' -f2 | cut -d'.' -f1)
  if [[ $NODE_VER -lt 16 ]]; then
    warning "Node.js v$NODE_VER found. Upgrading to v18..."
    curl -fsSL https://rpm.nodesource.com/setup_18.x | bash -
    yum install -y nodejs
  else
    info "Node.js $(node -v) already installed ✓"
  fi
fi

# ── 2. App user ──
info "Creating app user '$APP_USER'..."
if ! id "$APP_USER" &>/dev/null; then
  useradd --system --shell /sbin/nologin --home "$APP_DIR" "$APP_USER"
fi

# ── 3. Copy app files ──
info "Installing TawkIt to $APP_DIR..."
mkdir -p "$APP_DIR"

# Copy files from the directory where install.sh lives
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cp -r "$SCRIPT_DIR"/. "$APP_DIR/"
chown -R "$APP_USER":"$APP_USER" "$APP_DIR"

# ── 4. npm install ──
info "Installing Node dependencies..."
cd "$APP_DIR"
sudo -u "$APP_USER" npm install --production

# ── 5. systemd service ──
info "Creating systemd service..."
cat > /etc/systemd/system/tawkit.service << EOF
[Unit]
Description=TawkIt WebRTC Video Chat Server
Documentation=https://github.com/your-org/tawkit
After=network.target

[Service]
Type=simple
User=$APP_USER
WorkingDirectory=$APP_DIR
ExecStart=/usr/bin/node $APP_DIR/server.js
Restart=on-failure
RestartSec=5
StandardOutput=journal
StandardError=journal
SyslogIdentifier=tawkit
Environment=PORT=$PORT
Environment=NODE_ENV=production

# Security hardening
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=full

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable tawkit
systemctl start tawkit

sleep 2

if systemctl is-active --quiet tawkit; then
  info "TawkIt service started successfully ✓"
else
  error "Service failed to start. Check: journalctl -u tawkit -n 30"
fi

# ── 6. Firewall ──
info "Opening port $PORT in firewall..."
if command -v firewall-cmd &>/dev/null && systemctl is-active --quiet firewalld; then
  firewall-cmd --permanent --add-port=${PORT}/tcp
  firewall-cmd --reload
  info "firewalld: port $PORT opened ✓"
else
  warning "firewalld not running. If using iptables, run:"
  warning "  iptables -A INPUT -p tcp --dport $PORT -j ACCEPT"
fi

# ── Done ──
PUBLIC_IP=$(curl -s --max-time 4 http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null || echo "YOUR_SERVER_IP")

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "${GREEN}  ✅  TawkIt is LIVE!${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "  🌐  App URL:    http://$PUBLIC_IP:$PORT"
echo ""
echo "  📋  Useful commands:"
echo "      systemctl status tawkit          # check status"
echo "      systemctl restart tawkit         # restart"
echo "      journalctl -u tawkit -f          # live logs"
echo ""
echo "  💡  For HTTPS (required for production):"
echo "      See README.md — set up Nginx + Certbot"
echo ""
