# Runs the Wren CLI for this project: .\semantic\wren.ps1 <wren arguments>
#
# The profile (semantic\.wren\profiles.yml) points Wren at data\serving\, which holds only the
# serving copy written by ingestion\refresh_serving_db.py. Wren opens every .duckdb file in that
# folder, so it never sees the pipeline's data\dota.duckdb.

$root = Split-Path $PSScriptRoot -Parent
$serving = Join-Path $root "data\serving\dota_serving.duckdb"

if (-not (Test-Path $serving)) {
    Write-Error "No serving copy at $serving. Run: .venv\Scripts\python.exe ingestion\refresh_serving_db.py"
    exit 1
}

$env:WREN_HOME = Join-Path $PSScriptRoot ".wren"   # keep Wren's profiles in this project
$env:WREN_PROJECT_HOME = $PSScriptRoot             # the Wren project is this folder
$env:PYTHONUTF8 = "1"                              # read and write files as UTF-8 on Windows

& (Join-Path $root ".venv-wren\Scripts\wren.exe") @args
exit $LASTEXITCODE