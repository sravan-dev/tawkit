const express = require('express');
const http = require('http');
const { Server } = require('socket.io');
const path = require('path');

const app = express();
const server = http.createServer(app);
const io = new Server(server, {
  cors: { origin: '*' }
});

app.use(express.static(path.join(__dirname, 'public')));

// Room management
// rooms[roomId] = { host: { id, name }, guest: null, status: 'waiting'|'in-call' }
const rooms = {};

io.on('connection', (socket) => {
  console.log(`[+] Connected: ${socket.id}`);

  // Host creates the room and waits
  socket.on('create-room', (roomId, userName) => {
    rooms[roomId] = { host: { id: socket.id, name: userName }, guest: null, status: 'waiting' };
    socket.join(roomId);
    socket.roomId = roomId;
    socket.userName = userName;
    socket.role = 'host';
    console.log(`[Room ${roomId}] Host: ${userName}`);
  });

  // Guest knocks — triggers accept popup on host
  socket.on('knock', (roomId, userName) => {
    const room = rooms[roomId];
    if (!room) { socket.emit('room-not-found'); return; }
    if (room.status === 'in-call' || room.guest) { socket.emit('room-busy'); return; }

    // Store pending guest info on socket (not in room yet — not accepted)
    socket.pendingRoom  = roomId;
    socket.userName     = userName;
    socket.role         = 'guest';

    // Notify host
    io.to(room.host.id).emit('incoming-call', { guestId: socket.id, guestName: userName });
    console.log(`[Room ${roomId}] ${userName} is knocking`);
  });

  // Host accepts
  socket.on('accept-call', (guestId) => {
    const roomId = socket.roomId;
    const room   = rooms[roomId];
    if (!room) return;

    const guestSocket = io.sockets.sockets.get(guestId);
    if (!guestSocket) { socket.emit('guest-gone'); return; }

    room.guest  = { id: guestId, name: guestSocket.userName };
    room.status = 'in-call';

    guestSocket.join(roomId);
    guestSocket.roomId = roomId;

    // Tell guest to start — guest initiates offer
    guestSocket.emit('call-accepted', { hostId: socket.id, hostName: socket.userName, roomId });
    // Tell host too so UI switches
    socket.emit('call-started', { guestId, guestName: guestSocket.userName });

    console.log(`[Room ${roomId}] Call started: ${socket.userName} ↔ ${guestSocket.userName}`);
  });

  // Host declines
  socket.on('decline-call', (guestId) => {
    const guestSocket = io.sockets.sockets.get(guestId);
    if (guestSocket) guestSocket.emit('call-declined');
  });

  // WebRTC signaling relay
  socket.on('offer', ({ to, offer }) => {
    socket.to(to).emit('offer', { from: socket.id, offer, name: socket.userName });
  });

  socket.on('answer', ({ to, answer }) => {
    socket.to(to).emit('answer', { from: socket.id, answer });
  });

  socket.on('ice-candidate', ({ to, candidate }) => {
    socket.to(to).emit('ice-candidate', { from: socket.id, candidate });
  });

  // Chat messages
  socket.on('chat-message', ({ to, message }) => {
    socket.to(to).emit('chat-message', { from: socket.id, name: socket.userName, message, time: new Date().toISOString() });
  });

  // Disconnect
  socket.on('disconnect', () => {
    const roomId = socket.roomId;
    if (roomId && rooms[roomId]) {
      socket.to(roomId).emit('peer-left', { id: socket.id, name: socket.userName });
      if (socket.role === 'host') {
        delete rooms[roomId];
      } else {
        if (rooms[roomId]) { rooms[roomId].guest = null; rooms[roomId].status = 'waiting'; }
      }
    }
    // If guest was still knocking (never joined room)
    if (socket.pendingRoom && !socket.roomId) {
      const room = rooms[socket.pendingRoom];
      if (room) io.to(room.host.id).emit('knock-cancelled', { guestId: socket.id });
    }
    console.log(`[-] Disconnected: ${socket.id} (${socket.userName || 'unknown'})`);
  });
});

const os = require('os');

function getLocalIP() {
  const nets = os.networkInterfaces();
  for (const iface of Object.values(nets)) {
    for (const addr of iface) {
      if (addr.family === 'IPv4' && !addr.internal) return addr.address;
    }
  }
  return 'localhost';
}

const PORT = process.env.PORT || 3000;
server.listen(PORT, () => {
  const ip = getLocalIP();
  console.log(`\n🎙️  TawkIt signaling server running on port ${PORT}`);
  console.log(`   http://${ip}:${PORT}\n`);
});
