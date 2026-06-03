## ADDED Requirements

### Requirement: All services run as Docker containers
The system SHALL define all six services — `traefik`, `frontend`, `backend`, `mqtt-handler`, `postgres`, `mosquitto` — in a single `docker-compose.yml` at the repository root.

#### Scenario: Full stack starts with one command
- **WHEN** the operator runs `docker compose up -d` on the host
- **THEN** all six containers start in correct dependency order and reach healthy/running state

#### Scenario: Startup ordering is enforced
- **WHEN** `docker compose up -d` is run on a cold host
- **THEN** `backend` and `mqtt-handler` do not attempt DB connections until `postgres` passes its healthcheck
- **THEN** `mqtt-handler` does not start until `mosquitto` is running

---

### Requirement: Traefik handles all external HTTPS traffic
Traefik v3 SHALL be the sole TLS termination point. It SHALL automatically obtain and renew Let's Encrypt certificates via ACME HTTP-01 challenge for `tatapower.esys.co.in`. All internal container-to-container traffic SHALL use plain HTTP.

#### Scenario: HTTPS certificate is auto-provisioned
- **WHEN** the Traefik container starts for the first time
- **THEN** it requests a certificate from Let's Encrypt for `tatapower.esys.co.in`
- **THEN** the certificate is stored in a named volume and reused on restart

#### Scenario: HTTP redirects to HTTPS
- **WHEN** a browser requests `http://tatapower.esys.co.in`
- **THEN** Traefik returns a 301 redirect to `https://tatapower.esys.co.in`

---

### Requirement: Frontend is served as a static nginx build
The `frontend` container SHALL serve the pre-built CRA output via `nginx:alpine`. It SHALL NOT run `react-scripts start`.

#### Scenario: React app loads
- **WHEN** a browser requests `https://tatapower.esys.co.in/`
- **THEN** Traefik routes the request to the `frontend` container
- **THEN** nginx returns the CRA `index.html`

#### Scenario: Client-side routing works
- **WHEN** a browser requests a deep route such as `https://tatapower.esys.co.in/dashboard`
- **THEN** nginx serves `index.html` (SPA fallback) rather than returning 404

---

### Requirement: Backend API is routable through Traefik
The `backend` container SHALL listen on port 8000 with plain HTTP. Traefik SHALL route `PathPrefix(/api)` and `PathPrefix(/database)` to it.

#### Scenario: API request reaches backend
- **WHEN** the frontend sends a request to `https://tatapower.esys.co.in/api/fetchWegid`
- **THEN** Traefik forwards the request to `backend:8000`
- **THEN** the backend responds with the data

---

### Requirement: Socket.IO is routable through Traefik
The `mqtt-handler` container SHALL expose Socket.IO on port 3003 with plain HTTP. Traefik SHALL route `PathPrefix(/socket.io)` to it, preserving WebSocket upgrade headers.

#### Scenario: Live data stream connects
- **WHEN** the Dashboard page loads in a browser
- **THEN** `socket.io-client` connects to `wss://tatapower.esys.co.in/socket.io`
- **THEN** Traefik upgrades the connection to WebSocket and forwards it to `mqtt-handler:3003`
- **THEN** the browser receives `recieve-temp` events with live sensor data

---

### Requirement: Mosquitto broker is accessible on port 1883
The `mosquitto` container SHALL expose port 1883 directly on the host. Authentication SHALL be required (no anonymous connections). The existing `esys` user credentials SHALL be preserved.

#### Scenario: Field IoT device connects and publishes
- **WHEN** a field transformer device connects to `tatapower.esys.co.in:1883` with username `esys`
- **THEN** Mosquitto accepts the connection
- **THEN** messages published to `TP/TMS/CBE` are received by the `mqtt-handler` container

#### Scenario: Anonymous connection is rejected
- **WHEN** a client connects to port 1883 without credentials
- **THEN** Mosquitto rejects the connection

---

### Requirement: PostgreSQL data persists across container restarts
The `postgres` container SHALL use a named Docker volume for its data directory. Data SHALL survive `docker compose down` and `docker compose up`.

#### Scenario: Data survives container restart
- **WHEN** `docker compose restart postgres` is run
- **THEN** all previously inserted rows are present after the container restarts

#### Scenario: Database is healthy before dependents start
- **WHEN** the postgres container is starting up
- **THEN** `backend` and `mqtt-handler` wait until `pg_isready` returns success before starting
