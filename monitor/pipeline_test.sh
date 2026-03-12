#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════
# SOC Platform — Pipeline Test & Verify
# Sends events, waits, then shows what happened at each
# stage of the pipeline. Great for "did it work?" checks.
# ═══════════════════════════════════════════════════════

set -uo pipefail

MOCK_URL="http://localhost:8000"
ALERT_API_URL="http://localhost:8001"
OPENSEARCH_URL="https://localhost:9200"
OPENSEARCH_CREDS="admin:S0cPl@tform#2026!"

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

LOGFILE="/home/atharva/HACKOHIRE/monitor/pipeline_test_$(date +%Y%m%d_%H%M%S).log"

log() {
    echo -e "$1" | tee -a "$LOGFILE"
}

log "${BOLD}╔═══════════════════════════════════════════════════════════╗${NC}"
log "${BOLD}║     🧪 SOC Pipeline Verification Test                    ║${NC}"
log "${BOLD}║     $(date '+%Y-%m-%d %H:%M:%S')                                  ║${NC}"
log "${BOLD}╚═══════════════════════════════════════════════════════════╝${NC}"
log ""

# ── Step 1: Check services ──
log "${CYAN}${BOLD}[Step 1/6] Checking service health...${NC}"

check() {
    local name="$1" url="$2" args="${3:-}"
    if curl -sk ${args} --max-time 5 "$url" >/dev/null 2>&1; then
        log "  ${GREEN}✓${NC} ${name}"
        return 0
    else
        log "  ${RED}✗${NC} ${name} — NOT REACHABLE"
        return 1
    fi
}

ALL_OK=true
check "Mock Generator" "${MOCK_URL}/health" || ALL_OK=false
check "Vector HTTP"    "http://localhost:8686" || ALL_OK=false
check "OpenSearch"     "${OPENSEARCH_URL}" "-u ${OPENSEARCH_CREDS}" || ALL_OK=false
check "Alert API"      "${ALERT_API_URL}/health" || ALL_OK=false

if [[ "$ALL_OK" == false ]]; then
    log ""
    log "${RED}Some services are down. Fix them before testing.${NC}"
    log "Run: docker compose ps"
    exit 1
fi

# ── Step 2: Get baseline counts ──
log ""
log "${CYAN}${BOLD}[Step 2/6] Getting baseline counts...${NC}"

BEFORE_COUNT=$(curl -sk -u "${OPENSEARCH_CREDS}" "${OPENSEARCH_URL}/alerts_index/_count" 2>/dev/null \
    | python3 -c "import sys,json; print(json.load(sys.stdin).get('count',0))" 2>/dev/null || echo "0")
log "  alerts_index before: ${BOLD}${BEFORE_COUNT}${NC}"

# ── Step 3: Send test events ──
log ""
log "${CYAN}${BOLD}[Step 3/6] Sending test events via Mock Generator...${NC}"

log "  Sending 10 failed-login events..."
R1=$(curl -s "${MOCK_URL}/emit?scenario=failed-logins-burst&count=10" 2>/dev/null)
E1=$(echo "$R1" | python3 -c "import sys,json; print(json.load(sys.stdin).get('events_emitted',0))" 2>/dev/null || echo "?")
log "  → ${E1} events emitted"

log "  Sending 5 suspicious-admin events..."
R2=$(curl -s "${MOCK_URL}/emit?scenario=suspicious-admin&count=5" 2>/dev/null)
E2=$(echo "$R2" | python3 -c "import sys,json; print(json.load(sys.stdin).get('events_emitted',0))" 2>/dev/null || echo "?")
log "  → ${E2} events emitted"

log "  Sending 5 random events..."
R3=$(curl -s "${MOCK_URL}/emit?scenario=random&count=5" 2>/dev/null)
E3=$(echo "$R3" | python3 -c "import sys,json; print(json.load(sys.stdin).get('events_emitted',0))" 2>/dev/null || echo "?")
log "  → ${E3} events emitted"

TOTAL_SENT=$((${E1:-0} + ${E2:-0} + ${E3:-0}))
log "  ${BOLD}Total events sent: ${TOTAL_SENT}${NC}"

# ── Step 4: Wait for pipeline ──
log ""
log "${CYAN}${BOLD}[Step 4/6] Waiting for pipeline processing (15s)...${NC}"
for i in $(seq 15 -1 1); do
    printf "\r  ⏳ %2d seconds remaining..." "$i"
    sleep 1
done
printf "\r  ✅ Done waiting.              \n"

# ── Step 5: Check what arrived ──
log ""
log "${CYAN}${BOLD}[Step 5/6] Checking what arrived in OpenSearch...${NC}"

AFTER_COUNT=$(curl -sk -u "${OPENSEARCH_CREDS}" "${OPENSEARCH_URL}/alerts_index/_count" 2>/dev/null \
    | python3 -c "import sys,json; print(json.load(sys.stdin).get('count',0))" 2>/dev/null || echo "0")
NEW_DOCS=$((${AFTER_COUNT:-0} - ${BEFORE_COUNT:-0}))

log "  alerts_index after:  ${BOLD}${AFTER_COUNT}${NC}"
log "  New documents:       ${BOLD}${NEW_DOCS}${NC}"

if [[ "$NEW_DOCS" -gt 0 ]]; then
    log "  ${GREEN}✓ Pipeline is working! Events are flowing to OpenSearch.${NC}"
else
    log "  ${YELLOW}⚠ No new documents. Checking Vector logs...${NC}"
    log ""
    docker logs --tail 10 soc-vector 2>&1 | sed 's/^/    /' | tee -a "$LOGFILE"
fi

# ── Step 6: Query Alert API ──
log ""
log "${CYAN}${BOLD}[Step 6/6] Querying Alert API for latest alerts...${NC}"

ALERTS_RESP=$(curl -s "${ALERT_API_URL}/alerts?size=5" 2>/dev/null)
ALERT_TOTAL=$(echo "$ALERTS_RESP" | python3 -c "import sys,json; print(json.load(sys.stdin).get('total',0))" 2>/dev/null || echo "?")
log "  Total alerts via API: ${BOLD}${ALERT_TOTAL}${NC}"

log ""
log "  ${DIM}Latest 3 alerts:${NC}"
echo "$ALERTS_RESP" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    for a in data.get('alerts', [])[:3]:
        ts = a.get('timestamp', '?')
        et = a.get('event_type', a.get('event', {}).get('type', '?'))
        user = a.get('user', '?')
        msg = a.get('message', '?')[:80]
        print(f'    [{ts}] {et} | {user} | {msg}')
except Exception as e:
    print(f'    (parse error: {e})')
" 2>/dev/null | tee -a "$LOGFILE"

# ── Summary ──
log ""
log "${BOLD}════════════════════════════════════════════════${NC}"
if [[ "$NEW_DOCS" -gt 0 ]]; then
    log "${GREEN}${BOLD}  ✅ PIPELINE TEST PASSED${NC}"
    log "  Events sent: ${TOTAL_SENT} | New docs in OpenSearch: ${NEW_DOCS}"
else
    log "${YELLOW}${BOLD}  ⚠️  PIPELINE NEEDS INVESTIGATION${NC}"
    log "  Events were sent but didn't arrive in OpenSearch."
    log "  Check: docker compose logs vector wazuh-manager"
fi
log "${BOLD}════════════════════════════════════════════════${NC}"
log ""
log "${DIM}Full log saved to: ${LOGFILE}${NC}"
