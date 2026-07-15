#!/usr/bin/env bash
set -euo pipefail

G8_IP_ADDRESS="${G8_IP_ADDRESS:-10.42.42.40}"
OPENCLAW_DIR="${OPENCLAW_DIR:-$HOME/openclaw}"
OPENCLAW_CONFIG_DIR="${OPENCLAW_CONFIG_DIR:-$HOME/.config/openclaw}"
OPENCLAW_CONFIG_FILE="${OPENCLAW_CONFIG_FILE:-$OPENCLAW_CONFIG_DIR/config.yaml}"
CLOUD_PROVIDER="${CLOUD_PROVIDER:-openrouter}"
CLOUD_MODEL="${CLOUD_MODEL:-openai/gpt-4.1-mini}"
CLOUD_API_KEY="${CLOUD_API_KEY:-}"
PRIMARY_MODEL="${PRIMARY_MODEL:-gemma4:12b}"
FALLBACK_MODEL="${FALLBACK_MODEL:-qwen2.5:1.5b}"

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

require_command() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    fail "Required command '$cmd' is missing."
  fi
}

run_with_privilege() {
  local cmd="$*"
  if [[ ${EUID} -eq 0 ]]; then
    log "Running privileged command: $cmd"
    bash -lc "$cmd"
  elif command -v sudo >/dev/null 2>&1; then
    log "Escalating with sudo: $cmd"
    sudo bash -lc "$cmd"
  else
    fail "Root privileges are required for system installation. Re-run with sudo or as root."
  fi
}

check_nodejs() {
  if ! command -v node >/dev/null 2>&1; then
    echo "Node.js is not installed. Install it with:"
    echo "curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -"
    echo "sudo apt-get install -y nodejs"
    exit 1
  fi

  local node_major
  node_major=$(node -v 2>/dev/null | sed 's/^v\([0-9][0-9]*\).*/\1/')
  if [[ -z "$node_major" ]] || (( node_major < 20 )); then
    echo "Node.js 20+ is required. Current version: $(node -v 2>/dev/null || echo 'unknown')"
    exit 1
  fi
}

check_pnpm() {
  if ! command -v pnpm >/dev/null 2>&1; then
    echo "pnpm is not installed. Install it with:"
    echo "curl -fsSL https://get.pnpm.io/install.sh | sh -"
    exit 1
  fi
}

write_openclaw_config() {
  mkdir -p "$OPENCLAW_CONFIG_DIR"
  cat > "$OPENCLAW_CONFIG_FILE" <<EOF
version: 1
orchestrator:
  provider: cloud-orchestrator
  model: ${CLOUD_MODEL}
  timeout_seconds: 45
  retries: 1
providers:
  cloud-orchestrator:
    type: openai
    base_url: ${CLOUD_BASE_URL:-https://openrouter.ai/api/v1}
    api_key_env: CLOUD_API_KEY
    models:
      - ${CLOUD_MODEL}
  worker_primary:
    type: openai-compatible
    base_url: http://${G8_IP_ADDRESS}:11434/v1
    api_key: ollama
    models:
      - ${PRIMARY_MODEL}
      - qwen3-coder:30b
  worker_fallback:
    type: openai-compatible
    base_url: http://127.0.0.1:11434/v1
    api_key: ollama
    models:
      - ${FALLBACK_MODEL}
routing:
  default_worker: worker_primary
  fallback_worker: worker_fallback
  timeout_seconds: 30
  retry_on_timeout: true
  local_execution_tasks:
    primary: worker_primary
    fallback: worker_fallback
EOF

  log "Wrote OpenClaw routing configuration to $OPENCLAW_CONFIG_FILE"
}

apply_openclaw_cli_config() {
  if ! command -v openclaw >/dev/null 2>&1; then
    log "openclaw CLI is not available yet; the configuration template was written for review."
    return 0
  fi

  log "Applying OpenClaw CLI routing hints (best effort; CLI syntax may vary by version)"
  openclaw config set orchestrator.provider cloud-orchestrator >/dev/null 2>&1 || true
  openclaw config set orchestrator.model "$CLOUD_MODEL" >/dev/null 2>&1 || true
  openclaw config set routing.default_worker worker_primary >/dev/null 2>&1 || true
  openclaw config set routing.fallback_worker worker_fallback >/dev/null 2>&1 || true
  openclaw config set routing.timeout_seconds 30 >/dev/null 2>&1 || true
  openclaw config set routing.retry_on_timeout true >/dev/null 2>&1 || true
  openclaw config set worker_primary.endpoint "http://${G8_IP_ADDRESS}:11434/v1" >/dev/null 2>&1 || true
  openclaw config set worker_fallback.endpoint "http://127.0.0.1:11434/v1" >/dev/null 2>&1 || true
}

trap 'echo "An error occurred. Review the output above." >&2' ERR

check_nodejs
check_pnpm

if [[ -z "$CLOUD_API_KEY" ]]; then
  echo "WARNING: CLOUD_API_KEY is not set. The cloud orchestrator config will still be generated, but the provider will not authenticate until the variable is exported."
fi

log "Installing Ollama on Ubuntu via the official install script"
run_with_privilege "curl -fsSL https://ollama.com/install.sh | sh"

log "Pulling the fallback model"
ollama pull "$FALLBACK_MODEL"

log "Cloning OpenClaw into $OPENCLAW_DIR"
if [[ -d "$OPENCLAW_DIR/.git" ]]; then
  git -C "$OPENCLAW_DIR" pull --ff-only || fail "Unable to update the OpenClaw repository"
else
  git clone https://github.com/openclaw/openclaw.git "$OPENCLAW_DIR" || fail "Unable to clone the OpenClaw repository"
fi

cd "$OPENCLAW_DIR"
log "Installing JavaScript dependencies with pnpm"
pnpm install || fail "pnpm install failed"

log "Installing OpenClaw globally"
npm i -g openclaw || fail "Global OpenClaw install failed"

log "Initializing OpenClaw"
openclaw init >/dev/null 2>&1 || true

write_openclaw_config
apply_openclaw_cli_config

log "OpenClaw is configured to use the local primary worker at http://${G8_IP_ADDRESS}:11434/v1 and the localhost fallback at http://127.0.0.1:11434/v1"
log "Review $OPENCLAW_CONFIG_FILE before applying the routing profile to a production deployment."
