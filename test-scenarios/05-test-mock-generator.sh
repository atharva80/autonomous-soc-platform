#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════
# TEST 5: Mock Generator API → Vector HTTP + File
# Simulates: Application-level event generation
# Target: Mock generator /emit endpoint (port 8000)
# ════════════════════════════════════════════════════════════════
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}  TEST 5: Mock Generator API → Vector (HTTP + File)${NC}"
echo -e "${CYAN}  Collection Method: mock_generator (dual: http_api + file_app)${NC}"
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"

API="http://localhost:8000"
COUNT=0

emit_scenario() {
    local scenario="$1"
    local count="${2:-5}"
    local result
    result=$(curl -s "$API/emit?scenario=$scenario&count=$count" 2>/dev/null)
    echo "$result"
    COUNT=$((COUNT + count))
}

echo ""
echo -e "${YELLOW}[1/8] Random banking events...${NC}"
RESULT=$(emit_scenario "random" 10)
echo -e "  ${GREEN}✓${NC} Random events: $RESULT"

echo ""
echo -e "${YELLOW}[2/8] Failed login burst...${NC}"
RESULT=$(emit_scenario "failed-logins-burst" 8)
echo -e "  ${GREEN}✓${NC} Failed logins: $RESULT"

echo ""
echo -e "${YELLOW}[3/8] High-rate login attempts...${NC}"
RESULT=$(emit_scenario "high-rate-logins" 10)
echo -e "  ${GREEN}✓${NC} High-rate logins: $RESULT"

echo ""
echo -e "${YELLOW}[4/8] Credential stuffing...${NC}"
RESULT=$(emit_scenario "credential-stuffing" 15)
echo -e "  ${GREEN}✓${NC} Credential stuffing: $RESULT"

echo ""
echo -e "${YELLOW}[5/8] Suspicious admin actions...${NC}"
RESULT=$(emit_scenario "suspicious-admin" 5)
echo -e "  ${GREEN}✓${NC} Admin actions: $RESULT"

echo ""
echo -e "${YELLOW}[6/8] Large transactions...${NC}"
RESULT=$(emit_scenario "large-transaction" 5)
echo -e "  ${GREEN}✓${NC} Large transactions: $RESULT"

echo ""
echo -e "${YELLOW}[7/8] Lateral movement...${NC}"
RESULT=$(emit_scenario "lateral-movement" 5)
echo -e "  ${GREEN}✓${NC} Lateral movement: $RESULT"

echo ""
echo -e "${YELLOW}[8/8] Data exfiltration...${NC}"
RESULT=$(emit_scenario "exfiltration" 5)
echo -e "  ${GREEN}✓${NC} Data exfiltration: $RESULT"

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  TEST 5 COMPLETE: Generated ~$COUNT events via mock-generator${NC}"
echo -e "${GREEN}  Dual delivery: Vector HTTP (port 8686) + file (/var/log/mock-bank/)${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════════${NC}"
