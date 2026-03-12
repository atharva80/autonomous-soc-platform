#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════
# SOC Platform — Live Status Dashboard
# Shows real-time status of all services, event counts,
# alert counts, and pipeline health at a glance.
# Usage: bash monitor/dashboard.sh          (one-shot)
#        bash monitor/dashboard.sh --watch   (auto-refresh every 5s)
# ═══════════════════════════════════════════════════════

set -uo pipefail

OPENSEARCH_URL="https://localhost:9200"
OPENSEARCH_CREDS="admin:S0cPl@tform#2026!"
ALERT_API_URL="http://localhost:8001"
MOCK_URL="http://localhost:8000"
RABBITMQ_URL="http://localhost:15672"
RABBITMQ_CREDS="soc_user:soc_pass_secure"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

check_service() {
    local name="$1" url="$2" extra_args="${3:-}"
    if curl -sk ${extra_args} --max-time 3 -o /dev/null -w '' "$url" 2>/dev/null; then
        echo -e "  ${GREEN}●${NC} ${name}"
    else
        echo -e "  ${RED}●${NC} ${name} ${DIM}(unreachable)${NC}"
    fi
}

get_count() {
    local index="$1"
    curl -sk -u "${OPENSEARCH_CREDS}" "${OPENSEARCH_URL}/${index}/_count" 2>/dev/null \
        | python3 -c "import sys,json; print(json.load(sys.stdin).get('count',0))" 2>/dev/null || echo "?"
}

get_os_health() {
    curl -sk -u "${OPENSEARCH_CREDS}" "${OPENSEARCH_URL}/_cluster/health" 2>/dev/null \
        | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('status','?'),d.get('number_of_nodes','?'))" 2>/dev/null || echo "? ?"
}

get_rabbitmq_queues() {
    curl -sk -u "${RABBITMQ_CREDS}" "${RABBITMQ_URL}/api/queues" 2>/dev/null \
        | python3 -c "
import sys,json
try:
    qs=json.load(sys.stdin)
    for q in qs: print(f\"    {q['name']}: {q.get('messages',0)} msgs\")
    if not qs: print('    (no queues)')
except: print('    (unavailable)')
" 2>/dev/null || echo "    (unavailable)"
}

render() {
    clear 2>/dev/null || true
    local ts=$(date '+%Y-%m-%d %H:%M:%S')

    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║       🛡️  SOC Platform — Phase 1 Dashboard               ║${NC}"
    echo -e "${BOLD}║       ${DIM}${ts}${NC}${BOLD}                          ║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════╝${NC}"

    echo ""
    echo -e "${CYAN}${BOLD}▸ Services${NC}"
    check_service "OpenSearch        :9200" "${OPENSEARCH_URL}" "-u ${OPENSEARCH_CREDS}"
    check_service "OpenSearch Dash.  :5601" "http://localhost:5601"
    check_service "Wazuh Manager     :55000" "https://localhost:55000" "-u wazuh-wui:MyS3cr3tW4zuh"
    check_service "Vector            :8686" "http://localhost:8686"
    check_service "RabbitMQ          :15672" "${RABBITMQ_URL}"
    check_service "Mock Generator    :8000" "${MOCK_URL}/health"
    check_service "Alert API         :8001" "${ALERT_API_URL}/health"

    echo ""
    echo -e "${CYAN}${BOLD}▸ OpenSearch Cluster${NC}"
    read -r os_status os_nodes <<< "$(get_os_health)"
    case "$os_status" in
        green)  echo -e "  Status: ${GREEN}${os_status}${NC} | Nodes: ${os_nodes}" ;;
        yellow) echo -e "  Status: ${YELLOW}${os_status}${NC} | Nodes: ${os_nodes}" ;;
        red)    echo -e "  Status: ${RED}${os_status}${NC} | Nodes: ${os_nodes}" ;;
        *)      echo -e "  Status: ${DIM}${os_status}${NC} | Nodes: ${os_nodes}" ;;
    esac

    echo ""
    echo -e "${CYAN}${BOLD}▸ Data Counts${NC}"
    local alerts_count=$(get_count "alerts_index")
    local incidents_count=$(get_count "incidents_index")
    echo -e "  alerts_index:    ${BOLD}${alerts_count}${NC} documents"
    echo -e "  incidents_index: ${BOLD}${incidents_count}${NC} documents"

    echo ""
    echo -e "${CYAN}${BOLD}▸ RabbitMQ Queues${NC}"
    get_rabbitmq_queues

    echo ""
    echo -e "${CYAN}${BOLD}▸ Recent Docker Logs (last 3 lines each)${NC}"
    for svc in soc-vector soc-wazuh-manager soc-mock-generator soc-alert-api; do
        echo -e "  ${YELLOW}${svc}:${NC}"
        docker logs --tail 3 "$svc" 2>&1 | sed 's/^/    /' || echo "    (not running)"
    done

    echo ""
    echo -e "${DIM}Press Ctrl+C to exit${NC}"
}

if [[ "${1:-}" == "--watch" ]]; then
    while true; do
        render
        sleep 5
    done
else
    render
fi
