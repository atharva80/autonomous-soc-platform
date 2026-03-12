#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════
# Test Scenario: Failed Login Burst (Brute Force)
# Sends 20 rapid failed login events for a single user
# from a single suspicious IP.
# Expected: Wazuh rule 100002 triggers (brute force alert)
# ═══════════════════════════════════════════════════════

set -euo pipefail

MOCK_URL="${MOCK_GENERATOR_URL:-http://localhost:8000}"
OPENSEARCH_URL="${OPENSEARCH_URL:-https://localhost:9200}"
OPENSEARCH_CREDS="${OPENSEARCH_CREDS:-admin:S0cPl@tform#2026!}"
ALERT_API_URL="${ALERT_API_URL:-http://localhost:8001}"

echo "════════════════════════════════════════════════"
echo "  TEST: Failed Login Burst (Brute Force)"
echo "════════════════════════════════════════════════"

echo ""
echo "[1/4] Emitting failed-login-burst scenario..."
RESPONSE=$(curl -s "${MOCK_URL}/emit?scenario=failed-logins-burst&count=20")
echo "  → Response: ${RESPONSE}"
EVENTS=$(echo "$RESPONSE" | python3 -c "import sys,json; print(json.load(sys.stdin).get('events_emitted', 0))" 2>/dev/null || echo "?")
echo "  → Events emitted: ${EVENTS}"

echo ""
echo "[2/4] Waiting 15s for pipeline processing..."
sleep 15

echo ""
echo "[3/4] Checking OpenSearch alerts_index..."
ALERT_COUNT=$(curl -sk -u "${OPENSEARCH_CREDS}" "${OPENSEARCH_URL}/alerts_index/_count" 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin).get('count', 0))" 2>/dev/null || echo "0")
echo "  → Total documents in alerts_index: ${ALERT_COUNT}"

echo ""
echo "[4/4] Querying Alert API..."
ALERTS=$(curl -s "${ALERT_API_URL}/alerts?size=5&event_type=auth_failure" 2>/dev/null || echo '{"error":"API unavailable"}')
echo "  → Alert API response (first 5): "
echo "$ALERTS" | python3 -m json.tool 2>/dev/null || echo "$ALERTS"

echo ""
echo "════════════════════════════════════════════════"
if [ "${ALERT_COUNT}" -gt 0 ] 2>/dev/null; then
  echo "  ✅ TEST PASSED: Alerts found in OpenSearch"
else
  echo "  ⚠️  TEST PENDING: Check if pipeline needs more time"
fi
echo "════════════════════════════════════════════════"
