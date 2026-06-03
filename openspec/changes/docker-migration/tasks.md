## 1. Pre-migration Prep

- [ ] 1.1 Create `mosquitto/` directory and copy `/etc/mosquitto/passwd` from the server into `mosquitto/passwd`
- [x] 1.2 Create `mosquitto/mosquitto.conf` replicating the current config (`allow_anonymous false`, `password_file`, `persistence true`, `listener 1883`)
- [x] 1.3 Create `config/` directory at repo root and copy current `tataV11-backend/configHandlers/emailConfig.json` into `config/emailConfig.json`
- [x] 1.4 Add `.env`, `mosquitto/passwd`, and `config/emailConfig.json` to `.gitignore`
- [x] 1.5 Create `.env.example` at repo root with all required variable names and placeholder values (no real secrets)
- [x] 1.6 Update `.env.example` to remove `MQTT_HOST`, `MQTT_PORT`, `MQTT_USERNAME`, `MQTT_PASSWORD`, `MQTT_PROTOCOL` variables; add a comment noting that MQTT connection settings are stored in `config/mqttConfig.json`
- [ ] 1.7 Create `config/mqttConfig.json` on the server (not committed) with real values: `HOST`, `PORT`, `USERNAME`, `PASSWORD`, `PROTOCOL`; add `config/mqttConfig.json` to `.gitignore`

## 2. Backend — Config Migration

- [x] 2.1 Update `tataV11-backend/Database/db.js` to build the pg-promise connection string from `process.env.DB_HOST/DB_PORT/DB_USER/DB_PASSWORD/DB_NAME` instead of reading `dbConfig.json`
- [x] 2.2 Update `tataV11-backend/handlers/mqttHandler.js` to read MQTT connection options from the bind-mount config file (`process.env.MQTT_CONFIG_PATH` defaulting to `/app/config/mqttConfig.json`) instead of `process.env.MQTT_*` env vars
- [x] 2.3 Update `tataV11-backend/handlers/mqttHandler.js` to remove the `https.createServer` + cert file reads; replace with a plain `require('http').createServer()` for the Socket.IO server
- [x] 2.4 Update `tataV11-backend/configHandlers/dbHandler.js` to return env var values in `getPrevDbSetting`; remove `runBackend()` call and import from `dbConfigMiddleware`
- [x] 2.5 Update `tataV11-backend/configHandlers/mqttConfigHandler.js` to read/write from the bind-mount path (`process.env.MQTT_CONFIG_PATH` defaulting to `/app/config/mqttConfig.json`); `getPrevMqttSetting` reads all five fields (HOST, PORT, USERNAME, PASSWORD, PROTOCOL) from the file; `mqttConfigMiddleware` writes all five fields and responds with a restart notice (matching `emailConfigHandler.js` pattern)
- [x] 2.6 Update `tataV11-backend/configHandlers/emailConfigHandler.js` to read/write from the bind-mount path (`process.env.EMAIL_CONFIG_PATH` defaulting to `/app/config/emailConfig.json`); remove the dead `runBackend()` call after `return`

## 3. Frontend — Code Changes

- [x] 3.1 Update `tataV11-frontend/src/pages/Dashboard.jsx` line 12: replace hardcoded `io("https://tatapower.esys.co.in:3003", {secure: true})` with `io(process.env.REACT_APP_SOCKET_URL)`
- [x] 3.2 Update `tataV11-frontend/package.json` `start` script: remove `HTTPS=true SSL_CRT_FILE=... SSL_KEY_FILE=...` prefix (keep `react-scripts start` only)

## 4. Settings UI — Display-Only for DB and MQTT

- [x] 4.1 Update `tataV11-frontend/src/components/ui/settingsPage/DbSettings.jsx`: replace form inputs with read-only display of current values; remove the save/submit button and its submit handler
- [x] 4.2 Update `tataV11-frontend/src/components/ui/settingsPage/MqttSettings.jsx`: restore editable form with inputs for HOST, PORT, USERNAME (text) and PASSWORD (password type) and PROTOCOL; add `handleChange` and `clickSubmit` (PATCH to `/mqttConfig`); add save button; show restart notice for `mqtt-handler` (matching `EmailSettings.jsx` pattern)

## 5. Infrastructure Files

- [x] 5.1 Create `tataV11-backend/Dockerfile`: `node:20-alpine`, copy `package.json`, run `npm ci --omit=dev`, copy source; default `CMD ["node", "app.js"]`
- [x] 5.2 Create `tataV11-frontend/Dockerfile`: Stage 1 — `node:20-alpine`, accept `REACT_APP_API_URL` and `REACT_APP_SOCKET_URL` as `ARG`, run `npm ci` + `npm run build`; Stage 2 — `nginx:alpine`, copy `build/` output and custom `nginx.conf`
- [x] 5.3 Create `tataV11-frontend/nginx.conf`: serve static files from `/usr/share/nginx/html`, add `try_files $uri /index.html` SPA fallback, set correct MIME types
- [x] 5.4 Create `traefik/traefik.yml`: define `web` (:80) and `websecure` (:443) entrypoints; enable Docker provider with `exposedByDefault: false`; configure ACME resolver with HTTP-01 challenge and Let's Encrypt production endpoint; store certs in `/letsencrypt/acme.json`
- [x] 5.5 Create `docker-compose.yml` with all six services:
  - `traefik`: image `traefik:v3`, mounts `/var/run/docker.sock` and `letsencrypt` volume, ports `80:80` and `443:443`, loads `traefik/traefik.yml`
  - `frontend`: built from `tataV11-frontend/Dockerfile` with build args; Traefik labels for host rule and catch-all path
  - `backend`: built from `tataV11-backend/Dockerfile`, `CMD ["node", "app.js"]`; env vars from `.env`; Traefik labels for `/api` and `/database` prefixes; `depends_on: postgres: condition: service_healthy`
  - `mqtt-handler`: same image as `backend`, `CMD ["node", "handlers/mqttHandler.js"]`; env vars from `.env`; Traefik labels for `/socket.io` prefix with WebSocket passthrough; `depends_on: postgres: condition: service_healthy` and `mosquitto: condition: service_started`; bind-mount `./config:/app/config`
  - `postgres`: image `postgres:15-alpine`; env vars `POSTGRES_USER/PASSWORD/DB` from `.env`; named volume `postgres_data`; healthcheck `pg_isready -U $POSTGRES_USER`
  - `mosquitto`: image `eclipse-mosquitto:2`; mounts `./mosquitto/mosquitto.conf` and `./mosquitto/passwd` read-only; named volume `mosquitto_data`; port `1883:1883`
- [ ] 5.6 Create `.env` on the server (not committed) with all real values: `DB_HOST=postgres`, `DB_PORT=5432`, `DB_USER`, `DB_PASSWORD`, `DB_NAME`, `REACT_APP_API_URL=https://tatapower.esys.co.in`, `REACT_APP_SOCKET_URL=https://tatapower.esys.co.in`, `JWT_SECRET`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`, `ACME_EMAIL` (MQTT connection settings are in `config/mqttConfig.json` — see task 1.7)

## 6. Verification

- [ ] 6.1 Run `docker compose build` — confirm all images build without errors
- [ ] 6.2 Run `docker compose up -d` — confirm all containers reach running/healthy state (`docker compose ps`)
- [ ] 6.3 Verify frontend loads at `https://tatapower.esys.co.in` and client-side routing works (navigate to `/dashboard` directly)
- [ ] 6.4 Verify API responds: `curl https://tatapower.esys.co.in/api/...` returns data (not a 404 from nginx)
- [ ] 6.5 Verify Socket.IO connects: open Dashboard in browser and confirm live `recieve-temp` events arrive
- [ ] 6.6 Verify MQTT publishes reach the handler: check `docker compose logs mqtt-handler` for "MQTT Connected"
- [ ] 6.7 Verify email config bind-mount: update email settings via UI, run `docker compose restart backend`, confirm new SMTP settings are active

## 7. Cutover (Server-Side Operational Steps)

- [ ] 7.1 Run `pg_dump -U postgres tata-database > tata-database.sql` on the host to back up existing data
- [ ] 7.2 Run `docker compose up -d postgres` and wait for it to be healthy before restoring
- [ ] 7.3 Restore: `cat tata-database.sql | docker compose exec -T postgres psql -U $POSTGRES_USER -d $POSTGRES_DB`
- [ ] 7.4 Start the full stack: `docker compose up -d`
- [ ] 7.5 Run smoke tests (see Group 6 tasks above)
- [ ] 7.6 Stop PM2 processes: `pm2 delete all`
- [ ] 7.7 Disable systemd Mosquitto: `sudo systemctl disable --now mosquitto`
- [ ] 7.8 Disable systemd PostgreSQL (if running as a service): `sudo systemctl disable --now postgresql`
