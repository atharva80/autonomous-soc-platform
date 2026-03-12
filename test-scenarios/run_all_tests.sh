#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════
# MASTER TEST RUNNER — All Collection Methods + Wazuh Alert Check
# Runs all 6 test scripts, waits for processing, then shows results
# ════════════════════════════════════════════════════════════════
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'
DIR="$(cd "$(dirname "$0")" && pwd)"

echo -e "${BOLD}${CYAN}"
echo "╔══════════════════════════════════════════════════════════════════╗"
echo "║     SOC PLATFORM — FULL COLLECTION METHOD TEST SUITE           ║"
echo "║     6 Methods × Banking Security Scenarios                     ║"
echo "╚══════════════════════════════════════════════════════════════════╝"
echo -e "${NC}"

# Clear Wazuh alerts and restart (truncation breaks fd without restart)
echo -e "${YELLOW}Clearing old Wazuh alerts and restarting Wazuh...${NC}"
docker exec soc-wazuh-manager bash -c '
  > /var/ossec/logs/alerts/alerts.json
  > /var/ossec/logs/banking-events.json
  /var/ossec/bin/wazuh-control restart
' 2>/dev/null || true
echo -e "${YELLOW}Waiting 10s for Wazuh to fully start...${NC}"
sleep 10

echo ""
echo -e "${BOLD}━━━━━ METHOD 1: Direct Syslog → Wazuh (port 514) ━━━━━${NC}"
bash "$DIR/01-test-syslog-direct-wazuh.sh"
sleep 1

echo ""
echo -e "${BOLD}━━━━━ METHOD 2: HTTP API → Vector → OpenSearch + Wazuh ━━━━━${NC}"
bash "$DIR/02-test-http-vector.sh"
sleep 1

echo ""
echo -e "${BOLD}━━━━━ METHOD 3: File → Vector file source → OpenSearch + Wazuh ━━━━━${NC}"
bash "$DIR/03-test-file-vector.sh"
sleep 1

echo ""
echo -e "${BOLD}━━━━━ METHOD 4: Syslog → Vector syslog source → OpenSearch + Wazuh ━━━━━${NC}"
bash "$DIR/04-test-syslog-vector.sh"
sleep 1

echo ""
echo -e "${BOLD}━━━━━ METHOD 5: Mock Generator → Vector (HTTP+File) ━━━━━${NC}"
bash "$DIR/05-test-mock-generator.sh"
sleep 1

echo ""
echo -e "${BOLD}━━━━━ METHOD 6: Direct File → Wazuh logcollector ━━━━━${NC}"
bash "$DIR/06-test-wazuh-file-collection.sh"
sleep 1

echo ""
echo -e "${YELLOW}Waiting 20 seconds for Wazuh rule engine to process all events...${NC}"
sleep 20

echo ""
echo -e "${BOLD}${CYAN}"
echo "╔══════════════════════════════════════════════════════════════════╗"
echo "║                    RESULTS DASHBOARD                           ║"
echo "╚══════════════════════════════════════════════════════════════════╝"
echo -e "${NC}"

# Count OpenSearch docs
echo -e "${BOLD}📊 OpenSearch Index Counts:${NC}"
SOC_COUNT=$(curl -sk "https://localhost:9200/soc-logs/_count" -u admin:'S0cPl@tform#2026!' 2>/dev/null | grep -oP '"count":\K\d+' || echo "0")
ALERT_COUNT=$(curl -sk "https://localhost:9200/alerts_index/_count" -u admin:'S0cPl@tform#2026!' 2>/dev/null | grep -oP '"count":\K\d+' || echo "0")
echo -e "  soc-logs:     ${GREEN}$SOC_COUNT${NC} documents"
echo -e "  alerts_index: ${GREEN}$ALERT_COUNT${NC} documents"

# Wazuh alert summary
echo ""
echo -e "${BOLD}🔔 Wazuh Alert Summary:${NC}"
WAZUH_TOTAL=$(docker exec soc-wazuh-manager bash -c 'wc -l < /var/ossec/logs/alerts/alerts.json' 2>/dev/null || echo "0")
echo -e "  Total alerts: ${GREEN}$WAZUH_TOTAL${NC}"

echo ""
echo -e "${BOLD}📋 Wazuh Rules Fired (top 20):${NC}"
docker exec soc-wazuh-manager bash -c '
    cat /var/ossec/logs/alerts/alerts.json 2>/dev/null | \
    python3 -c "
import sys, json
rules = {}
for line in sys.stdin:
    line = line.strip()
    if not line: continue
    try:
        alert = json.loads(line)
        rid = alert.get(\"rule\", {}).get(\"id\", \"unknown\")
        desc = alert.get(\"rule\", {}).get(\"description\", \"unknown\")
        level = alert.get(\"rule\", {}).get(\"level\", 0)
        key = f\"{rid}\"
        if key not in rules:
            rules[key] = {\"count\": 0, \"desc\": desc, \"level\": level}
        rules[key][\"count\"] += 1
    except:
        pass
for rid, info in sorted(rules.items(), key=lambda x: -x[1][\"count\"])[:20]:
    lvl = info[\"level\"]
    marker = \"🔴\" if int(str(lvl)) >= 10 else (\"🟡\" if int(str(lvl)) >= 5 else \"🟢\")
    print(f\"  {marker} Rule {rid} (level {lvl}) × {info[\"count\"]:>4}  {info[\"desc\"]}\")
" 2>/dev/null' 2>/dev/null || echo "  (no alerts parsed)"

echo ""
echo -e "${BOLD}🏦 Custom Banking Rules (100xxx):${NC}"
docker exec soc-wazuh-manager bash -c '
    cat /var/ossec/logs/alerts/alerts.json 2>/dev/null | \
    python3 -c "
import sys, json
rules = {}
for line in sys.stdin:
    line = line.strip()
    if not line: continue
    try:
        alert = json.loads(line)
        rid = alert.get(\"rule\", {}).get(\"id\", \"unknown\")
        if str(rid).startswith(\"100\"):
            desc = alert.get(\"rule\", {}).get(\"description\", \"unknown\")
            level = alert.get(\"rule\", {}).get(\"level\", 0)
            groups = alert.get(\"rule\", {}).get(\"groups\", [])
            if rid not in rules:
                rules[rid] = {\"count\": 0, \"desc\": desc, \"level\": level, \"groups\": groups}
            rules[rid][\"count\"] += 1
    except:
        pass
if not rules:
    print(\"  (no custom banking rules fired yet)\")
else:
    for rid, info in sorted(rules.items(), key=lambda x: -int(str(x[1][\"level\"]))):
        lvl = info[\"level\"]
        marker = \"🔴\" if int(str(lvl)) >= 10 else (\"🟡\" if int(str(lvl)) >= 5 else \"🟢\")
        grps = \", \".join(info[\"groups\"][:3])
        print(f\"  {marker} Rule {rid} (level {lvl}) × {info[\"count\"]:>4}  {info[\"desc\"]}\")
        print(f\"      Groups: {grps}\")
" 2>/dev/null' 2>/dev/null || echo "  (parse error)"

# Alert API check
echo ""
echo -e "${BOLD}🌐 Alert API (http://localhost:8001):${NC}"
API_RESULT=$(curl -s "http://localhost:8001/alerts?limit=5" 2>/dev/null | python3 -c "
import sys, json
try:
    data = json.loads(sys.stdin.read())
    total = data.get('total', len(data.get('alerts', [])))
    print(f'  Total queryable alerts: {total}')
    for a in data.get('alerts', [])[:3]:
        et = a.get('event_type', 'unknown')
        user = a.get('user', 'unknown')
        sev = a.get('event_severity', a.get('severity_score', '?'))
        method = a.get('collection_method', a.get('metadata', {}).get('collection_method', '?'))
        print(f'    • {et} | user={user} | severity={sev} | method={method}')
except Exception as e:
    print(f'  Error: {e}')
" 2>/dev/null)
echo "$API_RESULT"

# MITRE ATT&CK Enrichment
echo ""
echo -e "${BOLD}🛡️  MITRE ATT&CK Enrichment:${NC}"
docker exec soc-wazuh-manager bash -c '
    cat /var/ossec/logs/alerts/alerts.json 2>/dev/null | \
    python3 -c "
import sys, json
mitre = {}
for line in sys.stdin:
    line = line.strip()
    if not line: continue
    try:
        alert = json.loads(line)
        rule = alert.get(\"rule\", {})
        mitre_info = rule.get(\"mitre\", {})
        tactics = mitre_info.get(\"tactic\", [])
        techniques = mitre_info.get(\"technique\", [])
        ids = mitre_info.get(\"id\", [])
        for i, tid in enumerate(ids):
            tech = techniques[i] if i < len(techniques) else \"unknown\"
            tact = tactics[i] if i < len(tactics) else tactics[0] if tactics else \"unknown\"
            key = f\"{tid}: {tech}\"
            if key not in mitre:
                mitre[key] = {\"count\": 0, \"tactic\": tact}
            mitre[key][\"count\"] += 1
    except:
        pass
if not mitre:
    print(\"  (no MITRE ATT&CK enrichment found)\")
else:
    for tech, info in sorted(mitre.items(), key=lambda x: -x[1][\"count\"]):
        print(f\"  ⚔️  {tech} ({info[\"tactic\"]}) × {info[\"count\"]}\")
" 2>/dev/null' 2>/dev/null || echo "  (parse error)"

# Compliance Tags
echo ""
echo -e "${BOLD}📜 Compliance Tags Found:${NC}"
docker exec soc-wazuh-manager bash -c '
    cat /var/ossec/logs/alerts/alerts.json 2>/dev/null | \
    python3 -c "
import sys, json
compliance = {}
for line in sys.stdin:
    line = line.strip()
    if not line: continue
    try:
        alert = json.loads(line)
        rule = alert.get(\"rule\", {})
        for tag_type in [\"pci_dss\", \"gdpr\", \"hipaa\", \"nist_800_53\", \"tsc\"]:
            tags = rule.get(tag_type, [])
            for t in tags:
                key = f\"{tag_type.upper()}: {t}\"
                compliance[key] = compliance.get(key, 0) + 1
    except:
        pass
if not compliance:
    print(\"  (no compliance tags found)\")
else:
    for tag, count in sorted(compliance.items()):
        print(f\"  ✅ {tag} × {count}\")
" 2>/dev/null' 2>/dev/null || echo "  (parse error)"

# Recent alerts detail (last 5)
echo ""
echo -e "${BOLD}📝 Latest 5 Wazuh Alerts (detailed):${NC}"
docker exec soc-wazuh-manager bash -c '
    tail -5 /var/ossec/logs/alerts/alerts.json 2>/dev/null | \
    python3 -c "
import sys, json
for i, line in enumerate(sys.stdin, 1):
    line = line.strip()
    if not line: continue
    try:
        alert = json.loads(line)
        rule = alert.get(\"rule\", {})
        data = alert.get(\"data\", {})
        ts = alert.get(\"timestamp\", \"?\")
        rid = rule.get(\"id\", \"?\")
        desc = rule.get(\"description\", \"?\")
        lvl = rule.get(\"level\", \"?\")
        src_ip = alert.get(\"data\", {}).get(\"source_ip\", alert.get(\"srcip\", \"?\"))
        user = data.get(\"user\", \"?\")
        evt = data.get(\"event_type\", \"?\")
        mitre_ids = rule.get(\"mitre\", {}).get(\"id\", [])
        print(f\"  [{i}] {ts}\")
        print(f\"      Rule {rid} (level {lvl}): {desc}\")
        print(f\"      Event: {evt} | User: {user} | Source: {src_ip}\")
        if mitre_ids:
            print(f\"      MITRE: {\", \".join(mitre_ids)}\")
        print()
    except:
        pass
" 2>/dev/null' 2>/dev/null || echo "  (parse error)"

echo ""
echo -e "${BOLD}${CYAN}"
echo "╔══════════════════════════════════════════════════════════════════╗"
echo "║  📺 DASHBOARDS:                                                ║"
echo "║    OpenSearch Dashboards → http://localhost:5602                ║"
echo "║    (Login: admin / S0cPl@tform#2026!)                          ║"
echo "║    Alert API            → http://localhost:8001/alerts          ║"
echo "║    Mock Generator       → http://localhost:8000/docs            ║"
echo "║    RabbitMQ             → http://localhost:15672                ║"
echo "╚══════════════════════════════════════════════════════════════════╝"
echo -e "${NC}"
