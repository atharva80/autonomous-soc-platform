#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════
# TEST 6: Wazuh File-Based Collection (Method 3)
# Simulates: Direct log injection into Wazuh-monitored file
# Target: /var/ossec/logs/banking-events.json (Wazuh localfile)
# ════════════════════════════════════════════════════════════════
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}  TEST 6: Direct File → Wazuh logcollector (banking-events.json)${NC}"
echo -e "${CYAN}  Collection Method: wazuh_file_monitoring${NC}"
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"

COUNT=0

write_wazuh_log() {
    local json="$1"
    docker exec soc-wazuh-manager bash -c "echo '$json' >> /var/ossec/logs/banking-events.json" 2>/dev/null
    COUNT=$((COUNT + 1))
}

echo ""
echo -e "${YELLOW}[1/4] Insider threat: sequential privilege escalations...${NC}"
ACTIONS=("grant_admin_role" "disable_mfa" "purge_logs" "export_data" "grant_admin_role")
for action in "${ACTIONS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    write_wazuh_log "{\"timestamp\":\"$TS\",\"event_type\":\"admin_action\",\"user\":\"insider_mole\",\"source_ip\":\"10.0.0.99\",\"service\":\"privilege-mgmt\",\"host\":\"bank-iam-01\",\"details\":{\"admin_action_type\":\"$action\",\"target_user\":\"root_admin\",\"risk_score\":95}}"
    echo -e "  ${GREEN}✓${NC} Insider: $action on root_admin"
    sleep 0.3
done

echo ""
echo -e "${YELLOW}[2/4] After-hours access pattern...${NC}"
for i in $(seq 1 5); do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    write_wazuh_log "{\"timestamp\":\"$TS\",\"event_type\":\"auth_success\",\"user\":\"night_operator\",\"source_ip\":\"203.0.113.$((RANDOM % 255))\",\"service\":\"core-banking\",\"host\":\"bank-core-01\",\"details\":{\"session_type\":\"after_hours\",\"time_anomaly\":true,\"geo_country\":\"unknown\"}}"
    echo -e "  ${GREEN}✓${NC} After-hours login #$i from foreign IP"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[3/4] Failed logins targeting high-value accounts...${NC}"
HV_ACCOUNTS=("cfo_account" "treasury_admin" "swift_operator" "compliance_head" "ceo_account")
ATTACK_IP="10.99.1.1"
for acct in "${HV_ACCOUNTS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    write_wazuh_log "{\"timestamp\":\"$TS\",\"event_type\":\"auth_failure\",\"user\":\"$acct\",\"source_ip\":\"$ATTACK_IP\",\"service\":\"core-banking\",\"host\":\"bank-auth-01\",\"details\":{\"reason\":\"brute_force\",\"account_type\":\"high_value\",\"risk_score\":90}}"
    echo -e "  ${GREEN}✓${NC} Brute force on high-value: $acct from $ATTACK_IP"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[4/4] Suspicious international wire transfers...${NC}"
DESTINATIONS=("sanctioned-country-bank" "shell-company-offshore" "crypto-exchange-unregulated")
AMOUNTS=(10000000 25000000 50000000)
for idx in "${!DESTINATIONS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    write_wazuh_log "{\"timestamp\":\"$TS\",\"event_type\":\"transaction\",\"user\":\"auto_transfer_bot\",\"source_ip\":\"10.0.40.1\",\"service\":\"swift-gateway\",\"host\":\"bank-swift-01\",\"details\":{\"amount\":${AMOUNTS[$idx]},\"currency\":\"USD\",\"type\":\"international_wire\",\"suspicious\":true,\"destination\":\"${DESTINATIONS[$idx]}\",\"aml_flag\":true}}"
    echo -e "  ${GREEN}✓${NC} Wire: \$${AMOUNTS[$idx]} → ${DESTINATIONS[$idx]} (AML flagged)"
    sleep 0.3
done

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  TEST 6 COMPLETE: Wrote $COUNT events to Wazuh monitored file${NC}"
echo -e "${GREEN}  Wazuh logcollector reads → analysisd → rule matching → alerts${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
