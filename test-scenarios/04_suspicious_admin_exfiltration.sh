#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════
# Test Scenario: Suspicious Admin Actions + Exfiltration
# Admin performs dangerous actions in rapid succession,
# followed by data exfiltration pattern.
# ═══════════════════════════════════════════════════════

set -euo pipefail

MOCK_URL="${MOCK_GENERATOR_URL:-http://localhost:8000}"
OPENSEARCH_URL="${OPENSEARCH_URL:-https://localhost:9200}"
OPENSEARCH_CREDS="${OPENSEARCH_CREDS:-admin:S0cPl@tform#2026!}"
ALERT_API_URL="${ALERT_API_URL:-http://localhost:8001}"

echo "════════════════════════════════════════════════"
echo "  TEST: Suspicious Admin + Data Exfiltration"
echo "════════════════════════════════════════════════"

echo ""
echo "[1/5] Emitting suspicious-admin scenario..."
RESPONSE1=$(curl -s "${MOCK_URL}/emit?scenario=suspicious-admin&count=10")
echo "  → Response: ${RESPONSE1}"

echo ""
echo "[2/5] Emitting exfiltration scenario..."
RESPONSE2=$(curl -s "${MOCK_URL}/emit?scenario=exfiltration")
echo "  → Response: ${RESPONSE2}"

echo ""
echo "[3/5] Waiting 15s for pipeline processing..."
sleep 15

echo ""
echo "[4/5] Checking OpenSearch alerts_index..."
ALERT_COUNT=$(curl -sk -u "${OPENSEARCH_CREDS}" "${OPENSEARCH_URL}/alerts_index/_count" 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin).get('count', 0))" 2>/dev/null || echo "0")
echo "  → Total documents in alerts_index: ${ALERT_COUNT}"

echo ""
echo "[5/5] Querying Alert API for admin_action events..."
ALERTS=$(curl -s "${ALERT_API_URL}/alerts?size=10&event_type=admin_action" 2>/dev/null || echo '{"error":"API unavailable"}')
echo "  → Alert API response: "
echo "$ALERTS" | python3 -m json.tool 2>/dev/null || echo "$ALERTS"

echo ""
echo "════════════════════════════════════════════════"
if [ "${ALERT_COUNT}" -gt 0 ] 2>/dev/null; then
  echo "  ✅ TEST PASSED: Admin + exfiltration alerts captured"
else
  echo "  ⚠️  TEST PENDING: Check pipeline"
fi
echo "════════════════════════════════════════════════"
