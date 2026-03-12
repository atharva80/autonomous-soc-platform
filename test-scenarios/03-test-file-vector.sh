#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════
# TEST 3: File-Based Log Injection → Vector file source
# Simulates: Application writing logs to shared volume
# Target: /var/log/mock-bank/*.log (Vector file source)
# ════════════════════════════════════════════════════════════════
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}  TEST 3: File-Based Logs → Vector file source → OpenSearch + Wazuh${NC}"
echo -e "${CYAN}  Collection Method: file_app${NC}"
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"

# Write JSON logs directly to the Docker volume that Vector watches
LOG_CMD='cat >> /var/log/mock-bank/banking-events.log'
COUNT=0

write_log() {
    local json="$1"
    docker exec soc-mock-generator bash -c "echo '$json' >> /var/log/mock-bank/banking-events.log" 2>/dev/null
    COUNT=$((COUNT + 1))
}

echo ""
echo -e "${YELLOW}[1/4] Writing authentication failures to log file...${NC}"
for i in $(seq 1 6); do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    IP="10.0.$(( RANDOM % 255 )).$(( RANDOM % 255 ))"
    JSON="{\"timestamp\":\"$TS\",\"event_type\":\"auth_failure\",\"user\":\"file_user_$i\",\"source_ip\":\"$IP\",\"service\":\"mobile-banking\",\"host\":\"bank-mobile-01\",\"details\":{\"reason\":\"expired_token\",\"app_version\":\"3.2.1\",\"device\":\"iOS\"},\"collection_method\":\"file_app\"}"
    write_log "$JSON"
    echo -e "  ${GREEN}✓${NC} Auth failure #$i written to log file"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[2/4] Writing admin privilege escalation events...${NC}"
ESCALATION_ACTIONS=("grant_admin_role" "disable_mfa" "change_password" "unlock_account")
for action in "${ESCALATION_ACTIONS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    JSON="{\"timestamp\":\"$TS\",\"event_type\":\"admin_action\",\"user\":\"insider_threat\",\"source_ip\":\"10.0.0.5\",\"service\":\"iam-service\",\"host\":\"bank-iam-01\",\"details\":{\"admin_action_type\":\"$action\",\"target_user\":\"ceo_account\",\"justification\":\"none_provided\"},\"collection_method\":\"file_app\"}"
    write_log "$JSON"
    echo -e "  ${GREEN}✓${NC} Admin escalation: $action → ceo_account"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[3/4] Writing suspicious transaction batch...${NC}"
for i in $(seq 1 5); do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    AMT=$(( (RANDOM % 900 + 100) * 1000 ))
    JSON="{\"timestamp\":\"$TS\",\"event_type\":\"transaction\",\"user\":\"batch_processor\",\"source_ip\":\"10.0.30.10\",\"service\":\"batch-payments\",\"host\":\"bank-batch-01\",\"details\":{\"amount\":$AMT,\"currency\":\"EUR\",\"type\":\"batch_payment\",\"suspicious\":true,\"recipient_count\":$((RANDOM % 50 + 5)),\"destination\":\"multi-recipient-batch\"},\"collection_method\":\"file_app\"}"
    write_log "$JSON"
    echo -e "  ${GREEN}✓${NC} Batch transaction: €$AMT to $((RANDOM % 50 + 5)) recipients"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[4/4] Writing API abuse from compromised service account...${NC}"
for code in 401 403 500 401 403 500; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    JSON="{\"timestamp\":\"$TS\",\"event_type\":\"api_call\",\"user\":\"svc_compromised\",\"source_ip\":\"10.0.50.200\",\"service\":\"internal-api\",\"host\":\"bank-internal-01\",\"details\":{\"endpoint\":\"/api/internal/admin/users\",\"method\":\"DELETE\",\"status_code\":\"$code\",\"response_time_ms\":$((RANDOM % 1000 + 100))},\"collection_method\":\"file_app\"}"
    write_log "$JSON"
    echo -e "  ${GREEN}✓${NC} API call: DELETE /admin/users → $code"
    sleep 0.15
done

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  TEST 3 COMPLETE: Wrote $COUNT events to log file${NC}"
echo -e "${GREEN}  Vector file source picks up → OpenSearch + Wazuh${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
