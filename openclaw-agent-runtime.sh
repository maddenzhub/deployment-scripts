#!/usr/bin/env bash
set -euo pipefail

G8_IP_ADDRESS="${G8_IP_ADDRESS:-10.42.42.40}"
OPENCLAW_DIR="${OPENCLAW_DIR:-$HOME/openclaw}"
PROVIDER_NAME="${PROVIDER_NAME:-local-ollama}"
MODEL_NAME="${MODEL_NAME:-qwen3-coder:30b}"

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

drop_privileges_if_root() {
  if [[ ${EUID} -eq 0 ]]; then
    if [[ -n "${SUDO_USER:-}" ]]; then
      log "Running as root; dropping privileges to ${SUDO_USER}"
      exec sudo -u "$SUDO_USER" "$0" "$@"
    else
      fail "Please run this script as a non-root user or invoke it with sudo."
    fi
  fi
}

check_nodejs() {
  if ! command -v node >/dev/null 2>&1; then
    echo "Node.js is not installed. Install it with:"
    echo "curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -"
    echo "sudo apt-get install -y nodejs"
    exit 1
  fi

  NODE_MAJOR=$(node -v 2>/dev/null | sed 's/^v\([0-9][0-9]*\).*/\1/')
  if [[ -z "$NODE_MAJOR" ]] || (( NODE_MAJOR < 20 )); then
    echo "Node.js version 20+ is required. Current version: $(node -v 2>/dev/null || echo 'unknown')"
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

trap 'echo "An error occurred. Review the output above." >&2' ERR

drop_privileges_if_root "$@"
check_nodejs
check_pnpm

log "Cloning OpenClaw into $OPENCLAW_DIR"
if [[ -d "$OPENCLAW_DIR/.git" ]]; then
  git -C "$OPENCLAW_DIR" pull --ff-only || fail "Unable to update the OpenClaw repository"
else
  git clone https://github.com/openclaw/openclaw.git "$OPENCLAW_DIR" || fail "Unable to clone the OpenClaw repository"
fi

cd "$OPENCLAW_DIR"
log "Installing dependencies with pnpm"
pnpm install || fail "pnpm install failed"

log "Installing OpenClaw globally"
npm i -g openclaw || fail "Global OpenClaw install failed"

log "Initializing OpenClaw configuration"
openclaw init || true

log "Configuring the local OpenAI-compatible provider"
# If your OpenClaw CLI version uses different subcommands, adjust these two lines accordingly.
openclaw provider add "$PROVIDER_NAME" --type openai-compatible --endpoint "http://$G8_IP_ADDRESS:11434/v1" || true
openclaw config set default-provider "$PROVIDER_NAME" || true
openclaw config set default-model "$MODEL_NAME" || true

log "OpenClaw is configured to use http://$G8_IP_ADDRESS:11434/v1"
