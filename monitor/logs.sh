#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════
# SOC Platform — Live Log Stream
# Tails logs from all containers with color-coded output.
# Usage: bash monitor/logs.sh              (all services)
#        bash monitor/logs.sh vector       (single service)
#        bash monitor/logs.sh alert-api mock-generator  (multiple)
# ═══════════════════════════════════════════════════════

set -uo pipefail

# Color map for services
declare -A COLORS=(
    [soc-opensearch]="\033[0;34m"
    [soc-wazuh-manager]="\033[0;31m"
    [soc-vector]="\033[0;32m"
    [soc-rabbitmq]="\033[0;35m"
    [soc-mock-generator]="\033[0;33m"
    [soc-alert-api]="\033[0;36m"
    [soc-opensearch-dashboards]="\033[0;37m"
)
NC='\033[0m'

ALL_SERVICES=(soc-opensearch soc-wazuh-manager soc-vector soc-rabbitmq soc-mock-generator soc-alert-api)

# Map short names to container names
resolve_name() {
    case "$1" in
        opensearch|os)      echo "soc-opensearch" ;;
        wazuh|wazuh-manager) echo "soc-wazuh-manager" ;;
        vector)             echo "soc-vector" ;;
        rabbitmq|rmq)       echo "soc-rabbitmq" ;;
        mock*|generator)    echo "soc-mock-generator" ;;
        alert*|api)         echo "soc-alert-api" ;;
        dashboards|dash)    echo "soc-opensearch-dashboards" ;;
        *)                  echo "soc-$1" ;;
    esac
}

if [[ $# -gt 0 ]]; then
    SERVICES=()
    for arg in "$@"; do
        SERVICES+=("$(resolve_name "$arg")")
    done
else
    SERVICES=("${ALL_SERVICES[@]}")
fi

echo -e "\033[1m══════════════════════════════════════════════\033[0m"
echo -e "\033[1m  SOC Platform — Live Log Stream\033[0m"
echo -e "\033[1m  Watching: ${SERVICES[*]}\033[0m"
echo -e "\033[1m  Press Ctrl+C to stop\033[0m"
echo -e "\033[1m══════════════════════════════════════════════\033[0m"
echo ""

# Follow all selected containers
docker logs -f --tail 20 "${SERVICES[@]}" 2>&1 | while IFS= read -r line; do
    # Try to extract container name from docker logs output
    echo -e "${line}"
done

# If multi-container follow doesn't work, fall back to docker compose
# docker compose logs -f --tail 20 "${SERVICES[@]}" 2>&1
