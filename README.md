# 🎙️ TawkIt — WebRTC One-to-One Video Chat

A minimal, real-time peer-to-peer video chat application built with **Node.js**, **Socket.IO**, and the browser **WebRTC API**. No plugins. No accounts. Just share a room code.

---

## Architecture

```
Browser A ─────────────────────────────── Browser B
   │      WebRTC P2P (audio/video/data)      │
   │                                         │
   └──── signaling only ─→ Node.js ←─────────┘
              (Socket.IO — offer/answer/ICE)
```

- **Signaling Server** — `server.js` (Express + Socket.IO)  
- **WebRTC** — handled entirely in the browser (no media passes through server)  
- **STUN** — Google's public STUN servers (no TURN needed for most networks)

---

## Quick Start on Amazon Linux 2

### 1. Upload files to your EC2 instance

```bash
scp -r ./tawkit ec2-user@YOUR_IP:/home/ec2-user/
```

### 2. Run the installer

```bash
cd /home/ec2-user/tawkit
sudo bash install.sh
```

This will:
- Install Node.js 18 if missing
- Create a dedicated `tawkit` system user
- Copy app to `/opt/tawkit`
- Create and start a `systemd` service
- Open port 3000 in firewalld

### 3. Open your browser

```
http://YOUR_EC2_IP:3000
```

> ⚠️ **WebRTC requires HTTPS in production.** See the HTTPS section below.

---

## Manual Setup (without installer)

```bash
# Install Node.js 18
curl -fsSL https://rpm.nodesource.com/setup_18.x | sudo bash -
sudo yum install -y nodejs

# Install dependencies
cd tawkit
npm install

# Start server
node server.js

# Or with PM2 (persistent)
npm install -g pm2
pm2 start server.js --name tawkit
pm2 save
pm2 startup
```

---

## HTTPS Setup (Required for Production)

WebRTC `getUserMedia()` only works over HTTPS (or localhost).

### Step 1 — Install Nginx

```bash
sudo amazon-linux-extras install nginx1
sudo systemctl enable --now nginx
```

### Step 2 — Install Certbot

```bash
sudo yum install -y certbot python3-certbot-nginx
sudo certbot --nginx -d yourdomain.com
```

### Step 3 — Copy Nginx config

```bash
sudo cp nginx-tawkit.conf /etc/nginx/conf.d/tawkit.conf
# Edit the file and replace "yourdomain.com" with your domain
sudo nginx -t && sudo systemctl reload nginx
```

### Step 4 — Open port 443 in EC2 Security Group

In the AWS Console → EC2 → Security Groups → add inbound rule:
- Type: HTTPS, Port: 443, Source: 0.0.0.0/0

---

## Useful Commands

```bash
# Service status
sudo systemctl status tawkit

# Live logs
sudo journalctl -u tawkit -f

# Restart
sudo systemctl restart tawkit

# Stop
sudo systemctl stop tawkit
```

---

## How It Works

1. **User A** opens the app → enters name + room code → clicks Join
2. Server receives `join-room` event — stores room state
3. **User B** opens same room code → server notifies User A a peer joined
4. User A creates an **RTCPeerConnection** and sends an **Offer** (SDP) via Socket.IO
5. User B receives offer → creates answer → sends back
6. ICE candidates are exchanged through the signaling server
7. P2P connection established — audio/video flows **directly** between browsers
8. Chat messages also relay through Socket.IO

---

## Project Structure

```
tawkit/
├── server.js            ← Signaling server (Express + Socket.IO)
├── public/
│   └── index.html       ← Full frontend (WebRTC + UI)
├── install.sh           ← Amazon Linux 2 one-command installer
├── nginx-tawkit.conf    ← Nginx reverse proxy + SSL config
└── README.md
```

---

## Security Notes

- Max **2 users per room** enforced server-side
- Room codes expire when empty
- For production, add room auth tokens
- Add a TURN server for users behind strict NATs (e.g., Twilio or coturn)

---

## Adding a TURN Server (Advanced)

If users report connection issues on corporate/strict networks, set up `coturn`:

```bash
sudo yum install -y coturn
```

Then update `iceConfig` in `index.html`:

```js
const iceConfig = {
  iceServers: [
    { urls: 'stun:stun.l.google.com:19302' },
    {
      urls: 'turn:YOUR_SERVER_IP:3478',
      username: 'tawkit',
      credential: 'your-secret'
    }
  ]
};
```
