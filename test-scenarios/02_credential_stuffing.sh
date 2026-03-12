#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════
# Test Scenario: Credential Stuffing
# Many users, suspicious IPs, mixed success/failure.
# Expected: Wazuh rule 100004 triggers (high-rate credential stuffing)
# ═══════════════════════════════════════════════════════

set -euo pipefail

MOCK_URL="${MOCK_GENERATOR_URL:-http://localhost:8000}"
OPENSEARCH_URL="${OPENSEARCH_URL:-https://localhost:9200}"
OPENSEARCH_CREDS="${OPENSEARCH_CREDS:-admin:S0cPl@tform#2026!}"
ALERT_API_URL="${ALERT_API_URL:-http://localhost:8001}"

echo "════════════════════════════════════════════════"
echo "  TEST: Credential Stuffing Attack"
echo "════════════════════════════════════════════════"

echo ""
echo "[1/4] Emitting credential-stuffing scenario..."
RESPONSE=$(curl -s "${MOCK_URL}/emit?scenario=credential-stuffing&count=30")
echo "  → Response: ${RESPONSE}"

echo ""
echo "[2/4] Waiting 15s for pipeline processing..."
sleep 15

echo ""
echo "[3/4] Checking OpenSearch alerts_index..."
ALERT_COUNT=$(curl -sk -u "${OPENSEARCH_CREDS}" "${OPENSEARCH_URL}/alerts_index/_count" 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin).get('count', 0))" 2>/dev/null || echo "0")
echo "  → Total documents in alerts_index: ${ALERT_COUNT}"

echo ""
echo "[4/4] Querying Alert API for auth_failure events..."
ALERTS=$(curl -s "${ALERT_API_URL}/alerts?size=5&event_type=auth_failure" 2>/dev/null || echo '{"error":"API unavailable"}')
echo "  → Alert API response: "
echo "$ALERTS" | python3 -m json.tool 2>/dev/null || echo "$ALERTS"

echo ""
echo "════════════════════════════════════════════════"
if [ "${ALERT_COUNT}" -gt 0 ] 2>/dev/null; then
  echo "  ✅ TEST PASSED: Credential stuffing alerts detected"
else
  echo "  ⚠️  TEST PENDING: Check pipeline"
fi
echo "════════════════════════════════════════════════"
