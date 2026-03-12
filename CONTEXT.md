# PROJECT CONTEXT: Enterprise Banking Autonomous SOC Platform (Prototype)
**Purpose:** provide a single-file, machine- and human-readable context document to bootstrap the prototype implementation. This file is strictly limited to the two prototype phases required: **Phase 1 (Detection pipeline)** and **Phase 2 (AI Intelligence layer)**. It maps dependencies, services, deployment notes, and concrete deliverables for each phase. Refer to the project PPT for architecture details; this file intentionally includes only what is needed to implement the prototype.

---
## Quick summary (one-liner)
- Phase 1: Log pulling → Vector ingestion → Wazuh detection → OpenSearch alert indexing (alerts_index).  
- Phase 2: AI layer: consume alerts → re-correlation → UEBA & graph analysis → Structured Incident Object (incidents_index) → LLM playbook generation → permissioned execution via SOAR.

---
## Constraints & non-negotiables
- **No external/cloud dependencies** for core pipeline: all services and models must be runnable locally or on-prem.  
- **Outbound-only** model from production: ingestion must be pull/push from production to SOC; no inbound connections into production.  
- **All code containerized** and Kubernetes-deployable (use docker-compose for local dev, kind/k3s for cluster).  
- **Security**: TLS for inter-service comms in prod; secrets via Vault (or env files for prototype).  
- **Phases are sequential**: deliver Phase 1 fully before enabling Phase 2 components.

---
# Phase 1 — Detection Pipeline (MVP)
**Goal:** Build a stable, testable detection pipeline that ingests logs, normalizes them, runs rule-based detection, and writes alerts to OpenSearch. Deliver a working pipeline that produces alerts that can be consumed by Phase 2 later.

### Core components (containers)
- **Vector** (unified ingestion & normalization) — receives inputs, normalizes JSON schema, forwards to Wazuh/OpenSearch.  
- **Wazuh Manager + Indexer** (SIEM) — rule engine, alert generation. Use Wazuh Docker/Helm deployment. Use OpenSearch as indexer.  
- **OpenSearch** (alerts_index) — storage for alerts produced by Wazuh.  
- **RabbitMQ** — durable queue (install in Phase 1 to avoid migration friction). Wazuh → RabbitMQ publisher optional (or write directly to OpenSearch and add publisher adapter).  
- **Log Generator (mock bank)** — a lightweight service emitting configurable log types: auth, transaction, API, admin actions. Expose outputs by file/syslog/HTTP to Vector inputs. (For testing).  
- **Alert API** — FastAPI service to query alerts_index and incidents_index later (REST endpoints).  
- **Prometheus + Grafana** (optional but recommended) — basic observability (ingestion rate, queue depth, alert rate).

### Runtime & infra dependencies (host)
- Docker & docker-compose (dev flow)  
- kubectl + kind or k3s (for Kubernetes testing)  
- Python 3.11+ (for microservices)  
- Helm (recommended for Wazuh/OpenSearch charts)  

### Phase 1 Python service dependencies (pip)
```
fastapi uvicorn pydantic opensearch-py aio-pika python-dotenv faker loguru requests
```

### Minimal data flow (Phase 1)
```
Log Source (mock or real) -> Vector -> Wazuh -> OpenSearch (alerts_index)
```
Optionally: Vector forwards normalized JSON directly to OpenSearch as well (parallel path) for development convenience.

### Deployment notes
- Use docker-compose for rapid prototype, with single-node OpenSearch and single Wazuh manager. Bind persistent volumes for OpenSearch data.  
- For K8s: deploy components in `soc-platform` namespace. Vector as DaemonSet in production-like environment; for prototype you can run Vector as Deployment.  
- Wazuh requires manager + indexer (OpenSearch). Use community Helm charts for Wazuh if using Kubernetes.  
- OpenSearch requires at least 1 master and 1 data node. For prototype, one node with persistent storage is acceptable.
- Expose OpenSearch 9200 for API; Wazuh API port for manager; RabbitMQ default ports for debugging but use internal ClusterIP in K8s.

### Config & secrets
- For prototype, store credentials in `.env` files (do NOT commit). In production use Vault.  
- Vector configuration should implement parsing rules, mapping to standard schema fields (timestamp, host, service, user, event.type, message, metadata.asset_id).

### Phase 1 deliverables (concrete)
- docker-compose.yml that starts Vector, Wazuh, OpenSearch, RabbitMQ, mock log generator, alert-api.  
- Vector config file (`vector.toml` / YAML) with inputs for file/syslog/http and outputs to Wazuh/OpenSearch.  
- Basic Wazuh rule example(s) to detect: multiple failed logins, high-rate login attempts, suspicious admin actions.  
- Alert API (FastAPI) with endpoints: `GET /alerts`, `GET /alerts/{id}`, `GET /health`.  
- README with start/stop commands and test case instructions (generate burst login, validate alert ingestion).

---
# Phase 2 — AI Intelligence Layer (MVP)
**Goal:** Build a consumer that reads alerts, performs entity-aware re-correlation, applies UEBA and graph analysis, produces a structured Incident Object (stored in `incidents_index`), enriches with CVE/exploit context, and generates a playbook via a locally hosted LLM service. The LLM output must be validated and only executed if human approval is provided (SOAR gating).

### Core components (containers / services)
- **AI Intelligence Service** (primary microservice) — consumes alerts (RabbitMQ consumer or poller), groups alerts by entity/time-window, performs feature extraction, runs anomaly detection models, builds attack graph, computes composite risk score, builds Incident Object, writes to `incidents_index` and publishes to `llm` queue for advisory.  
- **Feature Store / Cache** (Redis or lightweight service) — optional but recommended for baselines. Cache historical aggregates per-entity for fast lookup.  
- **Graph DB (optional)** — Neo4j for richer entity relationship modeling. For prototype, `networkx` in-memory graphs are acceptable and persist graphs to OpenSearch as needed.  
- **LLM Advisory Service** — local LLM endpoint wrapper. Options: Ollama, running local LLaMA-based model (if hardware supports) or a small Mistral/Alpaca family model. MUST accept structured JSON only. Return: playbook JSON + human-readable summary.  
- **SOAR Adapter** — service that logs proposed actions and exposes approval endpoints. After approval, it executes playbook actions (Ansible / shell scripts / simulated actions for prototype). Provide dry-run mode.

### Phase 2 Python / ML dependencies (add to Phase 1)
```
numpy pandas scikit-learn pyod networkx torch transformers sentence-transformers aio-pika redis
```

### AI logic — minimal prototype algorithms
- **Alert Aggregation:** sliding window (configurable e.g., 5 min window with 1 min overlap), group by entity key (user@domain, host, source_ip).  
- **Feature Engineering:** counts, rates, inter-event time, geo-delta, prior-occurrence frequency, sequence of MITRE tags. Persist features to Redis or OpenSearch.  
- **UEBA / Anomaly Detection:** IsolationForest or LOF on rolling features; produce anomaly score (0..1).  
- **Graph Correlation:** use `networkx` to link entities using event edges (login-from-IP→host, session-token→user). Produce graph metrics (connected components, path lengths).  
- **Risk Scoring:** Weighted model (same as PPT): UEBA 30%, Asset criticality 25%, Threat intelligence confidence 20%, CVE exploitability 15%, Lateral movement indicators 10%. Normalize to 0–100.  
- **Incident Object schema (minimum):** `{incident_id, created_at, entities[], timeline[], mitre[], risk_score, confidence, cve_matches[], recommended_actions[]}`. Store in `incidents_index`.

### Enrichment sources (local/offline)
- **Local CVE DB:** download NVD JSON and store locally, or seed with small test CVE dataset. Matching by package/asset fingerprint or CVE mention in alerts.  
- **Exploit/POC mapping:** local DB or CSV mapping CVE → exploit availability flag (prototype: simple mapping).  
- **Threat Intel:** import local MISP feed or seeded IOC list (hashes, domains) for prototype.

### LLM Advisory constraints & flow
- Input: structured Incident JSON only (max-size enforced).  
- Guardrails: templates + schema enforcement. No free-text prompts.  
- Output: playbook JSON with ordered steps, estimated impact, required approvals, rollback steps.  
- Validation: output JSON schema validation + policy filter (no sensitive data egress).  
- Human Approval: SOAR adapter shows playbook and asks an `approve` API call; on approval executes actions (simulate first).

### Phase 2 deployment notes
- AI service horizontally scalable: partition by entity hash for consistent processing (K8s HPA).  
- LLM requires GPU for larger models — test with CPU-only small model initially.  
- Use RabbitMQ as ingestion queue; AI service consumes and publishes findings to `incidents` queue.  
- Persist incidents to OpenSearch (`incidents_index`) for retrieval and audit.

### Phase 2 deliverables (concrete)
- `ai-intel` microservice (FastAPI) with consumer, processing pipeline, REST endpoints: `GET /incidents`, `GET /incidents/{id}`, `POST /incidents/{id}/request_playbook`.  
- Basic Feature Store (Redis-backed) for baselines.  
- `llm-advisor` wrapper that accepts incident JSON and returns playbook JSON (simulated model allowed).  
- `soar-adapter` with `POST /approve/{incident_id}` to execute playbook (simulated).  
- Unit tests for scoring logic and integration tests that simulate alerts -> incident generation -> playbook request -> approval -> execution (dry-run).

---
# Repo layout suggestion (single repo)
```
/repo-root
  /infra           # docker-compose, k8s manifests, helm values
  /vector          # vector config profiles
  /wazuh           # local wazuh config & rules
  /mock-generator  # log generator service
  /alert-api       # lightweight FastAPI app
  /ai-intel        # core AI microservice
  /llm-advisor     # LLM wrapper service (can be simulated)
  /soar-adapter    # approval & execution service (simulate safe actions)
  /docs
  README.md
  docker-compose.yml
```

---
# Run & test quick-start (developer flow)
1. `git clone <repo>`
2. `cd infra && docker-compose up --build` (starts Vector, Wazuh, OpenSearch, RabbitMQ, mock generator, alert-api)
3. Run vector with provided `vector.toml` (already included)
4. Generate test scenario: `curl http://mock-generator:8000/emit?scenario=failed-logins-burst`
5. Verify alert in OpenSearch: `GET http://localhost:9200/alerts_index/_search?q=*`
6. Start AI microservice: `docker-compose up ai-intel llm-advisor soar-adapter` (Phase 2)
7. Validate incident generation and playbook flow through `alert-api`/`ai-intel` endpoints

---
# Observability & validation
- Track metrics: ingestion rate, normalization latency, Wazuh alert count, RabbitMQ queue depth, AI processing latency, incident generation rate.  
- Use Prometheus + Grafana or simple /metrics endpoints and Prometheus node exporter.  
- Capture sample datasets (CSV/JSON) for unit testing.  
- Provide a `test-scenarios/` folder with scripts to simulate credential stuffing, lateral move attempt, and exfiltration pattern.

---
# Security & safety checklist for prototype
- Do not enable external internet access for LLM in prototype.
- Use CPU-only small models if GPU unavailable; fallback to simulated response generator.
- Secrets: `.env` for dev, Vault for staging/prod.
- Simulated actions for SOAR until manual review and approvals are established.
- Ensure audit trail for every automated action (who/what/when/reason).

---
# Acceptance criteria (phase-by-phase)
**Phase 1 Done:** Vector normalizes sample logs, Wazuh rules generate alerts, OpenSearch stores alerts and `alert-api` returns alerts. Demo script runs a failed-login burst and shows alert flow end-to-end.
**Phase 2 Done:** AI consumes alerts, generates an Incident Object stored in `incidents_index`, `llm-advisor` returns a playbook, `soar-adapter` performs a simulated approved action. End-to-end scenario demonstrated via provided test scripts.

---
# Notes to the downstream AI agent
- Implement Phase 1 fully and run acceptance tests before enabling Phase 2.
- Keep Phase 2 AI models interpretable (IsolationForest / simple ensembles) for prototype explainability.
- Maintain strict input-output schemas; document JSON schemas in `/docs/schemas`.
- Provide unit tests and a small dataset for deterministic CI results.
