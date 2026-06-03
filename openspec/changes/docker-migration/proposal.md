## Why

The stack currently runs as a collection of manually managed processes on a single EC2 host — PM2 for Node services, a systemd Mosquitto broker, a bare PostgreSQL install, and React dev server with hardcoded Let's Encrypt cert paths. This makes deployments fragile, environment-specific, and hard to reproduce. Moving to Docker Compose gives us a single source of truth for the full stack, portable across environments, with Traefik handling TLS automatically.

## What Changes

- **New**: `docker-compose.yml` at repo root orchestrating all 6 services
- **New**: `Dockerfile` for `tataV11-backend` (shared image, different CMD for api vs mqtt-handler)
- **New**: Multi-stage `Dockerfile` for `tataV11-frontend` (CRA build → nginx static serving)
- **New**: `traefik/traefik.yml` — Traefik v3 with ACME Let's Encrypt auto-renewal
- **New**: `mosquitto/mosquitto.conf` + `mosquitto/passwd` — containerized Mosquitto, credentials preserved
- **New**: `.env` — all secrets and config values in one place (gitignored)
- **Modified**: `tataV11-backend/Database/db.js` — reads DB connection from env vars instead of `dbConfig.json`
- **Modified**: `tataV11-backend/handlers/mqttHandler.js` — removes hardcoded SSL cert paths, Socket.IO switches to plain HTTP internally, MQTT config from env vars
- **Modified**: `tataV11-backend/configHandlers/dbHandler.js` — returns env var values, removes `runBackend()` call
- **Modified**: `tataV11-backend/configHandlers/mqttConfigHandler.js` — returns env var values, removes `runBackend()` call
- **Modified**: `tataV11-backend/configHandlers/emailConfigHandler.js` — removes dead `runBackend()` call; email config persisted via bind-mount volume
- **Retired**: `tataV11-backend/server.js` — HTTPS server wrapper replaced by Traefik TLS termination
- **Retired**: `tataV11-backend/configHandlers/backend.js` — PM2 process management, irrelevant in Docker
- **Modified**: `tataV11-frontend/src/pages/Dashboard.jsx` — hardcoded Socket.IO URL (`https://tatapower.esys.co.in:3003`) replaced with `REACT_APP_SOCKET_URL` env var
- **Modified**: `tataV11-frontend/package.json` — dev start script drops hardcoded SSL cert env vars
- **BREAKING**: DB and MQTT settings pages become display-only (config changes require editing `.env` + container restart)
- **BREAKING**: `server.js` entry point retired; `app.js` is the only backend entry point

## Capabilities

### New Capabilities

- `container-infrastructure`: All six services (traefik, frontend, backend, mqtt-handler, postgres, mosquitto) defined and orchestrated in a single `docker-compose.yml` with health checks, named volumes, and correct startup ordering
- `config-management`: Application configuration migrated from hardcoded JSON files to environment variables; email config persisted as a bind-mounted volume for runtime editability

### Modified Capabilities

- none

## Impact

**Code files changed**: 7 backend files, 2 frontend files, 2 retired  
**New infra files**: `docker-compose.yml`, 2 Dockerfiles, `traefik/traefik.yml`, `tataV11-frontend/nginx.conf`, `mosquitto/mosquitto.conf`, `mosquitto/passwd`, `.env`  
**External dependencies**: Traefik v3, nginx:alpine, postgres:15, eclipse-mosquitto (all new); PM2 and concurrently no longer needed at runtime  
**Port changes**: `:3003` (Socket.IO) no longer exposed directly — routed through Traefik at `/socket.io`; `:1883` (MQTT) exposed directly for field IoT devices  
**Secrets**: DB password, MQTT credentials, JWT secret, email SMTP password move to `.env`
