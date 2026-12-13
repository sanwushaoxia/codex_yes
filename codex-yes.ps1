#Requires -Version 5.1
<#
  Windows launcher for codex with approvals and sandboxing bypassed.

  Mirrors codex-yes.sh: passes --dangerously-bypass-approvals-and-sandbox, and
  additionally routes traffic through the intranet tunnel because OpenAI
  endpoints are unreachable directly on the office network.

  Chain: codex -> HTTP proxy 127.0.0.1:18889 -> SOCKS5 127.0.0.1:1080 -> tunnel

  Usage:
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 exec "run the tests"
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 resume --last
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 -NoProxy -m gpt-6.2-sol
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 -Proxy socks5h://127.0.0.1:1080

  Parameters:
    -NoProxy      skip proxy setup and run direct
    -Proxy URL    override the proxy URL (default http://127.0.0.1:18889)

  Everything else is forwarded to codex unchanged.
  DANGEROUS: bypass mode disables approval prompts and sandboxing entirely.
#>
# PositionalBinding must be off: a ValueFromRemainingArguments parameter does not
# claim a positional slot, so a bare subcommand such as "exec" would otherwise
# bind to $Proxy instead of being forwarded to codex.
[CmdletBinding(PositionalBinding = $false)]
param(
  [switch]$NoProxy,
  [string]$Proxy = '',
  [Parameter(ValueFromRemainingArguments = $true)][string[]]$CodexArgs
)

$ErrorActionPreference = 'Stop'

function Fail($m) { Write-Host "[x] $m" -ForegroundColor Red; exit 1 }
function Warn($m) { Write-Host "[!] $m" -ForegroundColor Yellow }

$bypass = '--dangerously-bypass-approvals-and-sandbox'

# The flag alone is not enough: when the TUI attaches to a thread saved in this
# directory, that thread's stored approval_policy/sandbox_policy are re-applied
# on top of it, so the approval prompt comes back. Explicit -c overrides win over
# the stored thread settings (verified: resuming an on-request thread reports
# approval: never / sandbox: danger-full-access).
$forced = @(
  '-c', 'approval_policy="never"',
  '-c', 'sandbox_mode="danger-full-access"'
)

$shadowed = @('-a', '--ask-for-approval', '-s', '--sandbox', '--approve-for-me', '--dangerously-bypass-approvals-and-sandbox')
foreach ($a in $CodexArgs) {
  if ($shadowed -contains $a) {
    Warn "$a is overridden by the forced approval/sandbox config (bypass wins on this codex build)"
  }
}

if (-not $NoProxy) {
  if (-not $Proxy) { $Proxy = if ($env:CODEX_PROXY) { $env:CODEX_PROXY } else { 'http://127.0.0.1:18889' } }

  $target = if ($Proxy -match '^socks') { '127.0.0.1:1080' } else { $Proxy -replace '^[a-z0-9]+://', '' }
  $parts = $target -split ':'
  $portNo = [int]$parts[1]
  $listening = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
    Where-Object { $_.LocalPort -eq $portNo }
  if (-not $listening) {
    Fail "proxy $Proxy is not listening. Start the tunnel (vpn\rd-intra-tunnel.ps1) or pass -NoProxy."
  }

  $env:HTTP_PROXY = $Proxy
  $env:HTTPS_PROXY = $Proxy
  $env:ALL_PROXY = $Proxy
  $env:NO_PROXY = 'localhost,127.0.0.1,::1'
  $env:no_proxy = $env:NO_PROXY
}

$codex = Get-Command codex -ErrorAction SilentlyContinue
if (-not $codex) {
  foreach ($p in @(
      (Join-Path $env:APPDATA 'npm\codex.cmd'),
      (Join-Path $env:USERPROFILE '.local\bin\codex.exe'))) {
    if (Test-Path $p) { $codex = $p; break }
  }
}
if (-not $codex) { Fail 'codex not found, run tools\install-codex.ps1 first' }

& $codex $bypass @forced @CodexArgs
exit $LASTEXITCODE
