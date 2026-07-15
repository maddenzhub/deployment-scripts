[CmdletBinding()]
param(
    [string]$OllamaPackageId = "Ollama.Ollama",
    [string]$Model = "qwen3-coder:30b",
    [string]$OllamaHost = "0.0.0.0:11434"
)

$ErrorActionPreference = "Stop"

function Invoke-CheckedCommand {
    param(
        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock,
        [Parameter(Mandatory = $true)]
        [string]$Description
    )

    Write-Host "==> $Description"
    try {
        & $ScriptBlock
    }
    catch {
        throw "Failed: $Description`n$($_.Exception.Message)"
    }
}

Invoke-CheckedCommand -Description "Installing Ollama via winget" -ScriptBlock {
    winget install --id $OllamaPackageId -e --source winget
}

Write-Host "Setting machine-level OLLAMA_HOST to $OllamaHost"
[Environment]::SetEnvironmentVariable("OLLAMA_HOST", $OllamaHost, "Machine")
$env:OLLAMA_HOST = $OllamaHost

Write-Host "Restarting the Ollama service"
$service = Get-Service -Name "Ollama" -ErrorAction SilentlyContinue
if (-not $service) {
    throw "The Ollama service was not found. Verify that the installation completed successfully."
}

Restart-Service -Name "Ollama" -Force

Write-Host "Pulling and starting model $Model"
& ollama pull $Model
& ollama run $Model
