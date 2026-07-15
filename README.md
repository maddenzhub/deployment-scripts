# Deployment Scripts

This repository contains deployment and configuration scripts for an OpenClaw 3-tier local agent architecture.

## Files

- `setup_g8.ps1` — prepares the Windows 11 primary worker node (Ollama installation, host binding, model pulls)
- `setup_ubuntu.sh` — prepares the Ubuntu node, installs Ollama, pulls the fallback model, and writes an OpenClaw routing config template
- `openclaw-routing-config.yaml` — example routing configuration for cloud orchestrator, primary worker, and fallback worker
- `ollama-inference-node.ps1` — earlier Ollama inference helper script
- `openclaw-agent-runtime.sh` — earlier OpenClaw runtime helper script

## Usage

### Windows 11 worker node

Run from PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\setup_g8.ps1
```

### Ubuntu node

Run from Bash:

```bash
chmod +x ./setup_ubuntu.sh
./setup_ubuntu.sh
```

## Notes

- The scripts are intentionally review-oriented and do not auto-execute remote provisioning steps without your review.
- Export `CLOUD_API_KEY` before using the cloud orchestrator section of the Ubuntu script.
- Review the generated routing configuration in `openclaw-routing-config.yaml` before deploying to production.
