[CmdletBinding()]
param(
    [string]$OllamaPackageId = "Ollama.Ollama",
    [string]$OllamaHost = "0.0.0.0:11434",
    [string[]]$Models = @("gemma4:12b", "qwen3-coder:30b")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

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

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "winget is required on Windows 11. Install the App Installer package and re-run this script."
}

Invoke-CheckedCommand -Description "Installing Ollama via winget" -ScriptBlock {
    winget install --id $OllamaPackageId -e --source winget
}

Write-Host "Setting machine-level OLLAMA_HOST to $OllamaHost"
[Environment]::SetEnvironmentVariable("OLLAMA_HOST", $OllamaHost, "Machine")
$env:OLLAMA_HOST = $OllamaHost

$service = Get-Service -Name "Ollama" -ErrorAction SilentlyContinue
if (-not $service) {
    throw "The Ollama service was not found after installation. Review the winget output and install logs."
}

if ($service.Status -eq "Running") {
    Restart-Service -Name "Ollama" -Force
}
else {
    Start-Service -Name "Ollama"
}

Start-Sleep -Seconds 5

foreach ($model in $Models) {
    Write-Host "Pulling model: $model"
    & ollama pull $model
}

Write-Host "Ollama is configured to listen on $OllamaHost and the following models are available:"
$Models | ForEach-Object { Write-Host " - $_" }
