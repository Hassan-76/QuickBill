# Runs the eval end to end: throwaway licence -> local AI server -> 6 months of
# generated data -> about 60 questions and 20 change attempts -> results in
# eval/runs/. Calls the real Claude API (costs money; about US$4-6 per full
# run on Opus 5.5). Credentials: `ant auth login`, or ANTHROPIC_API_KEY in
# server/.env.
#
#   .\eval\run.ps1                              # model from server/.env or default
#   .\eval\run.ps1 -Model claude-sonnet-5-5
#   .\eval\run.ps1 -Model claude-haiku-5-5 -Only sales_today,valid_deal
param(
  [string]$Model = "",
  [string]$Effort = "",
  [string]$Only = "",
  [int]$Port = 8799
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

# Everything set here is put back at the end, so one run can't change the
# model, port or folder of whatever you do next in this terminal.
$vars = "EVAL_LICENSE_PUBLIC_KEY", "PORT", "DAILY_LIMIT_PER_MACHINE", "DAILY_LIMIT_GLOBAL", "AI_MODEL", "AI_EFFORT"
$saved = @{}
foreach ($v in $vars) { $saved[$v] = [Environment]::GetEnvironmentVariable($v) }
$server = $null
Push-Location $root
try {
  $lic = node eval/make-eval-license.mjs | ConvertFrom-Json

  $env:EVAL_LICENSE_PUBLIC_KEY = $lic.publicKey
  $env:PORT = "$Port"
  $env:DAILY_LIMIT_PER_MACHINE = "1000"
  $env:DAILY_LIMIT_GLOBAL = "1000"
  if ($Model) { $env:AI_MODEL = $Model }
  if ($Effort) { $env:AI_EFFORT = $Effort }

  $server = Start-Process -FilePath "node" -ArgumentList "--env-file-if-exists=.env", "--import", "tsx", "src/dev-server.ts" -WorkingDirectory "$root\server" `
    -PassThru -NoNewWindow -RedirectStandardOutput "$root\eval\runs\server.log" -RedirectStandardError "$root\eval\runs\server.err.log"

  $ok = $false
  for ($i = 0; $i -lt 60 -and -not $ok; $i++) {
    Start-Sleep -Milliseconds 500
    try { $h = Invoke-RestMethod "http://127.0.0.1:$Port/api/health"; $ok = $h.ok } catch {}
  }
  if (-not $ok) { throw "The local AI server did not start; see eval/runs/server.err.log" }
  Write-Host "Server up: $($h.model) ($($h.effort))"

  $defines = @(
    "--dart-define=EVAL_SERVER=http://127.0.0.1:$Port",
    "--dart-define=EVAL_LICENSE=$($lic.license)"
  )
  if ($Only) { $defines += "--dart-define=EVAL_ONLY=$Only" }
  flutter test eval/run_eval_test.dart --timeout none -r expanded @defines
} finally {
  # Stop the server we started.
  if ($server) { Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue }
  foreach ($v in $vars) {
    if ($null -eq $saved[$v]) { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
    else { Set-Item "Env:$v" $saved[$v] }
  }
  Pop-Location
}
