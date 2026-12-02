#Requires -Version 7.0
<#
StudyBridge Windows 진단 (읽기 전용) — 기존 Docker Desktop 환경의 학습메이트 HTTP 503 원인 확정용

  pwsh -File .\ops\portable\scripts\diagnose-windows.ps1 [-ProjectDir C:\기존\studyBridge] [-GpuProbe] [-OutFile diag.txt]

수집: Docker Desktop/Compose 버전, WSL2, NVIDIA GPU·드라이버, RAM/VRAM, Docker 디스크, 포트 충돌,
      기존 FastAPI 종료코드·로그, React(Vite) 오류, Spring AI 엔드포인트 설정·AI-UPSTREAM 로그, SSH 터널 상태
판정: 로그 근거로 503 원인 후보 C1~C5 를 자동 분류(근거 줄 포함)
안전: 컨테이너 시작/중지/삭제, 이미지 pull/build, 로그인, 설정 변경을 하지 않는다(/app 확인은 docker cp 읽기).
      -GpuProbe 를 줄 때만 'docker run --rm --gpus all' 로 GPU 패스스루를 1회 확인한다(이미지가 없으면 pull 발생).
출력: 비밀 패턴(sk-, tvly-, AKIA, password=, secret=, token=, Bearer)은 마스킹. 결과 파일을 그대로 공유해도 된다.
#>
[CmdletBinding()]
param(
  [string]$ProjectDir = '',
  [switch]$GpuProbe,
  [string]$OutFile = ("studybridge-diag-{0}.txt" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
)
$ErrorActionPreference = 'Continue'
$script:Lines = [System.Collections.Generic.List[string]]::new()
$script:Evidence = @{}

function Redact([string]$s) {
  if ($null -eq $s) { return '' }
  $s = $s -replace '(sk-(proj-)?)[A-Za-z0-9_-]{8,}', '$1<redacted>'
  $s = $s -replace '(tvly-)[A-Za-z0-9_-]{8,}', '$1<redacted>'
  $s = $s -replace '(AKIA)[0-9A-Z]{16}', '$1<redacted>'
  $s = $s -replace '(?i)(bearer\s+)[A-Za-z0-9._-]{8,}', '$1<redacted>'
  $s = $s -replace '(?i)((password|passwd|secret|token|api_key|apikey)[A-Z_]*\s*[=:]\s*)[^\s,;"'']+', '$1<redacted>'
  $s = $s -replace '(postgres(ql)?://[^:/@\s]+:)[^@\s]+@', '$1<redacted>@'
  return $s
}
function Out([string]$s = '') { $r = Redact $s; $script:Lines.Add($r); Write-Host $r }
function Section([string]$t) { Out ''; Out ("==== {0} ====" -f $t) }
function Run([string]$exe, [string[]]$argv) {
  try { $o = & $exe @argv 2>&1 | Out-String; return $o.TrimEnd() } catch { return "ERROR: $($_.Exception.Message)" }
}
function Note([string]$key, [string]$line) {
  if (-not $script:Evidence.ContainsKey($key)) { $script:Evidence[$key] = [System.Collections.Generic.List[string]]::new() }
  $script:Evidence[$key].Add((Redact $line))
}

Section '1. Docker Desktop / Compose'
Out (Run 'docker' @('version', '--format', 'Client {{.Client.Version}} / Server {{.Server.Version}} ({{.Server.Os}}/{{.Server.Arch}})'))
Out (Run 'docker' @('compose', 'version'))
Out (Run 'docker' @('info', '--format', 'OS={{.OperatingSystem}} Kernel={{.KernelVersion}} CPUs={{.NCPU}} Mem={{.MemTotal}} Runtimes={{json .Runtimes}} Storage={{.Driver}}'))
Out (Run 'docker' @('buildx', 'version'))

Section '2. WSL2'
Out (Run 'wsl' @('--status'))
Out (Run 'wsl' @('-l', '-v'))

Section '3. NVIDIA GPU / Driver / VRAM'
if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
  Out (Run 'nvidia-smi' @('--query-gpu=name,driver_version,memory.total,memory.used', '--format=csv'))
} else { Out 'nvidia-smi 없음(호스트 NVIDIA 드라이버 미설치 또는 PATH 없음)' }
Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object { Out ("VideoController: {0} driver={1}" -f $_.Name, $_.DriverVersion) }
if ($GpuProbe) {
  Out 'GPU 패스스루 확인(docker run --rm --gpus all ubuntu nvidia-smi -L)'
  Out (Run 'docker' @('run', '--rm', '--gpus', 'all', 'ubuntu:24.04', 'nvidia-smi', '-L'))
}

Section '4. RAM / 디스크'
$os = Get-CimInstance Win32_OperatingSystem
Out ("RAM total={0:N1}GB free={1:N1}GB" -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB))
Get-PSDrive -PSProvider FileSystem | ForEach-Object { if ($_.Used -ne $null) { Out ("Drive {0}: free={1:N1}GB used={2:N1}GB" -f $_.Name, ($_.Free / 1GB), ($_.Used / 1GB)) } }
Out (Run 'docker' @('system', 'df'))
$wslcfg = Join-Path $env:USERPROFILE '.wslconfig'
if (Test-Path $wslcfg) { Out '.wslconfig:'; Get-Content $wslcfg | ForEach-Object { Out "  $_" } } else { Out '.wslconfig 없음(WSL 메모리 기본값 = 호스트 RAM 50%)' }

Section '5. 포트 사용(충돌 확인)'
$ports = 80, 443, 3000, 5173, 5432, 6379, 8000, 8080, 8088, 11434, 11435, 14443, 15432, 16379, 18000, 18080, 18100
foreach ($p in $ports) {
  $c = Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) {
    $proc = (Get-Process -Id $c.OwningProcess -ErrorAction SilentlyContinue).ProcessName
    Out ("LISTEN {0,-5} {1} pid={2} ({3})" -f $p, $c.LocalAddress, $c.OwningProcess, $proc)
    if ($p -eq 18000) { Note 'port18000' "호스트 18000 LISTEN ($proc)" }
  } else {
    Out ("free   {0}" -f $p)
    if ($p -eq 18000) { Note 'no18000' '호스트 127.0.0.1:18000 에 리스너 없음 → host.docker.internal:18000 연결 거부' }
  }
}

Section '6. 기존 StudyBridge 컨테이너'
$all = docker ps -a --format '{{.ID}}|{{.Names}}|{{.Image}}|{{.State}}|{{.Status}}|{{.Ports}}|{{.Label "com.docker.compose.project"}}' 2>$null
$sb = @($all | Where-Object { $_ -match '(?i)studybridge|capstone|fastapi|spring|backend|frontend|react|ollama' })
if (-not $sb) { Out 'StudyBridge 관련 컨테이너 없음' }
foreach ($row in $sb) { Out $row }

function Get-Ctr([string]$pattern) {
  return @($sb | Where-Object { ($_ -split '\|')[1] -match $pattern -or ($_ -split '\|')[2] -match $pattern } |
           ForEach-Object { ($_ -split '\|')[0] })
}

Section '7. FastAPI 컨테이너 — 종료코드 / 이미지 / 로그'
$fa = Get-Ctr '(?i)fastapi'
if (-not $fa) { Out 'FastAPI 컨테이너 없음'; Note 'nofastapi' 'FastAPI 컨테이너가 존재하지 않음' }
foreach ($id in $fa) {
  $info = Run 'docker' @('inspect', $id, '--format', 'name={{.Name}} image={{.Config.Image}} created={{.Created}} state={{.State.Status}} exit={{.State.ExitCode}} oom={{.State.OOMKilled}} restarts={{.RestartCount}} started={{.State.StartedAt}} finished={{.State.FinishedAt}} cmd={{json .Config.Cmd}} entry={{json .Config.Entrypoint}} workdir={{.Config.WorkingDir}}')
  Out $info
  $img = (Run 'docker' @('inspect', $id, '--format', '{{.Image}}'))
  Out ('image created: ' + (Run 'docker' @('image', 'inspect', $img, '--format', '{{.Created}} {{json .RepoTags}}')))
  if ($info -match 'oom=true') { Note 'C4-oom' "FastAPI OOMKilled: $info" }
  if ($info -match 'state=(exited|dead)') { Note 'exited' "FastAPI 종료: $info" }
  if ($info -match 'main:app' -and $info -notmatch 'hotfix_main') { Note 'C3' "실행 엔트리 main:app (stream compat 라우트 없음): $info" }
  Out '-- 컨테이너 /app 최상위(app 패키지 존재 여부) — docker cp 로 읽기만(컨테이너 시작 안 함)'
  $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("sbdiag-" + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $tmp | Out-Null
  $cp = Run 'docker' @('cp', "${id}:/app/.", $tmp)
  if (Test-Path (Join-Path $tmp '*')) {
    $names = (Get-ChildItem $tmp -Force | Select-Object -ExpandProperty Name) -join ' '
    Out "  /app: $names"
    if (-not (Test-Path (Join-Path $tmp 'app') -PathType Container)) { Note 'C1' "컨테이너 /app 에 app/ 패키지 없음 (/app: $names)" }
  } else { Out "  /app 읽기 실패: $cp" }
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
  Out '-- 로그(마지막 120줄)'
  $log = Run 'docker' @('logs', '--tail', '120', $id)
  $log -split "`n" | ForEach-Object { Out $_ }
  foreach ($l in ($log -split "`n")) {
    if ($l -match "ModuleNotFoundError: No module named 'app'|Error loading ASGI app|Could not import module") { Note 'C1' $l }
    if ($l -match '(?i)(connection refused|could not connect|name or service not known|nodename nor servname|Temporary failure in name resolution).*(11434|ollama|redis|5432|15432|16379|postgres)') { Note 'C4' $l }
    if ($l -match '(?i)(ollama|redis|psycopg|OperationalError|ConnectError)') { Note 'C4-hint' $l }
  }
}

Section '8. React(Vite) 컨테이너 오류'
foreach ($id in (Get-Ctr '(?i)react|frontend')) {
  Out (Run 'docker' @('inspect', $id, '--format', 'name={{.Name}} image={{.Config.Image}} state={{.State.Status}} exit={{.State.ExitCode}} cmd={{json .Config.Cmd}}'))
  (Run 'docker' @('logs', '--tail', '300', $id)) -split "`n" | Where-Object { $_ -match '(?i)error|failed|ECONNREFUSED|proxy|503|cannot find' } | Select-Object -Last 40 | ForEach-Object { Out $_ }
}

Section '9. Spring — AI 엔드포인트 설정 / 업스트림 로그'
foreach ($id in (Get-Ctr '(?i)spring|backend')) {
  Out (Run 'docker' @('inspect', $id, '--format', 'name={{.Name}} image={{.Config.Image}} state={{.State.Status}} extra_hosts={{json .HostConfig.ExtraHosts}}'))
  $envs = Run 'docker' @('inspect', $id, '--format', '{{range .Config.Env}}{{println .}}{{end}}')
  $envs -split "`n" | Where-Object { $_ -match '^(FASTAPI_[A-Z_]*URL|FASTAPI_TIMEOUT|AI_STREAM_[A-Z_]+|AI_UPSTREAM_[A-Z_]+|AI_INTENT_ROUTER_BASE_URL)=' } | ForEach-Object {
    Out $_
    if ($_ -match '^FASTAPI_(PRIMARY_)?BASE_URL=.*host\.docker\.internal:18000') { Note 'C2' "Spring PRIMARY=$_ (Windows 에 ai07 터널이 없으면 연결 거부)" }
    if ($_ -match '^FASTAPI_SECONDARY_BASE_URL=$') { Note 'C2' 'SECONDARY 비활성(빈 값) — PRIMARY 실패 시 대체 없음' }
  }
  $hasApiKey = $envs -match '(?m)^AI_SERVER_API_KEY=.+'
  Out ("AI_SERVER_API_KEY 설정됨: {0}" -f [bool]$hasApiKey)
  $slog = Run 'docker' @('logs', '--since', '24h', $id)
  $slog -split "`n" | Where-Object { $_ -match 'AI-UPSTREAM|AI-STREAM|AI_UPSTREAM_UNAVAILABLE|모든 업스트림 실패|503|Connection refused|UnknownHost|PrematureClose' } | Select-Object -Last 60 | ForEach-Object {
    Out $_
    if ($_ -match 'AI_UPSTREAM_UNAVAILABLE|모든 업스트림 실패|503 JSON') { Note '503path' $_ }
    if ($_ -match 'route (ABSENT|NOT_READY|MISSING)|stream route') { Note 'C3' $_ }
  }
}
if ($ProjectDir -and (Test-Path $ProjectDir)) {
  Out "-- $ProjectDir 의 compose/.env 중 AI 엔드포인트 관련 줄"
  Get-ChildItem $ProjectDir -Filter 'docker-compose*.yml' -ErrorAction SilentlyContinue | ForEach-Object {
    Select-String -Path $_.FullName -Pattern 'FASTAPI_|host\.docker\.internal|image:|uvicorn|main:app' | ForEach-Object { Out ("{0}:{1}: {2}" -f $_.Filename, $_.LineNumber, $_.Line.Trim()) }
  }
  $envFile = Join-Path $ProjectDir '.env'
  if (Test-Path $envFile) { Select-String -Path $envFile -Pattern '^(FASTAPI_|DOCKER_IMAGE_PREFIX)' | ForEach-Object { Out (".env: " + $_.Line) } }
  $fd = Join-Path $ProjectDir 'fastapi\Dockerfile'
  if (Test-Path $fd) {
    Out '-- fastapi\Dockerfile COPY/CMD'
    Select-String -Path $fd -Pattern '^(COPY|CMD|ENTRYPOINT)' | ForEach-Object { Out $_.Line }
    if (-not (Select-String -Path $fd -Pattern '^COPY\s+(app|\.)\s' -Quiet)) { Note 'C1' 'fastapi\Dockerfile 이 app/ 패키지를 COPY 하지 않음' }
  }
}

Section '10. SSH 터널 상태'
Get-CimInstance Win32_Process -Filter "Name='ssh.exe' OR Name='autossh.exe' OR Name='plink.exe'" -ErrorAction SilentlyContinue |
  ForEach-Object { Out ("{0} pid={1} {2}" -f $_.Name, $_.ProcessId, ($_.CommandLine -replace '-i\s+\S+', '-i <key>')) }
foreach ($p in 18000, 8000, 11434) {
  $ok = Test-NetConnection -ComputerName 127.0.0.1 -Port $p -InformationLevel Quiet -WarningAction SilentlyContinue
  Out ("127.0.0.1:{0} 연결 {1}" -f $p, $(if ($ok) { '가능' } else { '불가' }))
  if ($ok) {
    try {
      $r = Invoke-WebRequest -Uri "http://127.0.0.1:$p/openapi.json" -TimeoutSec 5 -SkipHttpErrorCheck
      if ($r.StatusCode -eq 200) {
        $paths = ($r.Content | ConvertFrom-Json).paths.PSObject.Properties.Name
        Out ("  :{0} openapi routes={1} stream={2}" -f $p, $paths.Count, ($paths -contains '/api/ai/multi-chat/stream'))
        if (-not ($paths -contains '/api/ai/multi-chat/stream')) { Note 'C3' ":$p 에 /api/ai/multi-chat/stream 없음(routes=$($paths.Count))" }
      }
    } catch { Out "  :$p HTTP 응답 없음" }
  }
}

Section '11. 503 원인 자동 판정 (근거 기반, 근거 없으면 미확정)'
$desc = [ordered]@{
  'C1' = 'FastAPI 이미지에 app/ 패키지 누락 → import 실패로 컨테이너 종료'
  'C2' = 'Spring 이 가리키는 FastAPI 주소(host.docker.internal:18000 등)에 응답자 없음'
  'C3' = 'FastAPI 가 main:app(구버전)이라 /api/ai/multi-chat/stream 라우트 없음'
  'C4' = 'FastAPI 의존성(Ollama/Redis/DB) 연결 실패 또는 OOM'
  'C5' = 'Docker Hub 2026-06 구버전 이미지 사용'
}
foreach ($k in $desc.Keys) {
  $keys = @($script:Evidence.Keys | Where-Object { $_ -like "$k*" })
  if ($keys) {
    Out ("[근거 있음] {0}: {1}" -f $k, $desc[$k])
    foreach ($kk in $keys) { $script:Evidence[$kk] | Select-Object -First 5 | ForEach-Object { Out "    - $_" } }
  } else { Out ("[근거 없음] {0}: {1}" -f $k, $desc[$k]) }
}
foreach ($k in 'exited', 'nofastapi', 'no18000', 'port18000', '503path') {
  if ($script:Evidence.ContainsKey($k)) {
    $joined = (@($script:Evidence[$k]) | Select-Object -First 3) -join ' | '
    Out ("[관찰] {0}: {1}" -f $k, $joined)
  }
}
Out 'C5 는 7절의 image created 날짜(2026-06)로 직접 판단한다.'
Out '판정 규칙: 503 경로(Spring AI_UPSTREAM_UNAVAILABLE) 관찰 + C1~C4 중 근거가 있는 항목만 원인으로 확정한다.'

$script:Lines | Set-Content -Path $OutFile -Encoding utf8
Write-Host ''
Write-Host "저장됨: $(Resolve-Path $OutFile) — 이 파일(비밀 마스킹됨)을 공유하라" -ForegroundColor Green
