## Context

The TataPower stack currently runs on a single EC2 instance (`ip-172-31-38-182`) as a mix of manually managed processes:
- React CRA dev server (HTTPS, certs hardcoded in `package.json`)
- Express API via PM2 (`app.js`, port 8000)
- MQTT handler via PM2 (`handlers/mqttHandler.js`, Socket.IO on port 3003 with hardcoded SSL certs)
- PostgreSQL installed directly on the host (`localhost:5432`)
- Mosquitto installed as a systemd service (port 1883, auth enabled via `/etc/mosquitto/passwd`)

Config is stored in three JSON files (`dbConfig.json`, `mqttConfig.json`, `emailConfig.json`) which the API can rewrite at runtime, then calls `runBackend()` to restart PM2. The email config handler has a bug: `runBackend()` is called after `return` and never executes.

All SSL is handled at the app layer via hardcoded paths to `/etc/letsencrypt/live/tatapower.esys.co.in/`.

## Goals / Non-Goals

**Goals:**
- All 6 services run as Docker containers orchestrated by a single `docker-compose.yml`
- Traefik handles TLS termination and auto-renews Let's Encrypt certs via ACME
- Infrastructure config (DB) is supplied via environment variables (`.env` file)
- Email and MQTT config persist across container restarts via bind-mounted JSON files
- Existing Mosquitto credentials (user `esys`) are preserved without a password reset
- Field IoT devices continue publishing MQTT on port 1883 without reconfiguration
- Socket.IO live data stream continues working, routed through Traefik on `/socket.io`

**Non-Goals:**
- Kubernetes or multi-host orchestration
- CI/CD pipeline setup
- Hot module replacement in the containerized frontend (static build only)
- Migrating existing PostgreSQL data (separate operational step, not a code task)
- Adding new application features alongside this migration

## Decisions

### 1. Single backend Dockerfile, two containers

`tataV11-backend` produces one image used by both `backend` and `mqtt-handler` containers with different `CMD` values (`node app.js` vs `node handlers/mqttHandler.js`). This avoids duplicating `node_modules` and keeps the build cache shared.

**Alternative considered:** Separate Dockerfiles per service — rejected because they share the same codebase, `package.json`, and `node_modules`.

### 2. Multi-stage Dockerfile for frontend

Stage 1 (`node:20-alpine`): runs `npm run build` with `REACT_APP_*` build args injected.
Stage 2 (`nginx:alpine`): copies the `build/` output and serves it as static files.

**Alternative considered:** Running `react-scripts start` in a container — rejected: dev server with SSL env vars is not suitable for production, and hot-reload has no value in a deployed container.

**Implication:** `REACT_APP_API_URL` and `REACT_APP_SOCKET_URL` must be known at build time, not runtime. They are passed as Docker build args.

### 3. Traefik v3 with ACME for TLS

Traefik replaces all app-layer SSL. It watches Docker labels on containers to auto-configure routing. ACME HTTP-01 challenge renews certs automatically. All internal service-to-service traffic is plain HTTP.

**Alternative considered:** Keeping manual Let's Encrypt with certbot — rejected: requires cron jobs, manual mounts, and still doesn't solve the hardcoded paths in the Node code.

### 4. Path-based Socket.IO routing through Traefik

The frontend connects to `wss://tatapower.esys.co.in/socket.io` (Traefik routes `PathPrefix(/socket.io)` → `mqtt-handler:3003`). Socket.IO's default path `/socket.io` is used so no `path` option is needed on either client or server.

**Alternative considered:** Subdomain (`ws.tatapower.esys.co.in`) — requires a DNS record change and a separate Traefik router rule. Path-based requires zero DNS changes.

**Alternative considered:** Direct port 3003 exposure — bypasses Traefik, loses centralized TLS and access logs.

### 5. Port 1883 exposed directly from Mosquitto container

Field IoT devices (transformers in the field) publish raw MQTT TCP to port 1883. Traefik HTTP routing cannot handle this protocol. The `mosquitto` container maps `1883:1883` directly to the host.

Traefik TCP EntryPoint routing was considered but adds complexity for no benefit — the MQTT connection needs no TLS and no path routing.

### 6. DB config: env vars only, display-only UI

`dbConfig.json` is eliminated. Its values move to `.env` and are read via `process.env.*` at container startup. The Settings UI page for DB config becomes read-only (display current values from env, no save button).

**Rationale:** DB connection details (hostname, port, user, database name) are infrastructure-level settings that almost never change. Changing them requires a container restart and typically a redeployment. Env vars in `.env` is the Docker-native pattern for infrastructure config.

### 7. MQTT config: bind-mount file, editable UI

MQTT connection settings (HOST, PORT, USERNAME, PASSWORD, PROTOCOL) are stored in `./config/mqttConfig.json` on the host and bind-mounted into the `mqtt-handler` container at the path given by `MQTT_CONFIG_PATH` (defaulting to `/app/config/mqttConfig.json`). The Settings UI page for MQTT config is an editable form. After saving via the UI, the admin runs `docker compose restart mqtt-handler` to apply the new connection settings. `MQTT_*` env vars are removed from `.env` and `.env.example`.

**Rationale:** MQTT credentials (broker host, port, username, password) are operational settings an admin may need to update — for example, when rotating the `esys` broker password. Unlike DB settings (which change only with infrastructure moves), MQTT credentials are closer to email credentials in nature. The bind-mount pattern is already established by the email config; MQTT follows the same model.

**Alternative considered:** Keeping MQTT in env vars (display-only UI) — this was the initial approach but requires editing `.env` and redeploying to change MQTT credentials, which is more disruptive than a `docker compose restart`.

### 8. Email config: bind-mount volume

`emailConfig.json` moves to `./config/emailConfig.json` on the host, mounted into the backend container. The write logic in `emailConfigHandler.js` is preserved (minus the dead `runBackend()` call). After saving new email settings via the UI, the admin runs `docker compose restart backend` for them to take effect.

**Rationale:** Email credentials (SMTP host, address, app password) are genuinely user-facing settings that admins update. A bind-mount preserves the current write-to-file pattern with minimal code change. This is better than the current state where `runBackend()` never fires anyway.

### 9. Mosquitto credentials preserved via copied passwd file

The existing `/etc/mosquitto/passwd` file (containing the `esys` user with its PBKDF2-SHA512 hash) is copied to `mosquitto/passwd` in the repo. The Mosquitto container mounts this file. No password reset needed.

**Security note:** The `mosquitto/passwd` file contains a hashed (not plaintext) password. It should not be committed to a public repository.

### 10. PostgreSQL: named volume for data persistence

`postgres` container uses a named Docker volume (`postgres_data`) for `/var/lib/postgresql/data`. Existing data migration (pg_dump → pg_restore) is an operational step outside this change's scope.

### 11. Startup ordering via depends_on + healthcheck

```
postgres (healthcheck: pg_isready) ──▶ backend
                                   ──▶ mqtt-handler
mosquitto ─────────────────────────▶ mqtt-handler
```

`backend` and `mqtt-handler` use `depends_on: condition: service_healthy` for postgres to prevent connection errors on cold start.

## Risks / Trade-offs

**Frontend env vars baked at build time** → `REACT_APP_API_URL` and `REACT_APP_SOCKET_URL` cannot change without rebuilding the image. Mitigation: document this clearly in `.env`; values are stable (they're the domain name).

**Existing PostgreSQL data not migrated by this change** → After cutover, the containerized postgres starts empty. Mitigation: perform `pg_dump` before stopping the old stack, `pg_restore` after the new stack is running. This is an operational step.

**Socket.IO URL change breaks cached browser sessions** → Users with old tabs open (`https://tatapower.esys.co.in:3003`) will lose the live data stream until they refresh. Mitigation: coordinate cutover during low-traffic window; the fix is a page refresh.

**Mosquitto persistence data not migrated** → `/var/lib/mosquitto/` (retained messages, etc.) is not migrated. Mitigation: Mosquitto persistence stores very little meaningful state for this use case (subscriber sessions, retained messages); acceptable to start fresh.

**`.env` file contains production secrets** → Must be `.gitignore`d. Mitigation: add `.env` to `.gitignore` and document that it must be created manually on the server.

**Settings UI DB save button removed** → The DB Settings page is now read-only; any admin who previously used it to change DB config will need to edit `.env` and redeploy instead. Mitigation: the page clearly displays current values.

## Migration Plan

1. Run `pg_dump` on the existing database and save the dump file
2. Copy `/etc/mosquitto/passwd` to `mosquitto/passwd` in the repo
3. Create `.env` with all required values (see `config-management` spec); create `./config/mqttConfig.json` with MQTT connection settings (HOST, PORT, USERNAME, PASSWORD, PROTOCOL)
4. Build and start the Docker stack: `docker compose up -d`
5. Verify all containers are healthy: `docker compose ps`
6. Restore the database dump: `pg_restore` into the postgres container
7. Test all routes through Traefik (frontend, API, Socket.IO)
8. Stop and disable PM2 processes: `pm2 delete all`
9. Stop and disable systemd Mosquitto: `sudo systemctl disable --now mosquitto`
10. Stop and disable systemd PostgreSQL (if applicable)

**Rollback:** PM2 processes and systemd services are not removed until step 8-10. If the Docker stack has issues, stop it with `docker compose down` and restart PM2/systemd services.

## Open Questions

- Does the Mosquitto container need TLS on port 1883 (MQTT over TLS, port 8883)? Currently the field devices connect without TLS. Left as-is for now.
- Should the `backend` and `mqtt-handler` containers share a `logs/` volume for Winston log files? Worth discussing before implementation.
