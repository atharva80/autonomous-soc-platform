"""
Alert API — FastAPI service to query alerts_index (and incidents_index later) from OpenSearch.
Endpoints: GET /alerts, GET /alerts/{id}, GET /health
"""

import os
from datetime import datetime, timezone
from typing import Optional

from fastapi import FastAPI, Query, HTTPException
from fastapi.responses import JSONResponse
from opensearchpy import OpenSearch
from pydantic import BaseModel
from loguru import logger
from dotenv import load_dotenv

load_dotenv()

import sys
logger.remove()
logger.add(sys.stderr, level="INFO", format="<green>{time:HH:mm:ss}</green> | <level>{level:<7}</level> | <cyan>alert-api</cyan> | {message}")

app = FastAPI(title="SOC Alert API", version="1.0.0")

# ── OpenSearch Client ───────────────────────────────────
OPENSEARCH_HOST = os.getenv("OPENSEARCH_HOST", "opensearch")
OPENSEARCH_PORT = int(os.getenv("OPENSEARCH_PORT", "9200"))
OPENSEARCH_USER = os.getenv("OPENSEARCH_USER", "admin")
OPENSEARCH_PASSWORD = os.getenv("OPENSEARCH_PASSWORD", "S0cPl@tform#2026!")
ALERTS_INDEX = os.getenv("OPENSEARCH_ALERTS_INDEX", "alerts_index")
INCIDENTS_INDEX = os.getenv("OPENSEARCH_INCIDENTS_INDEX", "incidents_index")

logger.info("═" * 50)
logger.info("🔍 SOC Alert API starting")
logger.info(f"   OpenSearch:  {OPENSEARCH_HOST}:{OPENSEARCH_PORT}")
logger.info(f"   Alerts idx:  {ALERTS_INDEX}")
logger.info("═" * 50)

os_client: Optional[OpenSearch] = None


def get_os_client() -> OpenSearch:
    global os_client
    if os_client is None:
        os_client = OpenSearch(
            hosts=[{"host": OPENSEARCH_HOST, "port": OPENSEARCH_PORT}],
            http_auth=(OPENSEARCH_USER, OPENSEARCH_PASSWORD),
            use_ssl=True,
            verify_certs=False,
            ssl_show_warn=False,
            timeout=30,
        )
    return os_client


def ensure_index_exists(client: OpenSearch, index_name: str):
    """Create index if it doesn't exist, with appropriate mappings."""
    if not client.indices.exists(index=index_name):
        body = {
            "settings": {
                "number_of_shards": 1,
                "number_of_replicas": 0,
            },
            "mappings": {
                "properties": {
                    "timestamp": {"type": "date"},
                    "host": {"type": "keyword"},
                    "service": {"type": "keyword"},
                    "user": {"type": "keyword"},
                    "source_ip": {"type": "ip"},
                    "event.type": {"type": "keyword"},
                    "event.id": {"type": "keyword"},
                    "message": {"type": "text"},
                    "rule.id": {"type": "keyword"},
                    "rule.description": {"type": "text"},
                    "rule.level": {"type": "integer"},
                    "mitre_tags": {"type": "keyword"},
                    "metadata.asset_id": {"type": "keyword"},
                }
            }
        }
        client.indices.create(index=index_name, body=body)
        logger.info(f"Created index: {index_name}")


@app.on_event("startup")
async def startup():
    """Initialize OpenSearch connection and ensure indices exist."""
    try:
        client = get_os_client()
        info = client.info()
        logger.info(f"✅ Connected to OpenSearch: {info.get('version', {}).get('number', 'unknown')}")
        ensure_index_exists(client, ALERTS_INDEX)
        ensure_index_exists(client, INCIDENTS_INDEX)
    except Exception as e:
        logger.error(f"❌ Failed to connect to OpenSearch on startup: {e}")
        logger.warning("Alert API will retry on first request")


# ── Request logging middleware ────────────────────────────
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request
import time as _time

class LoggingMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        start = _time.time()
        response = await call_next(request)
        elapsed = (_time.time() - start) * 1000
        logger.info(f"📋 {request.method} {request.url.path} → {response.status_code} ({elapsed:.0f}ms)")
        return response

app.add_middleware(LoggingMiddleware)


# ── Health ───────────────────────────────────────────────

@app.get("/health")
def health():
    """Health check endpoint."""
    try:
        client = get_os_client()
        cluster = client.cluster.health()
        return {
            "status": "healthy",
            "service": "alert-api",
            "opensearch": {
                "cluster_name": cluster.get("cluster_name"),
                "status": cluster.get("status"),
                "number_of_nodes": cluster.get("number_of_nodes"),
            },
            "timestamp": datetime.now(timezone.utc).isoformat(),
        }
    except Exception as e:
        return JSONResponse(status_code=503, content={
            "status": "unhealthy",
            "service": "alert-api",
            "error": str(e),
            "timestamp": datetime.now(timezone.utc).isoformat(),
        })


# ── Alerts ───────────────────────────────────────────────

@app.get("/alerts")
def get_alerts(
    size: int = Query(default=50, ge=1, le=1000, description="Number of alerts to return"),
    from_: int = Query(default=0, ge=0, alias="from", description="Offset for pagination"),
    user: Optional[str] = Query(default=None, description="Filter by user"),
    event_type: Optional[str] = Query(default=None, description="Filter by event type"),
    source_ip: Optional[str] = Query(default=None, description="Filter by source IP"),
    min_level: Optional[int] = Query(default=None, ge=0, le=15, description="Minimum rule level"),
    q: Optional[str] = Query(default=None, description="Full-text search query"),
    sort: str = Query(default="timestamp:desc", description="Sort field:order"),
):
    """Query alerts from OpenSearch alerts_index."""
    try:
        client = get_os_client()
        ensure_index_exists(client, ALERTS_INDEX)

        # Build query
        must_clauses = []
        if user:
            must_clauses.append({"term": {"user": user}})
        if event_type:
            must_clauses.append({"term": {"event.type": event_type}})
        if source_ip:
            must_clauses.append({"term": {"source_ip": source_ip}})
        if min_level is not None:
            must_clauses.append({"range": {"rule.level": {"gte": min_level}}})
        if q:
            must_clauses.append({"query_string": {"query": q}})

        body = {
            "query": {
                "bool": {
                    "must": must_clauses if must_clauses else [{"match_all": {}}]
                }
            },
            "size": size,
            "from": from_,
        }

        # Sorting
        sort_field, sort_order = sort.split(":") if ":" in sort else (sort, "desc")
        body["sort"] = [{sort_field: {"order": sort_order}}]

        result = client.search(index=ALERTS_INDEX, body=body)
        hits = result.get("hits", {})
        total = hits.get("total", {}).get("value", 0)
        alerts = []
        for hit in hits.get("hits", []):
            alert = hit.get("_source", {})
            alert["_id"] = hit.get("_id")
            alert["_score"] = hit.get("_score")
            alerts.append(alert)

        return {
            "total": total,
            "count": len(alerts),
            "from": from_,
            "alerts": alerts,
        }

    except Exception as e:
        logger.error(f"Error querying alerts: {e}")
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/alerts/{alert_id}")
def get_alert_by_id(alert_id: str):
    """Get a specific alert by its OpenSearch document ID."""
    try:
        client = get_os_client()
        ensure_index_exists(client, ALERTS_INDEX)

        result = client.get(index=ALERTS_INDEX, id=alert_id)
        alert = result.get("_source", {})
        alert["_id"] = result.get("_id")
        return alert

    except Exception as e:
        if "NotFoundError" in type(e).__name__ or "404" in str(e):
            raise HTTPException(status_code=404, detail=f"Alert {alert_id} not found")
        logger.error(f"Error fetching alert {alert_id}: {e}")
        raise HTTPException(status_code=500, detail=str(e))


# ── Stats ────────────────────────────────────────────────

@app.get("/alerts/stats/summary")
def alert_stats():
    """Get summary statistics for alerts."""
    try:
        client = get_os_client()
        ensure_index_exists(client, ALERTS_INDEX)

        body = {
            "size": 0,
            "aggs": {
                "by_event_type": {"terms": {"field": "event.type", "size": 20}},
                "by_user": {"terms": {"field": "user", "size": 20}},
                "by_source_ip": {"terms": {"field": "source_ip", "size": 20}},
                "by_host": {"terms": {"field": "host", "size": 20}},
                "by_rule_level": {"histogram": {"field": "rule.level", "interval": 1}},
                "alerts_over_time": {
                    "date_histogram": {"field": "timestamp", "calendar_interval": "1h"}
                },
            }
        }
        result = client.search(index=ALERTS_INDEX, body=body)
        total = result.get("hits", {}).get("total", {}).get("value", 0)
        aggs = result.get("aggregations", {})

        return {
            "total_alerts": total,
            "by_event_type": aggs.get("by_event_type", {}).get("buckets", []),
            "by_user": aggs.get("by_user", {}).get("buckets", []),
            "by_source_ip": aggs.get("by_source_ip", {}).get("buckets", []),
            "by_host": aggs.get("by_host", {}).get("buckets", []),
            "by_rule_level": aggs.get("by_rule_level", {}).get("buckets", []),
            "alerts_over_time": aggs.get("alerts_over_time", {}).get("buckets", []),
        }

    except Exception as e:
        logger.error(f"Error fetching stats: {e}")
        raise HTTPException(status_code=500, detail=str(e))


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=int(os.getenv("ALERT_API_PORT", "8001")))
