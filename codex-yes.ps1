#Requires -Version 5.1
<#
  Windows launcher for codex with approvals and sandboxing bypassed.

  Mirrors codex-yes.sh: passes --dangerously-bypass-approvals-and-sandbox, and
  additionally routes traffic through the intranet tunnel because OpenAI
  endpoints are unreachable directly on the office network.

  Chain: codex -> HTTP proxy 127.0.0.1:18889 -> SOCKS5 127.0.0.1:1080 -> tunnel

  Usage:
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 -- "fresh topic"
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 exec "run the tests"
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 -NoProxy -m gpt-6.2-sol
    powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 -Proxy socks5h://127.0.0.1:1080

  No arguments resumes the newest session in this directory, and starts a new one
  when none exists. Pass `--` to force a new session.

  Parameters:
    -NoProxy      skip proxy setup and run direct
    -Proxy URL    override the proxy URL (default http://127.0.0.1:18889)

  Everything else is forwarded to codex unchanged.
  DANGEROUS: bypass mode disables approval prompts and sandboxing entirely.
#>
$ErrorActionPreference = 'Stop'

function Fail($m) { Write-Host "[x] $m" -ForegroundColor Red; exit 1 }
function Warn($m) { Write-Host "[!] $m" -ForegroundColor Yellow }

$bypass = '--dangerously-bypass-approvals-and-sandbox'

# Windows PowerShell 5.1 treats a literal -- passed via -File as an
# ambiguous named parameter. Read raw arguments so Codex can receive it.
$NoProxy = $false
$Proxy = ''
$forward = $false
[string[]]$CodexArgs = @(
  for ($i = 0; $i -lt $args.Count; $i++) {
    $arg = $args[$i]
    if ($arg -eq '--') { $forward = $true }
    if (-not $forward -and $arg -eq '-NoProxy') { $NoProxy = $true; continue }
    if (-not $forward -and $arg -eq '-Proxy') {
      $i++
      if ($i -ge $args.Count -or -not $args[$i]) { Fail '-Proxy requires a URL' }
      $Proxy = $args[$i]
      continue
    }
    $arg
  }
)

# With no arguments, attach to the newest session in this directory. codex
# starts a blank session when no saved session matches the cwd filter, so this
# covers both continuing an existing conversation and opening a new one.
# Mirrors codex-yes.sh. Pass `--` to force a new session explicitly.
if (-not $CodexArgs -or $CodexArgs.Count -eq 0) {
  $CodexArgs = @('resume', '--last')
}

# The flag alone is not enough. TUI resume re-applies the thread's stored
# approval_policy/sandbox_policy, and a shared app-server ignores overrides on an
# already-loaded thread. --no-daemon plus explicit -c overrides keep launch
# permissions in force. Bare values avoid quote loss through npm shims.
$forced = @(
  '-c', 'approval_policy=never',
  '-c', 'sandbox_mode=danger-full-access'
)

$nonTui = @(
  'exec', 'e', 'review', 'login', 'logout', 'mcp', 'plugin', 'app-server',
  'remote-control', 'app', 'completion', 'update', 'doctor', 'sandbox', 'debug',
  'queue', 'archive', 'delete', 'migrate-rollouts', 'migrate-nfs-db',
  'unarchive', 'exec-server', 'features', 'help'
)
$first = if ($CodexArgs -and $CodexArgs.Count -gt 0) { $CodexArgs[0] } else { $null }
$isTui = -not ($first -and -not $first.StartsWith('-') -and ($nonTui -contains $first))
$serverOption = $null
if ($isTui) {
  $serverOption = '--no-daemon'
  foreach ($a in $CodexArgs) {
    if ($a -eq '--') { break }
    if ($a -eq '--remote' -or $a -like '--remote=*' -or $a -eq '--no-daemon') {
      $serverOption = $null
      break
    }
  }
}

$shadowed = @('-a', '--ask-for-approval', '-s', '--sandbox', '--approve-for-me', '--dangerously-bypass-approvals-and-sandbox')
foreach ($a in $CodexArgs) {
  if ($shadowed -contains $a) {
    Warn "$a is overridden by the forced approval/sandbox config (bypass wins on this codex build)"
  }
}

if (-not $NoProxy) {
  if (-not $Proxy) { $Proxy = if ($env:CODEX_PROXY) { $env:CODEX_PROXY } else { 'http://127.0.0.1:18889' } }

  $env:HTTP_PROXY = $Proxy
  $env:HTTPS_PROXY = $Proxy
  $env:ALL_PROXY = $Proxy
  $env:NO_PROXY = 'localhost,127.0.0.1,::1'
  $env:no_proxy = $env:NO_PROXY
}

# Prefer the real Rust binary over the npm shims. `codex` on PATH resolves to
# codex.ps1, which re-invokes node; argument quoting is not stable across that
# chain and the -c overrides can arrive mangled. Calling the vendored binary
# directly keeps argv byte-exact.
$codex = $null
$vendorBin = Join-Path $env:APPDATA 'npm\node_modules\@openai\codex\node_modules\@openai\codex-win32-x64\vendor\x86_64-pc-windows-msvc\bin\codex.exe'
foreach ($p in @(
    $vendorBin,
    (Join-Path $env:USERPROFILE '.local\bin\codex.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\codex\codex.exe'))) {
  if (Test-Path -LiteralPath $p -PathType Leaf) { $codex = $p; break }
}
if (-not $codex) {
  $cmd = Get-Command codex.exe -CommandType Application -ErrorAction SilentlyContinue
  if (-not $cmd) { $cmd = Get-Command codex -ErrorAction SilentlyContinue }
  if ($cmd) { $codex = $cmd.Source }
}
if (-not $codex) { Fail 'codex not found, run tools\install-codex.ps1 first' }

# Keep account data in memory. Never replay a prompt or an exec command.
function Get-RouteStatus([string]$Binary) {
  $proc = New-Object System.Diagnostics.Process
  $info = $proc.StartInfo
  $info.FileName = $Binary
  $info.Arguments = 'app-server'
  $info.UseShellExecute = $false
  $info.CreateNoWindow = $true
  $info.RedirectStandardInput = $true
  $info.RedirectStandardOutput = $true
  $info.RedirectStandardError = $true
  try {
    $null = $proc.Start()
    $errors = $proc.StandardError.ReadToEndAsync()
    $proc.StandardInput.WriteLine('{"id":1,"method":"initialize","params":{"clientInfo":{"name":"codex_yes_check","version":"1"}}}')
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($clock.ElapsedMilliseconds -lt 15000) {
      $line = $proc.StandardOutput.ReadLineAsync()
      if (-not $line.Wait([Math]::Max(1, [int](15000 - $clock.ElapsedMilliseconds)))) { return 'timeout' }
      if ($null -eq $line.Result) { return 'unsupported' }
      $msg = ConvertFrom-Json -InputObject $line.Result
      if ($msg.id -eq 1) {
        if ($msg.error) { return 'unsupported' }
        $proc.StandardInput.WriteLine('{"method":"initialized"}')
        $proc.StandardInput.WriteLine('{"id":2,"method":"account/read","params":{"refreshToken":false}}')
      } elseif ($msg.id -eq 2) {
        if ($msg.error.message -match 'workspace routing discovery timed out|error sending request|connection failed') { return 'timeout' }
        # Leave login and non-network errors to the UI.
        return 'done'
      }
    }
    return 'timeout'
  } catch { return 'unsupported' }
  finally {
    try {
      $proc.StandardInput.Close()
      if (-not $proc.WaitForExit(1500)) { $proc.Kill() }
    } catch { }
    $proc.Dispose()
  }
}

function Wait-LocalTunnel {
  $requested = $false
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $ports = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() |
      Where-Object { $_.Address.ToString() -in '127.0.0.1','0.0.0.0' } |
      ForEach-Object { $_.Port }
    if (1080 -in $ports -and 18889 -in $ports) { return }
    if (-not $requested) {
      $requested = $true
      Warn 'Waiting for the local SSH and HTTP proxies (up to 45s)...'
      try { Start-ScheduledTask -TaskName 'RustDesk-Intranet-Tunnel' -ErrorAction Stop }
      catch { Fail 'Cannot start RustDesk-Intranet-Tunnel. Check vpn\rd-intra-tunnel.ps1 and PAC settings.' }
    }
    Start-Sleep -Seconds 1
  } while ($clock.Elapsed.TotalSeconds -lt 45)
  Fail 'Local proxy unavailable after 45s. Check ports 1080/18889, PAC settings and vpn\rd-tunnel.log.'
}

if (-not $NoProxy -and $Proxy -eq 'http://127.0.0.1:18889' -and
    $isTui -and $serverOption -and -not ($CodexArgs | Where-Object { $_ -in '--version','-V','--help','-h' })) {
  for ($attempt = 1; $attempt -le 3; $attempt++) {
    Wait-LocalTunnel
    if ($codex -notlike '*.exe') { break }
    $status = Get-RouteStatus $codex
    if ($status -eq 'unsupported') { Warn 'Account preflight unavailable. Continuing with Codex.' }
    if ($status -ne 'timeout') { break }
    if ($attempt -eq 3) { Fail 'Account routing failed after 3 checks. Check vpn\rd-tunnel.log and vpn\rd-socks.log.' }
    Warn "Account routing timed out ($attempt/3). Retrying..."
    Start-Sleep -Seconds (2 * $attempt)
  }
}

$launch = @($bypass) + $forced
if ($serverOption) { $launch = @($serverOption) + $launch }
if ($CodexArgs) { $launch += $CodexArgs }
& $codex @launch
exit $LASTEXITCODE
