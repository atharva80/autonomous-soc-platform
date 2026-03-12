#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════
# TEST 2: HTTP API Push → Vector → OpenSearch + Wazuh
# Simulates: Application services pushing logs via HTTP
# Target: Vector HTTP source (port 8686)
# ════════════════════════════════════════════════════════════════
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}  TEST 2: HTTP API Push → Vector (port 8686) → OpenSearch + Wazuh${NC}"
echo -e "${CYAN}  Collection Method: http_api${NC}"
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"

VECTOR_URL="http://localhost:8686"
COUNT=0

send_http() {
    local payload="$1"
    curl -s -X POST "$VECTOR_URL" \
        -H "Content-Type: application/json" \
        -d "$payload" > /dev/null 2>&1
    COUNT=$((COUNT + 1))
}

echo ""
echo -e "${YELLOW}[1/5] Credential stuffing attack simulation...${NC}"
STUFFING_IP="45.33.32.156"
for i in $(seq 1 12); do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    USER="user_$(printf '%04d' $((RANDOM % 9999)))"
    send_http "{\"timestamp\":\"$TS\",\"event_type\":\"auth_failure\",\"user\":\"$USER\",\"source_ip\":\"$STUFFING_IP\",\"service\":\"web-banking\",\"host\":\"bank-web-01\",\"details\":{\"reason\":\"credential_stuffing\",\"attempt\":$i,\"user_agent\":\"Mozilla/5.0 (Bot)\",\"geo_country\":\"RU\"},\"collection_method\":\"http_api\"}"
    echo -e "  ${GREEN}✓${NC} Credential stuff #$i: user=$USER from $STUFFING_IP"
    sleep 0.15
done

echo ""
echo -e "${YELLOW}[2/5] Lateral movement simulation...${NC}"
LATERAL_HOSTS=("db-server-01" "file-server-02" "mail-server-01" "backup-server-01" "dc-server-01")
for host in "${LATERAL_HOSTS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    send_http "{\"timestamp\":\"$TS\",\"event_type\":\"auth_success\",\"user\":\"compromised_svc_acct\",\"source_ip\":\"10.0.5.200\",\"service\":\"rdp\",\"host\":\"$host\",\"details\":{\"protocol\":\"RDP\",\"session_id\":\"SES-$(printf '%06d' $((RANDOM % 999999)))\",\"lateral_indicator\":true},\"collection_method\":\"http_api\"}"
    echo -e "  ${GREEN}✓${NC} Lateral move → $host (user=compromised_svc_acct)"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[3/5] Data exfiltration simulation...${NC}"
EXFIL_SIZES=(1048576 5242880 52428800 104857600 524288000)
EXFIL_LABELS=("1MB" "5MB" "50MB" "100MB" "500MB")
for idx in "${!EXFIL_SIZES[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    send_http "{\"timestamp\":\"$TS\",\"event_type\":\"admin_action\",\"user\":\"data_analyst_03\",\"source_ip\":\"10.0.10.55\",\"service\":\"data-warehouse\",\"host\":\"dwh-server-01\",\"details\":{\"admin_action_type\":\"export_data\",\"bytes_transferred\":${EXFIL_SIZES[$idx]},\"destination\":\"external-sftp.suspicious.com\",\"file_count\":$((idx + 1)),\"label\":\"${EXFIL_LABELS[$idx]}\"},\"collection_method\":\"http_api\"}"
    echo -e "  ${GREEN}✓${NC} Data export: ${EXFIL_LABELS[$idx]} → external SFTP"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[4/5] Successful login after brute force...${NC}"
TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
send_http "{\"timestamp\":\"$TS\",\"event_type\":\"auth_success\",\"user\":\"admin\",\"source_ip\":\"$STUFFING_IP\",\"service\":\"web-banking\",\"host\":\"bank-web-01\",\"details\":{\"after_failures\":12,\"session_id\":\"SES-COMPROMISED-001\"},\"collection_method\":\"http_api\"}"
echo -e "  ${GREEN}✓${NC} Successful login from brute force IP $STUFFING_IP"

echo ""
echo -e "${YELLOW}[5/5] High-value wire transfers...${NC}"
WIRE_AMOUNTS=(999999 2500000 5000000)
DESTINATIONS=("cayman-islands-bank" "swiss-offshore-001" "panama-trust-xyz")
for idx in "${!WIRE_AMOUNTS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    send_http "{\"timestamp\":\"$TS\",\"event_type\":\"transaction\",\"user\":\"treasury_mgr\",\"source_ip\":\"10.0.20.5\",\"service\":\"swift-gateway\",\"host\":\"bank-swift-01\",\"details\":{\"amount\":${WIRE_AMOUNTS[$idx]},\"currency\":\"USD\",\"type\":\"international_wire\",\"suspicious\":true,\"destination\":\"${DESTINATIONS[$idx]}\",\"swift_code\":\"ABCD${idx}XXX\"},\"collection_method\":\"http_api\"}"
    echo -e "  ${GREEN}✓${NC} Wire transfer: \$${WIRE_AMOUNTS[$idx]} → ${DESTINATIONS[$idx]}"
    sleep 0.2
done

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  TEST 2 COMPLETE: Sent $COUNT events via HTTP → Vector${NC}"
echo -e "${GREEN}  Events routed to: OpenSearch (soc-logs + alerts_index) + Wazuh (syslog)${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
