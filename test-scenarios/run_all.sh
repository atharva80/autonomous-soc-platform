#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════
# Run ALL test scenarios sequentially
# ═══════════════════════════════════════════════════════

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "╔═══════════════════════════════════════════════╗"
echo "║   SOC Platform — Phase 1 Test Suite           ║"
echo "╚═══════════════════════════════════════════════╝"
echo ""

for script in "${SCRIPT_DIR}"/0*.sh; do
  echo ""
  echo "▸ Running: $(basename "$script")"
  echo "────────────────────────────────────────────────"
  bash "$script"
  echo ""
  echo "────────────────────────────────────────────────"
  echo ""
done

echo ""
echo "╔═══════════════════════════════════════════════╗"
echo "║   All test scenarios complete!                 ║"
echo "╚═══════════════════════════════════════════════╝"
