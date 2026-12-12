# FREECALL signaling server

Temporary Node.js + Socket.IO signaling service for the Flutter/WebRTC app.

## Requirements
- Node.js 20 or newer
- npm

## Run on the laptop
```powershell
cd server
npm install
npm start
```

The service listens on port 3000 by default and binds to 0.0.0.0 so other devices on the same LAN can reach it.

Health check: `http://LAPTOP_LAN_IP:3000/health`

## Identity model
Users enter a username only. The app should generate a random 32-byte device key once and store it locally; it is sent silently as the device identity, not shown as a password or entered by the user. The in-memory registry prevents another device from immediately claiming the same username while this server process is running. Restarting this temporary server clears the registry.

## Signaling events
- Client auth: Socket.IO handshake `auth: { username, deviceKey }`
- Server: `auth:ready`, `auth:error`, `presence:list`
- Client -> server: `call:offer`, `call:answer`, `call:ice`, `call:reject`, `call:end`
- Server -> client: `call:incoming`, `call:ringing`, `call:answered`, `call:ice`, `call:rejected`, `call:ended`

This service exchanges signaling metadata only. WebRTC carries the audio media peer-to-peer when possible. STUN helps discover network paths; a TURN relay is still needed for networks where direct connectivity fails. Do not expose this temporary server publicly without HTTPS/WSS, abuse controls, and a persistent identity store.
