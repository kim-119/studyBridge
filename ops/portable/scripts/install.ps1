#Requires -Version 7.0
<#
StudyBridge portable 설치 / 진단 — Windows Docker Desktop (WSL2 백엔드)

  .\scripts\install.ps1 -Mode standalone [-Gpu] [-LocalDb] [-Secondary] [-Build] [-PullModels]
                       [-PublicHost <서버IP|도메인>] [-HttpsBind <IP>] [-Offline <images 폴더>] [-AwsS3] [-NoTls]
  표준(2027 인수인계): .\scripts\install.ps1 -Mode standalone -LocalDb -PublicHost <서버IP> -Offline ..\images
  .\scripts\install.ps1 -Diagnose          # 학습메이트 HTTP 503 원인 수집(비밀 미출력)

- docker 로그인·방화벽·기존 볼륨은 건드리지 않는다.
- -Gpu: Docker Desktop 설정 > Resources > WSL integration + 최신 NVIDIA 드라이버 필요(WSL2 GPU 패스스루).
- coturn(profile media)은 host network 가 필요해 Docker Desktop 에서는 지원하지 않는다.
#>
[CmdletBinding()]
param(
  [ValidateSet('standalone', 'remote')][string]$Mode = 'standalone',
  [switch]$Gpu, [switch]$LocalDb, [switch]$Secondary, [switch]$Build, [switch]$PullModels, [switch]$Diagnose,
  [string]$PublicHost = '', [string]$HttpsBind = '', [string]$Offline = '', [switch]$AwsS3, [switch]$NoTls
)
$ErrorActionPreference = 'Stop'
$Portable = Split-Path -Parent $PSScriptRoot
$Repo = Split-Path -Parent (Split-Path -Parent $Portable)
$EnvFile = Join-Path $Portable '.env'

function Log($m) { Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) }
function Die($m) { Write-Host "ERROR $m" -ForegroundColor Red; exit 1 }

function Get-EnvMap {
  $map = @{}
  if (Test-Path $EnvFile) {
    Get-Content $EnvFile | Where-Object { $_ -match '^[A-Z0-9_]+=' } | ForEach-Object {
      $k, $v = $_ -split '=', 2; $map[$k] = $v
    }
  }
  return $map
}

function Set-EnvKv($key, $val) {
  $lines = @(Get-Content $EnvFile)
  $found = $false
  $out = foreach ($l in $lines) { if ($l -match "^$key=") { $found = $true; "$key=$val" } else { $l } }
  if (-not $found) { $out += "$key=$val" }
  Set-Content -Path $EnvFile -Value $out -Encoding utf8NoBOM
}

function Get-ComposeArgs($e) {
  $a = @('--project-directory', $Portable, '--env-file', $EnvFile, '-f', (Join-Path $Portable 'compose.yaml'))
  if ($e['SB_MODE'] -eq 'remote') { $a += @('-f', (Join-Path $Portable 'compose.remote.yaml')) }
  else {
    $a += @('-f', (Join-Path $Portable 'compose.standalone.yaml'))
    if ($e['SB_GPU'] -eq '1') { $a += @('-f', (Join-Path $Portable 'compose.gpu.yaml')) }
    if ($e['SB_LOCALDB'] -eq '1') { $a += @('-f', (Join-Path $Portable 'compose.localdb.yaml')) }
    if ($e['SB_MINIO'] -eq '1') { $a += @('-f', (Join-Path $Portable 'compose.minio.yaml')) }
    if ($e['SB_HOST_AI'] -eq '1') { $a += @('-f', (Join-Path $Portable 'compose.host-ai.yaml')) }
    if ($e['SB_SECONDARY'] -eq '1') { $a += @('--profile', 'secondary') }
  }
  if ($e['SB_TLS'] -eq '1') { $a += @('-f', (Join-Path $Portable 'compose.tls.yaml')) }
  if ($e['SB_OFFLINE'] -eq '1' -and (Test-Path (Join-Path $Portable 'compose.offline.yaml'))) { $a += @('-f', (Join-Path $Portable 'compose.offline.yaml')) }
  return $a
}

function New-Hex([int]$bytes) {
  $b = New-Object byte[] $bytes
  [System.Security.Cryptography.RandomNumberGenerator]::Fill($b)
  return -join ($b | ForEach-Object { $_.ToString('x2') })
}

# ── 사전 점검 ───────────────────────────────────────────────
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { Die 'Docker Desktop 이 설치되어 있지 않다' }
docker info *> $null; if ($LASTEXITCODE -ne 0) { Die 'Docker Desktop 데몬에 연결할 수 없다(실행 중인지 확인)' }
docker compose version *> $null; if ($LASTEXITCODE -ne 0) { Die 'Docker Compose v2 필요' }

if ($Diagnose) {
  $e = Get-EnvMap
  if (-not $e.Count) { Die '.env 가 없다 — 진단 대상 설치가 아님' }
  $ca = Get-ComposeArgs $e
  Log "모드=$($e['SB_MODE']) gpu=$($e['SB_GPU']) localdb=$($e['SB_LOCALDB']) secondary=$($e['SB_SECONDARY'])"
  docker compose @ca ps -a --format '{{.Service}}`t{{.State}}`t{{.Health}}`t{{.Status}}'
  $fid = docker compose @ca ps -aq fastapi-primary
  if ($fid) {
    Log ('fastapi-primary: ' + (docker inspect $fid --format 'exit={{.State.ExitCode}} oom={{.State.OOMKilled}} restarts={{.RestartCount}} image={{.Config.Image}} cmd={{json .Config.Cmd}}'))
    Log 'fastapi-primary 로그(마지막 80줄) — ModuleNotFoundError: app / Traceback / bind 오류 확인'
    docker compose @ca logs --no-color --tail 80 fastapi-primary 2>&1 | ForEach-Object { $_ -replace '(sk-|tvly-|AKIA)[A-Za-z0-9_-]+', '$1<redacted>' }
  } else { Log 'fastapi-primary 컨테이너 없음(remote 모드이거나 기동 전)' }
  Log 'Spring 이 보는 FastAPI URL'
  docker compose @ca exec -T spring sh -c 'env | grep -E "^FASTAPI_(BASE|PRIMARY_BASE|SECONDARY_BASE)_URL="'
  Log 'Spring AI 업스트림 / 503 로그'
  docker compose @ca logs --no-color --since 2h spring 2>&1 | Select-String -Pattern 'AI-UPSTREAM|AI-STREAM|AI_UPSTREAM_UNAVAILABLE|503|Connection refused|UnknownHost' | Select-Object -Last 40
  Log '위 출력(비밀 없음)을 그대로 공유하면 503 원인을 확정할 수 있다'
  exit 0
}

# ── .env 생성 ───────────────────────────────────────────────
if (-not (Test-Path $EnvFile)) {
  Log '.env 생성(.env.example 기반, 비밀은 랜덤)'
  $dbpw = New-Hex 16
  (Get-Content (Join-Path $Portable '.env.example')) |
    ForEach-Object {
      $_ -replace '^JWT_SECRET=.*', "JWT_SECRET=$(New-Hex 48)" `
         -replace '^AI_SERVER_API_KEY=.*', "AI_SERVER_API_KEY=$(New-Hex 32)" `
         -replace '^DB_PASSWORD=.*', "DB_PASSWORD=$dbpw" `
         -replace '^AI_DATABASE_URL=.*', "AI_DATABASE_URL=postgresql://capstone:$dbpw@postgres:5432/postgres" `
         -replace '^OPENVIDU_SECRET=.*', "OPENVIDU_SECRET=$(New-Hex 16)" `
         -replace '^TURN_PASSWORD=.*', "TURN_PASSWORD=$(New-Hex 16)"
    } | Set-Content -Path $EnvFile -Encoding utf8NoBOM
  Log '경고: OPENAI_API_KEY / TAVILY_API_KEY / AWS_* / SMTP_* 는 비어 있다 — 해당 기능은 설정 전까지 동작하지 않는다'
}
$cfg = Join-Path $Portable 'config\fastapi.env'
if (-not (Test-Path $cfg)) { Copy-Item (Join-Path $Portable 'config\fastapi.env.example') $cfg }

Set-EnvKv 'SB_MODE' $Mode
Set-EnvKv 'SB_GPU' ([int][bool]$Gpu)
Set-EnvKv 'SB_LOCALDB' ([int][bool]$LocalDb)
Set-EnvKv 'SB_SECONDARY' ([int][bool]$Secondary)
if ($Secondary) { Set-EnvKv 'FASTAPI_SECONDARY_BASE_URL' 'http://fastapi-secondary:8000' }
if ($AwsS3) { Set-EnvKv 'SB_MINIO' '0' }
if ($NoTls) { Set-EnvKv 'SB_TLS' '0' }
if ($PublicHost) { Set-EnvKv 'SB_PUBLIC_HOST' $PublicHost }
if ($HttpsBind) { Set-EnvKv 'SB_HTTPS_BIND' $HttpsBind }
if ($Offline) { Set-EnvKv 'SB_OFFLINE' '1' }
# 소스 빌드(-Build) 이미지는 로컬 전용 네임스페이스로 태그한다 — 레지스트리 태그(kimdohyen/*:<운영 SHA>)를 덮어쓰지 않게(local-main 회귀 테스트)
if ($Build) {
  $ns = if ($env:SB_LOCAL_BUILD_NAMESPACE) { $env:SB_LOCAL_BUILD_NAMESPACE } else { 'studybridge-local' }
  if ((Get-EnvMap)['SB_REGISTRY_NAMESPACE'] -eq 'kimdohyen') {
    Set-EnvKv 'SB_REGISTRY_NAMESPACE' $ns
    foreach ($k in 'SB_BACKEND_TAG','SB_FRONTEND_TAG','SB_FASTAPI_TAG') { Set-EnvKv $k 'local' }
    Log "소스 빌드 이미지 태그: $ns/studybridge-{backend,frontend,fastapi}:local"
  }
}
$e = Get-EnvMap
# MinIO 비밀은 비어 있을 때만 생성(재실행해도 기존 값 유지 — 멱등)
if ($e['SB_MINIO'] -eq '1') {
  if ($Mode -ne 'standalone') { Die 'MinIO 는 standalone 모드에서만(remote 는 -AwsS3)' }
  if (-not $e['MINIO_ROOT_USER']) { Set-EnvKv 'MINIO_ROOT_USER' ("sbroot-" + (New-Hex 4)) }
  if (-not $e['MINIO_ROOT_PASSWORD']) { Set-EnvKv 'MINIO_ROOT_PASSWORD' (New-Hex 24) }
  if (-not $e['AWS_ACCESS_KEY_ID']) { Set-EnvKv 'AWS_ACCESS_KEY_ID' ("sbapp" + (New-Hex 8)) }
  if (-not $e['AWS_SECRET_ACCESS_KEY']) { Set-EnvKv 'AWS_SECRET_ACCESS_KEY' (New-Hex 24) }
  if (-not $e['AWS_S3_BUCKET']) { Set-EnvKv 'AWS_S3_BUCKET' 'studybridge-materials' }
}
# 관리자 최초 비밀번호(비어 있을 때만 생성 — .env 에서 확인, 로그에는 출력하지 않는다)
if (-not (Get-EnvMap)['ADMIN_INITIAL_PASSWORD']) { Set-EnvKv 'ADMIN_INITIAL_PASSWORD' (New-Hex 12); Log '관리자 최초 비밀번호를 생성했다(.env ADMIN_INITIAL_PASSWORD, 계정 ADMIN_EMAIL)' }
$e = Get-EnvMap
if ($e['SB_TLS'] -eq '1' -and -not $e['SB_PUBLIC_HOST']) { Die '-PublicHost <서버 IP 또는 도메인> 필요(웹·Android·파일 URL 공통 주소). IP 확인: ipconfig' }
foreach ($k in 'JWT_SECRET', 'AI_SERVER_API_KEY', 'DB_PASSWORD') { if ($e[$k] -like 'change-me*') { Die ".env 의 $k 가 change-me 이다" } }
if ($Mode -eq 'standalone' -and -not $LocalDb -and $e['DB_HOST'] -eq 'postgres') { Die 'RDS 모드인데 DB_HOST=postgres — RDS 엔드포인트를 넣거나 -LocalDb 사용' }

$ca = Get-ComposeArgs $e
if ($Offline) {
  Log "오프라인 이미지 복원(외부 레지스트리 사용 안 함): $Offline"
  & (Join-Path $PSScriptRoot 'images.ps1') load $Offline; if ($LASTEXITCODE -ne 0) { Die '이미지 복원 실패(images.ps1 verify 로 백업 무결성 확인)' }
} elseif ($Build) {
  $sha = (git -C $Repo rev-parse --short HEAD)
  $env:DOCKER_BUILDKIT = '1'
  docker compose @ca build --build-arg "SB_GIT_SHA=$sha"; if ($LASTEXITCODE -ne 0) { Die 'build 실패' }
} else {
  docker compose @ca pull; if ($LASTEXITCODE -ne 0) { Die 'pull 실패 — private 저장소면 로그인, 레지스트리가 없으면 -Offline <패키지>\images' }
}
if ($e['SB_TLS'] -eq '1') { & (Join-Path $PSScriptRoot 'tls-init.ps1'); if ($LASTEXITCODE -ne 0) { Die 'TLS 인증서 준비 실패' } }
& (Join-Path $PSScriptRoot 'start.ps1')
if ($LASTEXITCODE -ne 0) { Die '시작 실패(사전 점검 FAIL 또는 unhealthy 서비스) — 위 내용을 해결하고 install 을 다시 실행(멱등, 데이터 유지). 진단: .\scripts\diagnose.ps1, RECOVERY.md' }

if ($Mode -eq 'standalone' -and $PullModels) {
  docker compose @ca exec -T ollama ollama pull $e['OLLAMA_MODEL']
  docker compose @ca exec -T ollama-vision ollama pull $e['VISION_MODEL']
}
Log '다음(기존 데이터가 있으면): restore.ps1 db <덤프> → restore.ps1 storage <백업> 또는 minio\migrate-from-s3.sh → minio\check-db-keys.sh'
