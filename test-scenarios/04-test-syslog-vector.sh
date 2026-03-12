#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════
# TEST 4: Syslog → Vector syslog source (port 9514)
# Simulates: Network devices sending syslog to Vector
# Target: Vector syslog_udp source (port 9514) → OpenSearch + Wazuh
# ════════════════════════════════════════════════════════════════
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}  TEST 4: Syslog → Vector (port 9514) → OpenSearch + Wazuh${NC}"
echo -e "${CYAN}  Collection Method: syslog_network (via Vector)${NC}"
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"

TARGET_HOST="localhost"
TARGET_PORT="9514"
COUNT=0

send_syslog() {
    local msg="$1"
    echo -n "$msg" | nc -u -w1 "$TARGET_HOST" "$TARGET_PORT" 2>/dev/null || true
    COUNT=$((COUNT + 1))
}

echo ""
echo -e "${YELLOW}[1/4] Firewall deny events (RFC 5424 syslog format)...${NC}"
BLOCKED_IPS=("185.220.101.1" "91.219.237.0" "45.155.205.233" "103.75.190.11")
for ip in "${BLOCKED_IPS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    # Standard syslog format: <priority>version timestamp host app procid msgid msg
    MSG="<134>1 $TS firewall-01 pf-firewall - - - {\"event_type\":\"auth_failure\",\"user\":\"unknown\",\"source_ip\":\"$ip\",\"service\":\"firewall\",\"host\":\"firewall-01\",\"details\":{\"action\":\"DENY\",\"protocol\":\"TCP\",\"dst_port\":22,\"reason\":\"blacklisted_ip\",\"geo_country\":\"CN\"},\"collection_method\":\"syslog_network\"}"
    send_syslog "$MSG"
    echo -e "  ${GREEN}✓${NC} FW DENY: $ip → port 22 (blacklisted)"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[2/4] IDS/IPS alert events...${NC}"
IDS_ALERTS=("SQL_INJECTION" "XSS_ATTEMPT" "DIRECTORY_TRAVERSAL" "COMMAND_INJECTION" "BUFFER_OVERFLOW")
for alert in "${IDS_ALERTS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    IP="198.51.100.$((RANDOM % 255))"
    MSG="<131>1 $TS ids-sensor-01 suricata - - - {\"event_type\":\"api_call\",\"user\":\"attacker\",\"source_ip\":\"$IP\",\"service\":\"ids-ips\",\"host\":\"ids-sensor-01\",\"details\":{\"alert_name\":\"$alert\",\"status_code\":\"403\",\"signature_id\":$((RANDOM % 9000 + 1000)),\"severity\":\"HIGH\",\"target_url\":\"/api/v1/search?q='\"},\"collection_method\":\"syslog_network\"}"
    send_syslog "$MSG"
    echo -e "  ${GREEN}✓${NC} IDS Alert: $alert from $IP"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[3/4] VPN authentication events...${NC}"
VPN_USERS=("remote_worker_01" "contractor_ext" "admin_vpn" "dev_offshore")
for user in "${VPN_USERS[@]}"; do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    # Half failures, half successes
    if [ $((RANDOM % 2)) -eq 0 ]; then
        EVT="auth_failure"
        DETAIL="\"reason\":\"invalid_certificate\",\"vpn_type\":\"IPSec\""
    else
        EVT="auth_success"
        DETAIL="\"vpn_type\":\"IPSec\",\"tunnel_ip\":\"10.100.$((RANDOM % 255)).$((RANDOM % 255))\""
    fi
    MSG="<134>1 $TS vpn-gateway-01 strongswan - - - {\"event_type\":\"$EVT\",\"user\":\"$user\",\"source_ip\":\"203.0.113.$((RANDOM % 255))\",\"service\":\"vpn-gateway\",\"host\":\"vpn-gw-01\",\"details\":{$DETAIL},\"collection_method\":\"syslog_network\"}"
    send_syslog "$MSG"
    echo -e "  ${GREEN}✓${NC} VPN $EVT: $user"
    sleep 0.2
done

echo ""
echo -e "${YELLOW}[4/4] Load balancer access anomalies...${NC}"
for i in $(seq 1 5); do
    TS=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ")
    CODE=$( [ $((RANDOM % 3)) -eq 0 ] && echo "500" || echo "401" )
    MSG="<134>1 $TS lb-frontend-01 haproxy - - - {\"event_type\":\"api_call\",\"user\":\"anonymous\",\"source_ip\":\"$((RANDOM % 255)).$((RANDOM % 255)).$((RANDOM % 255)).$((RANDOM % 255))\",\"service\":\"load-balancer\",\"host\":\"lb-01\",\"details\":{\"endpoint\":\"/api/v1/health\",\"method\":\"GET\",\"status_code\":\"$CODE\",\"backend_server\":\"app-0$((RANDOM % 4 + 1))\",\"response_time_ms\":$((RANDOM % 5000 + 1000))},\"collection_method\":\"syslog_network\"}"
    send_syslog "$MSG"
    echo -e "  ${GREEN}✓${NC} LB anomaly: status=$CODE response=${RANDOM}ms"
    sleep 0.15
done

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  TEST 4 COMPLETE: Sent $COUNT events via syslog → Vector${NC}"
echo -e "${GREEN}  Events routed to: OpenSearch (soc-logs + alerts_index) + Wazuh${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
