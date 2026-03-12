"""
Mock Bank Log Generator
Generates realistic banking log events: auth, transaction, API, admin actions.
Sends logs to Vector via HTTP and writes to shared log file.
"""

import os
import json
import time
import random
import uuid
from datetime import datetime, timezone
from typing import Optional

from fastapi import FastAPI, Query
from fastapi.responses import JSONResponse
from pydantic import BaseModel
from faker import Faker
from loguru import logger
import requests

app = FastAPI(title="Mock Bank Log Generator", version="1.0.0")
fake = Faker()

# ── Config ──────────────────────────────────────────────
VECTOR_HTTP_URL = os.getenv("VECTOR_HTTP_URL", "http://vector:8686")
LOG_FILE_PATH = os.getenv("LOG_FILE_PATH", "/var/log/mock-bank/events.log")
GENERATOR_PORT = int(os.getenv("MOCK_GENERATOR_PORT", "8000"))

# ── Logging setup ───────────────────────────────────────
import sys
logger.remove()
logger.add(sys.stderr, level="INFO", format="<green>{time:HH:mm:ss}</green> | <level>{level:<7}</level> | <cyan>mock-gen</cyan> | {message}")

# Ensure log directory exists
os.makedirs(os.path.dirname(LOG_FILE_PATH), exist_ok=True)

logger.info("═" * 50)
logger.info("🏦 Mock Bank Log Generator starting")
logger.info(f"   Vector URL:  {VECTOR_HTTP_URL}")
logger.info(f"   Log file:    {LOG_FILE_PATH}")
logger.info(f"   Port:        {GENERATOR_PORT}")
logger.info("═" * 50)

# ── Realistic data pools ────────────────────────────────
USERS = [f"user{i}@bankdemo.com" for i in range(1, 21)]
ADMIN_USERS = ["admin@bankdemo.com", "superadmin@bankdemo.com", "ops-admin@bankdemo.com"]
HOSTS = [f"srv-app-{i:02d}" for i in range(1, 6)] + [f"srv-db-{i:02d}" for i in range(1, 3)]
SOURCE_IPS = [fake.ipv4_public() for _ in range(30)]
SUSPICIOUS_IPS = ["185.220.101.1", "45.155.205.233", "194.26.29.100", "23.129.64.210"]
ASSET_IDS = [f"ASSET-{i:04d}" for i in range(1, 15)]
SERVICES = ["auth-service", "transaction-engine", "api-gateway", "admin-console", "core-banking"]
ACCOUNT_IDS = [f"ACCT-{random.randint(100000, 999999)}" for _ in range(50)]

MITRE_TAGS = {
    "auth_failure": ["T1110", "T1078"],        # Brute Force, Valid Accounts
    "auth_success": ["T1078"],                  # Valid Accounts
    "transaction": ["T1557"],                   # Adversary-in-the-Middle (if suspicious)
    "api_call": ["T1106"],                      # Native API
    "admin_action": ["T1098", "T1136"],         # Account Manipulation, Create Account
    "data_access": ["T1530"],                   # Data from Cloud Storage Object
}


def _base_event(event_type: str, service: str, user: str = None, host: str = None) -> dict:
    """Generate base event structure with standard schema fields."""
    return {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "host": host or random.choice(HOSTS),
        "service": service,
        "user": user or random.choice(USERS),
        "source_ip": random.choice(SOURCE_IPS),
        "event": {
            "type": event_type,
            "id": str(uuid.uuid4()),
        },
        "metadata": {
            "asset_id": random.choice(ASSET_IDS),
            "environment": "production",
            "generator": "mock-bank",
        },
        "mitre_tags": MITRE_TAGS.get(event_type, []),
    }


def generate_auth_failure(user: str = None, source_ip: str = None) -> dict:
    event = _base_event("auth_failure", "auth-service", user=user)
    if source_ip:
        event["source_ip"] = source_ip
    event["message"] = f"Authentication failed for user {event['user']} from {event['source_ip']}"
    event["details"] = {
        "reason": random.choice(["invalid_password", "account_locked", "expired_token", "mfa_failed"]),
        "attempt_number": random.randint(1, 20),
    }
    return event


def generate_auth_success(user: str = None) -> dict:
    event = _base_event("auth_success", "auth-service", user=user)
    event["message"] = f"User {event['user']} authenticated successfully from {event['source_ip']}"
    event["details"] = {
        "mfa_used": random.choice([True, False]),
        "session_id": str(uuid.uuid4()),
    }
    return event


def generate_transaction() -> dict:
    event = _base_event("transaction", "transaction-engine")
    amount = round(random.uniform(10, 500000), 2)
    event["message"] = f"Transaction of ${amount} by {event['user']}"
    event["details"] = {
        "amount": amount,
        "currency": "USD",
        "from_account": random.choice(ACCOUNT_IDS),
        "to_account": random.choice(ACCOUNT_IDS),
        "transaction_type": random.choice(["transfer", "withdrawal", "deposit", "payment"]),
        "suspicious": amount > 100000,
    }
    return event


def generate_api_call() -> dict:
    event = _base_event("api_call", "api-gateway")
    endpoint = random.choice([
        "/api/v1/accounts", "/api/v1/transfers", "/api/v1/users",
        "/api/v1/admin/config", "/api/v1/reports", "/api/v1/audit"
    ])
    method = random.choice(["GET", "POST", "PUT", "DELETE"])
    status = random.choices([200, 201, 400, 401, 403, 404, 500], weights=[50, 10, 10, 8, 5, 10, 7])[0]
    event["message"] = f"{method} {endpoint} -> {status} by {event['user']}"
    event["details"] = {
        "method": method,
        "endpoint": endpoint,
        "status_code": status,
        "response_time_ms": random.randint(5, 3000),
    }
    return event


def generate_admin_action() -> dict:
    user = random.choice(ADMIN_USERS)
    event = _base_event("admin_action", "admin-console", user=user)
    action = random.choice([
        "create_user", "delete_user", "modify_permissions",
        "change_config", "export_data", "disable_mfa",
        "reset_password", "grant_admin_role", "purge_logs"
    ])
    target = random.choice(USERS)
    event["message"] = f"Admin {user} performed '{action}' on {target}"
    event["details"] = {
        "admin_action_type": action,
        "target_user": target,
        "target_asset": random.choice(ASSET_IDS),
        "suspicious": action in ["disable_mfa", "grant_admin_role", "purge_logs", "export_data"],
    }
    return event


GENERATORS = {
    "auth_failure": generate_auth_failure,
    "auth_success": generate_auth_success,
    "transaction": generate_transaction,
    "api_call": generate_api_call,
    "admin_action": generate_admin_action,
}


def _send_to_vector(events: list[dict]):
    """Send events to Vector HTTP source."""
    ok, fail = 0, 0
    for event in events:
        try:
            resp = requests.post(VECTOR_HTTP_URL, json=event, timeout=2)
            if resp.status_code < 300:
                ok += 1
            else:
                fail += 1
                logger.warning(f"Vector returned {resp.status_code}: {resp.text[:100]}")
        except Exception as e:
            fail += 1
            logger.warning(f"Failed to send to Vector: {e}")
    logger.info(f"📤 Sent {ok}/{ok+fail} events to Vector (failures: {fail})")


def _write_to_file(events: list[dict]):
    """Append events to log file for Vector file source."""
    with open(LOG_FILE_PATH, "a") as f:
        for event in events:
            f.write(json.dumps(event) + "\n")


def _emit_events(events: list[dict]):
    """Send events to both Vector HTTP and file."""
    types = {}
    for e in events:
        t = e.get("event", {}).get("type", "unknown")
        types[t] = types.get(t, 0) + 1
    logger.info(f"📝 Writing {len(events)} events to log file: {dict(types)}")
    _write_to_file(events)
    _send_to_vector(events)
    return events


# ── API Endpoints ──────────────────────────────────────

@app.get("/health")
def health():
    return {"status": "healthy", "service": "mock-generator", "timestamp": datetime.now(timezone.utc).isoformat()}


@app.get("/emit")
def emit_event(
    scenario: str = Query(default="random", description="Scenario: random, failed-logins-burst, suspicious-admin, high-rate-logins, large-transaction, credential-stuffing, lateral-movement, exfiltration"),
    count: int = Query(default=1, ge=1, le=500, description="Number of events"),
):
    """Emit log events based on scenario."""
    events = []

    if scenario == "random":
        for _ in range(count):
            gen_func = random.choice(list(GENERATORS.values()))
            events.append(gen_func())

    elif scenario == "failed-logins-burst":
        # Single user, many failures from same IP — brute force pattern
        target_user = random.choice(USERS)
        attacker_ip = random.choice(SUSPICIOUS_IPS)
        for _ in range(max(count, 15)):
            events.append(generate_auth_failure(user=target_user, source_ip=attacker_ip))
            time.sleep(0.01)  # slight delay for realistic timestamps

    elif scenario == "high-rate-logins":
        # Many different users, same IP — credential stuffing
        attacker_ip = random.choice(SUSPICIOUS_IPS)
        for _ in range(max(count, 20)):
            user = random.choice(USERS)
            events.append(generate_auth_failure(user=user, source_ip=attacker_ip))

    elif scenario == "credential-stuffing":
        # Many users, multiple IPs, mixed success/failure
        for _ in range(max(count, 30)):
            user = random.choice(USERS)
            ip = random.choice(SUSPICIOUS_IPS)
            if random.random() < 0.8:
                events.append(generate_auth_failure(user=user, source_ip=ip))
            else:
                events.append(generate_auth_success(user=user))

    elif scenario == "suspicious-admin":
        # Admin performing dangerous actions in rapid succession
        for _ in range(max(count, 10)):
            events.append(generate_admin_action())

    elif scenario == "large-transaction":
        for _ in range(max(count, 5)):
            event = generate_transaction()
            event["details"]["amount"] = round(random.uniform(200000, 5000000), 2)
            event["details"]["suspicious"] = True
            event["message"] = f"Large transaction of ${event['details']['amount']} by {event['user']}"
            events.append(event)

    elif scenario == "lateral-movement":
        # Single user logging in across multiple hosts from suspicious IP
        attacker_user = random.choice(USERS)
        attacker_ip = random.choice(SUSPICIOUS_IPS)
        for host in HOSTS:
            ev = generate_auth_success(user=attacker_user)
            ev["host"] = host
            ev["source_ip"] = attacker_ip
            ev["message"] = f"User {attacker_user} logged in to {host} from {attacker_ip}"
            events.append(ev)
        # Follow up with data access
        for _ in range(5):
            ev = generate_api_call()
            ev["user"] = attacker_user
            ev["source_ip"] = attacker_ip
            ev["details"]["endpoint"] = "/api/v1/reports"
            ev["details"]["method"] = "GET"
            events.append(ev)

    elif scenario == "exfiltration":
        # Large data export by admin + many API calls
        user = random.choice(ADMIN_USERS)
        for _ in range(max(count, 5)):
            ev = generate_admin_action()
            ev["user"] = user
            ev["details"]["admin_action_type"] = "export_data"
            ev["details"]["suspicious"] = True
            events.append(ev)
        for _ in range(20):
            ev = generate_api_call()
            ev["user"] = user
            ev["details"]["endpoint"] = "/api/v1/reports"
            ev["details"]["method"] = "GET"
            ev["details"]["response_time_ms"] = random.randint(1000, 5000)
            events.append(ev)

    else:
        return JSONResponse(status_code=400, content={
            "error": f"Unknown scenario: {scenario}",
            "available": ["random", "failed-logins-burst", "suspicious-admin", "high-rate-logins",
                          "large-transaction", "credential-stuffing", "lateral-movement", "exfiltration"]
        })

    emitted = _emit_events(events)
    return {
        "scenario": scenario,
        "events_emitted": len(emitted),
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }


@app.get("/emit/continuous")
def emit_continuous(
    rate: int = Query(default=5, ge=1, le=100, description="Events per second"),
    duration: int = Query(default=10, ge=1, le=300, description="Duration in seconds"),
):
    """Emit a continuous stream of random events."""
    total = 0
    end_time = time.time() + duration
    while time.time() < end_time:
        events = []
        for _ in range(rate):
            gen_func = random.choice(list(GENERATORS.values()))
            events.append(gen_func())
        _emit_events(events)
        total += len(events)
        time.sleep(1)

    return {
        "total_events": total,
        "rate_per_sec": rate,
        "duration_sec": duration,
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=GENERATOR_PORT)
