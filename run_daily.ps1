# run_daily.ps1: the daily pipeline. Stops at the first failed step.

# --- Setup ---------------------------------------------------------------
Set-Location $PSScriptRoot
$env:PYTHONUNBUFFERED = "1"

$python = ".venv\Scripts\python.exe"
$dbt    = ".venv\Scripts\dbt.exe"

New-Item -ItemType Directory -Force -Path logs | Out-Null
$logFile = "logs\daily_$(Get-Date -Format 'yyyy-MM-dd').log"

# --- Helpers -------------------------------------------------------------
function Write-Log($message) {
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $message"
    $line | Tee-Object -FilePath $logFile -Append
}

function Invoke-Step($name, [scriptblock]$command) {
    Write-Log "=== START: $name ==="
    $global:LASTEXITCODE = -1                                   # NEW: stays -1 if nothing runs
    & $command 2>&1 | Tee-Object -FilePath $logFile -Append
    if ($global:LASTEXITCODE -ne 0) {                           # CHANGED: added global:
        Write-Log "=== FAILED: $name (exit code $global:LASTEXITCODE). Stopping. ==="   # CHANGED
        exit 1
    }
    Write-Log "=== DONE: $name ==="
}

# --- The pipeline --------------------------------------------------------
Write-Log "Daily run started"

Invoke-Step "Load reference data"  { & $python ingestion\load_reference.py }
Invoke-Step "Load new matches"     { & $python ingestion\load_new_matches.py }
Invoke-Step "Load match details"   { & $python ingestion\load_match_details.py }
# Part B will add: Invoke-Step "Source freshness" { ... dbt source freshness ... }
Invoke-Step "dbt build"            { Push-Location transform; & "..\$dbt" build; Pop-Location }

Write-Log "Daily run finished"