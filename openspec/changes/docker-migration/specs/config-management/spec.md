## ADDED Requirements

### Requirement: Database connection config is supplied via environment variables
The backend SHALL read PostgreSQL connection details from environment variables instead of `dbConfig.json`. The required variables are: `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_NAME`.

#### Scenario: Backend connects to postgres container
- **WHEN** the `backend` container starts with `DB_HOST=postgres` in its environment
- **THEN** `Database/db.js` connects to the `postgres` service on the Docker network
- **THEN** all API routes that query the database function correctly

#### Scenario: Missing env var causes clear failure
- **WHEN** the `backend` container starts without `DB_HOST` set
- **THEN** the pg-promise connection fails at startup with a descriptive error

---

### Requirement: MQTT connection config persists via bind-mounted file
MQTT connection settings (HOST, PORT, USERNAME, PASSWORD, PROTOCOL) SHALL be stored in `./config/mqttConfig.json` on the host and bind-mounted into the `mqtt-handler` container at the path specified by `MQTT_CONFIG_PATH` (defaulting to `/app/config/mqttConfig.json`). The file SHALL persist across container restarts and image rebuilds. After the UI saves new MQTT settings, a `docker compose restart mqtt-handler` is required to apply them.

#### Scenario: MQTT handler connects to broker
- **WHEN** the `mqtt-handler` container starts with a valid `mqttConfig.json` at `MQTT_CONFIG_PATH`
- **THEN** `handlers/mqttHandler.js` reads HOST, PORT, USERNAME, PASSWORD, PROTOCOL from the file
- **THEN** the handler connects to the broker and subscribes to `TP/TMS/CBE`

#### Scenario: Missing config file causes clear error
- **WHEN** the `mqtt-handler` starts and `./config/mqttConfig.json` does not exist on the host
- **THEN** the handler logs a clear error referencing the missing file path

---

### Requirement: Email config persists via bind-mounted file
Email configuration (SMTP host, port, address, password) SHALL be stored in `./config/emailConfig.json` on the host and bind-mounted into the `backend` container. The file SHALL persist across container restarts and image rebuilds. After the UI saves new email settings, a `docker compose restart backend` is required to apply them.

#### Scenario: Email config survives container restart
- **WHEN** an admin updates email settings via the Settings UI and runs `docker compose restart backend`
- **THEN** the backend reads the updated `emailConfig.json` from the bind-mount
- **THEN** scheduled email reports use the new SMTP credentials

#### Scenario: Missing config file causes clear error
- **WHEN** the backend starts and `./config/emailConfig.json` does not exist on the host
- **THEN** the backend logs a clear error referencing the missing file path

---

### Requirement: DB settings page is display-only
The Settings UI page for DB config SHALL display the current values (read from the API endpoint) but SHALL NOT allow saving changes. The save/submit action is removed.

#### Scenario: Admin views DB settings
- **WHEN** an admin navigates to the DB Settings page
- **THEN** the page displays the current `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_NAME` values
- **THEN** no input fields or save button are rendered

---

### Requirement: MQTT settings page is editable
The Settings UI page for MQTT config SHALL allow an admin to update connection settings (HOST, PORT, USERNAME, PASSWORD, PROTOCOL) via an editable form. On save, the UI SHALL PATCH the new values to the backend, which writes them to the bind-mount config file. The page SHALL display a notice that `docker compose restart mqtt-handler` is required to apply the changes.

#### Scenario: Admin updates MQTT settings
- **WHEN** an admin submits new MQTT settings via the Settings UI
- **THEN** the frontend sends a PATCH request to `/mqttConfig`
- **THEN** the backend writes the new values to `mqttConfig.json`
- **THEN** the UI confirms success and shows the restart notice

#### Scenario: Updated MQTT settings take effect after restart
- **WHEN** an admin has saved new MQTT settings and runs `docker compose restart mqtt-handler`
- **THEN** the `mqtt-handler` reads the new connection details from the file
- **THEN** it connects to the broker with the updated credentials

---

### Requirement: All secrets are defined in a single .env file
A `.env` file at the repository root SHALL supply all secrets and environment-specific values to `docker-compose.yml`. The file SHALL be `.gitignore`d. A `.env.example` file with placeholder values SHALL be committed to the repository.

#### Scenario: Stack starts cleanly with a populated .env
- **WHEN** an operator copies `.env.example` to `.env`, fills in real values, and runs `docker compose up -d`
- **THEN** all containers start and connect to each other without hardcoded values in any source file

#### Scenario: .env is not committed to git
- **WHEN** `git status` is checked after creating `.env`
- **THEN** `.env` does not appear in the output (it is gitignored)

---

### Requirement: No hardcoded SSL certificate paths remain in application code
All references to `/etc/letsencrypt/live/tatapower.esys.co.in/` SHALL be removed from `server.js`, `mqttHandler.js`, and `frontend/package.json`. TLS is handled exclusively by Traefik.

#### Scenario: Backend starts without cert files present
- **WHEN** the `backend` container starts in an environment without Let's Encrypt cert files
- **THEN** the server starts successfully on plain HTTP port 8000

#### Scenario: mqtt-handler starts without cert files present
- **WHEN** the `mqtt-handler` container starts
- **THEN** the Socket.IO server binds to port 3003 on plain HTTP without reading any cert files
