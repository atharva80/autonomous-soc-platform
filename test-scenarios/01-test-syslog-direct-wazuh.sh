#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════
# TEST 1: Direct Syslog to Wazuh (Method 2 — Syslog Forwarding)
# Simulates: Firewall, IDS/IPS, Network devices sending syslog
# Target: Wazuh Manager port 514/UDP
# ════════════════════════════════════════════════════════════════
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}  TEST 1: Direct Syslog → Wazuh Manager (port 514/UDP)${NC}"
echo -e "${CYAN}  Collection Method: syslog_forwarding${NC}"
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"

TS=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")
SRC_IPS=("10.0.1.50" "10.0.1.51" "192.168.100.200" "172.16.5.99")
USERS=("john.doe" "admin" "sarah.chen" "root" "mike.ops")
TARGET_HOST="localhost"
TARGET_PORT="514"

send_syslog() {
    local msg="$1"
    echo -n "$msg" | nc -u -w1 "$TARGET_HOST" "$TARGET_PORT" 2>/dev/null || true
}

echo ""
echo -e "${YELLOW}[1/5] Sending authentication failures (triggers rule 100001)...${NC}"
for i in $(seq 1 8); do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    USER=${USERS[$((RANDOM % ${#USERS[@]}))]}
    IP=${SRC_IPS[$((RANDOM % ${#SRC_IPS[@]}))]}
    MSG="{\"timestamp\":\"$TS\",\"event_type\":\"auth_failure\",\"user\":\"$USER\",\"source_ip\":\"$IP\",\"service\":\"core-banking\",\"host\":\"bank-auth-01\",\"details\":{\"reason\":\"invalid_password\",\"attempt\":$i},\"collection_method\":\"syslog_direct\"}"
    send_syslog "$MSG"
    echo -e "  ${GREEN}✓${NC} Auth failure #$i: user=$USER ip=$IP"
    sleep 0.3
done

echo ""
echo -e "${YELLOW}[2/5] Sending brute force burst from SAME IP (triggers rule 100002)...${NC}"
BRUTE_IP="10.99.88.77"
for i in $(seq 1 10); do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    MSG="{\"timestamp\":\"$TS\",\"event_type\":\"auth_failure\",\"user\":\"admin\",\"source_ip\":\"$BRUTE_IP\",\"service\":\"core-banking\",\"host\":\"bank-auth-01\",\"details\":{\"reason\":\"invalid_password\",\"attempt\":$i,\"protocol\":\"ssh\"},\"collection_method\":\"syslog_direct\"}"
    send_syslog "$MSG"
    echo -e "  ${GREEN}✓${NC} Brute force attempt #$i from $BRUTE_IP"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[3/5] Sending admin actions (triggers rules 100010-100014)...${NC}"
ADMIN_ACTIONS=("disable_mfa" "grant_admin_role" "purge_logs" "export_data" "change_password")
for action in "${ADMIN_ACTIONS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    MSG="{\"timestamp\":\"$TS\",\"event_type\":\"admin_action\",\"user\":\"rogue_admin\",\"source_ip\":\"192.168.1.100\",\"service\":\"admin-portal\",\"host\":\"bank-admin-01\",\"details\":{\"admin_action_type\":\"$action\",\"target_user\":\"finance_user\",\"reason\":\"maintenance\"},\"collection_method\":\"syslog_direct\"}"
    send_syslog "$MSG"
    echo -e "  ${GREEN}✓${NC} Admin action: $action"
    sleep 0.3
done

echo ""
echo -e "${YELLOW}[4/5] Sending suspicious transactions (triggers rules 100020-100021)...${NC}"
AMOUNTS=(500 1500 75000 150000 500000)
for amt in "${AMOUNTS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    SUSPICIOUS="false"
    if [ "$amt" -gt 50000 ]; then SUSPICIOUS="true"; fi
    MSG="{\"timestamp\":\"$TS\",\"event_type\":\"transaction\",\"user\":\"customer_001\",\"source_ip\":\"203.0.113.50\",\"service\":\"payment-gateway\",\"host\":\"bank-txn-01\",\"details\":{\"amount\":$amt,\"currency\":\"USD\",\"type\":\"wire_transfer\",\"suspicious\":$SUSPICIOUS,\"destination\":\"offshore-bank-xyz\"},\"collection_method\":\"syslog_direct\"}"
    send_syslog "$MSG"
    echo -e "  ${GREEN}✓${NC} Transaction: \$$amt (suspicious=$SUSPICIOUS)"
    sleep 0.3
done

echo ""
echo -e "${YELLOW}[5/5] Sending API abuse events (triggers rules 100030-100032)...${NC}"
STATUS_CODES=(200 401 403 500 200 401)
for code in "${STATUS_CODES[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    MSG="{\"timestamp\":\"$TS\",\"event_type\":\"api_call\",\"user\":\"api_user\",\"source_ip\":\"198.51.100.10\",\"service\":\"api-gateway\",\"host\":\"bank-api-01\",\"details\":{\"endpoint\":\"/api/v1/accounts\",\"method\":\"GET\",\"status_code\":\"$code\",\"response_time_ms\":$((RANDOM % 500 + 10))},\"collection_method\":\"syslog_direct\"}"
    send_syslog "$MSG"
    echo -e "  ${GREEN}✓${NC} API call: status=$code"
    sleep 0.2
done

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  TEST 1 COMPLETE: Sent ~30 events via direct syslog to Wazuh${NC}"
echo -e "${GREEN}  Expected rules to fire: 100001,100002,100010-100014,100020-100021,100030-100032${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
