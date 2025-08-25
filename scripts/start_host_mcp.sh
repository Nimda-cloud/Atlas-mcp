#!/usr/bin/env bash

# Start all MCP services on the macOS host (bridge mode)
# - Automation MCP (4002)
# - macOS Automator MCP (4003)
# - TTS MCP Adapter (4004) with macOS 'say' as default
# - Playwright MCP Server (4005) in headful-optional mode

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="${ROOT_DIR}/data/logs"
PY_ENV_DIR="${ROOT_DIR}/atlas_env"

mkdir -p "${LOG_DIR}"

echo "[host-mcp] Using project root: ${ROOT_DIR}"

# Ensure Python venv
if [[ ! -d "${PY_ENV_DIR}" ]]; then
  echo "[host-mcp] Creating Python venv..."
  python3 -m venv "${PY_ENV_DIR}"
fi

source "${PY_ENV_DIR}/bin/activate"
python -V

# Install base deps
echo "[host-mcp] Installing base requirements..."
pip install --upgrade pip >/dev/null
pip install -r "${ROOT_DIR}/requirements.txt" >/dev/null

# Install Playwright server deps and browser
if [[ -f "${ROOT_DIR}/services/mcp_playwright_server/requirements.txt" ]]; then
  echo "[host-mcp] Installing Playwright server requirements..."
  pip install -r "${ROOT_DIR}/services/mcp_playwright_server/requirements.txt" >/dev/null || true
  python -m playwright install chromium >/dev/null || true
fi

start_proc() {
  local name="$1"; shift
  local cmd=("$@")
  local log_file="${LOG_DIR}/${name}.log"
  echo "[host-mcp] Starting ${name} -> ${cmd[*]}"
  nohup "${cmd[@]}" >"${log_file}" 2>&1 &
  echo $! > "${LOG_DIR}/${name}.pid"
}

# 4002 - Automation MCP (host FS & processes)
export MCP_PORT=4002
start_proc mcp-automation-host python "${ROOT_DIR}/mcp_automation_server.py"

# 4003 - macOS Automator MCP (AppleScript/Shortcuts/GUI)
export MCP_PORT=4003
start_proc mcp-macos-automator-host python "${ROOT_DIR}/mcp_macos_automator.py"

# 4004 - TTS MCP Adapter (prefer macOS 'say')
export MCP_PORT=4004
export TTS_DEFAULT_PROVIDER=macos_say
export TTS_PROVIDERS=macos_say,ukrainian_tts,google_tts,coqui_tts
export TTS_OUTPUT_DIR="${ROOT_DIR}/data/tts"
mkdir -p "${TTS_OUTPUT_DIR}"
start_proc mcp-tts-host python "${ROOT_DIR}/services/tts_mcp_adapter/app.py"

# 4005 - Playwright MCP (headless by default)
export MCP_PORT=4005
export PW_HEADLESS=true
start_proc mcp-playwright-host python "${ROOT_DIR}/services/mcp_playwright_server/app.py"

echo ""
echo "[host-mcp] All host MCP services started. Health checks:"
echo "  - http://localhost:4002/health (automation)"
echo "  - http://localhost:4003/health (macos-automator)"
echo "  - http://localhost:4004/health (tts)"
echo "  - http://localhost:4005/health (playwright)"
echo "Logs: ${LOG_DIR}/*.log"
echo ""
echo "[host-mcp] To point Atlas-in-Docker to host services, set env in atlas-core container:" 
echo "  ATLAS_MCP_SERVERS=automation,macos-automator,tts,playwright"
echo "  ATLAS_MCP_AUTOMATION_URL=http://host.docker.internal:4002"
echo "  ATLAS_MCP_AUTOMATOR_URL=http://host.docker.internal:4003"
echo "  ATLAS_MCP_TTS_URL=http://host.docker.internal:4004"
echo "  ATLAS_MCP_PLAYWRIGHT_URL=http://host.docker.internal:4005/mcp"
