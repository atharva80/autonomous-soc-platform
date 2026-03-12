# Enterprise Banking Autonomous SOC Platform — Phase 1

## Architecture

```
┌──────────────┐     ┌─────────┐     ┌───────────────┐     ┌────────────┐
│ Mock Bank Log │────▶│  Vector  │────▶│ Wazuh Manager │────▶│ OpenSearch │
│  Generator    │     │ (ingest) │     │ (detection)   │     │(alerts_idx)│
└──────────────┘     └────┬─────┘     └───────────────┘     └─────┬──────┘
                          │                                        │
                          │ (parallel direct path)                 │
                          └───────────────────────────────────────▶│
                                                                   │
                                                              ┌────┴─────┐
                                                              │ Alert API│
                                                              │ (FastAPI)│
                                                              └──────────┘
```

**Data Flow:**
1. **Mock Generator** emits banking log events (auth, transactions, API calls, admin actions)
2. **Vector** ingests via HTTP and file, normalizes to standard schema
3. **Wazuh Manager** applies custom detection rules (brute force, credential stuffing, suspicious admin)
4. **OpenSearch** stores both raw normalized logs and Wazuh alerts in `alerts_index`
5. **Alert API** provides REST endpoints to query and analyze alerts
6. **RabbitMQ** installed for Phase 2 consumption (durable queue ready)

## Services & Ports

| Service               | Port  | Description                          |
|-----------------------|-------|--------------------------------------|
| Mock Generator        | 8000  | Log generation API                   |
| Alert API             | 8001  | REST API for alert queries           |
| OpenSearch            | 9200  | Search & analytics engine            |
| OpenSearch Dashboards | 5601  | Visualization UI                     |
| Wazuh Manager API     | 55000 | Wazuh management API                 |
| Wazuh Syslog (UDP)    | 1514  | Log reception from Vector            |
| RabbitMQ              | 5672  | Message queue (AMQP)                 |
| RabbitMQ Management   | 15672 | RabbitMQ web UI                      |
| Vector HTTP           | 8686  | Log ingestion endpoint               |

## Prerequisites

- **Docker** ≥ 24.x + **Docker Compose** v2+
- **Python** 3.11+ (for local development)
- At least **4 GB RAM** available for containers (OpenSearch + Wazuh are memory-hungry)

## Quick Start

### 1. Set vm.max_map_count (required for OpenSearch)

```bash
sudo sysctl -w vm.max_map_count=262144
# To persist: echo "vm.max_map_count=262144" | sudo tee -a /etc/sysctl.conf
```

### 2. Start all services

```bash
cd /path/to/HACKOHIRE
docker compose up --build -d
```

### 3. Wait for services to be healthy

```bash
# Check OpenSearch health
curl -sk -u admin:S0cPl@tform#2026! https://localhost:9200/_cluster/health | python3 -m json.tool

# Check Alert API
curl -s http://localhost:8001/health | python3 -m json.tool

# Check Mock Generator
curl -s http://localhost:8000/health | python3 -m json.tool
```

### 4. Generate test events

```bash
# Failed login burst (brute force)
curl -s "http://localhost:8000/emit?scenario=failed-logins-burst&count=20" | python3 -m json.tool

# Credential stuffing
curl -s "http://localhost:8000/emit?scenario=credential-stuffing&count=30" | python3 -m json.tool

# Suspicious admin actions
curl -s "http://localhost:8000/emit?scenario=suspicious-admin&count=10" | python3 -m json.tool

# Lateral movement
curl -s "http://localhost:8000/emit?scenario=lateral-movement" | python3 -m json.tool

# Data exfiltration
curl -s "http://localhost:8000/emit?scenario=exfiltration" | python3 -m json.tool

# Random events
curl -s "http://localhost:8000/emit?scenario=random&count=50" | python3 -m json.tool

# Continuous stream (5 events/sec for 30 seconds)
curl -s "http://localhost:8000/emit/continuous?rate=5&duration=30" | python3 -m json.tool
```

### 5. Query alerts

```bash
# Get all alerts
curl -s http://localhost:8001/alerts | python3 -m json.tool

# Filter by event type
curl -s "http://localhost:8001/alerts?event_type=auth_failure" | python3 -m json.tool

# Filter by user
curl -s "http://localhost:8001/alerts?user=user1@bankdemo.com" | python3 -m json.tool

# Full text search
curl -s "http://localhost:8001/alerts?q=brute+force" | python3 -m json.tool

# Alert statistics
curl -s http://localhost:8001/alerts/stats/summary | python3 -m json.tool

# Direct OpenSearch query
curl -sk -u admin:S0cPl@tform#2026! "https://localhost:9200/alerts_index/_search?pretty&size=5"
```

### 6. Run automated test scenarios

```bash
chmod +x test-scenarios/*.sh
bash test-scenarios/run_all.sh
```

## Stop & Cleanup

```bash
# Stop all services
docker compose down

# Stop and remove volumes (full reset)
docker compose down -v
```

## Local Development (Python venv)

```bash
python3 -m venv venv
source venv/bin/activate
pip install -r alert-api/requirements.txt -r mock-generator/requirements.txt
```

## Wazuh Custom Rules

Custom detection rules are in `wazuh/rules/local_rules.xml`:

| Rule ID | Level | Description                                          |
|---------|-------|------------------------------------------------------|
| 100001  | 3     | Single authentication failure                        |
| 100002  | 10    | Brute force: 5+ failures from same IP in 2 min       |
| 100003  | 10    | Targeted brute force: 5+ failures for same user      |
| 100004  | 12    | Credential stuffing: 20+ failures from IP in 1 min   |
| 100005  | 2     | Successful authentication                            |
| 100006  | 10    | Successful login after brute force (compromise)      |
| 100010  | 5     | Administrative action                                |
| 100011  | 12    | MFA disabled by admin                                |
| 100012  | 10    | Admin role granted (privilege escalation)            |
| 100013  | 13    | Audit log purge (anti-forensics)                     |
| 100014  | 10    | Data export by admin (exfiltration risk)             |
| 100015  | 11    | Rapid admin actions (5+ in 2 min)                    |
| 100020  | 2     | Financial transaction                                |
| 100021  | 8     | Large/suspicious transaction                         |
| 100030  | 2     | API call                                             |
| 100031  | 7     | Unauthorized API access (401/403)                    |
| 100032  | 6     | API server error (500)                               |

## JSON Schemas

- `docs/schemas/normalized_log_event.json` — Standard log event schema
- `docs/schemas/alert_object.json` — Alert object in OpenSearch
- `docs/schemas/incident_object.json` — Incident object (Phase 2)

## Credentials (Prototype Only)

| Service    | Username | Password          |
|------------|----------|-------------------|
| OpenSearch | admin    | S0cPl@tform#2026! |
| Wazuh API  | wazuh-wui| W@zuhAp1#Sec2026!     |
| RabbitMQ   | soc_user | soc_pass_secure   |

> ⚠️ **Do NOT use these credentials in production.** Use Vault or a proper secrets manager.
