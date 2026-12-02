#Requires -Version 5.1
# StudyBridge 통합 배포 — PowerShell 공통 함수(install/start/stop/verify 가 dot-source). Docker Desktop 외 다른 도구가 필요 없다.
# Windows PowerShell 5.1 은 EAP=Stop 에서 네이티브 명령(docker)의 stderr 한 줄만으로도 스크립트를 멈춘다(NativeCommandError).
# → 전역은 Continue, docker 는 모두 종료코드($LASTEXITCODE)로 판정, 파일 작업 cmdlet 은 -ErrorAction Stop 을 명시한다.
$ErrorActionPreference = 'Continue'
$script:SbRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:SbEnv = Join-Path $SbRoot '.env'
# 프로젝트 이름은 studybridge 고정. (검증용 별도 설치만 SB_COMPOSE_PROJECT 로 바꾼다)
$script:SbProject = if ($env:SB_COMPOSE_PROJECT) { $env:SB_COMPOSE_PROJECT } else { 'studybridge' }
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding $false
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

function Write-Sb([string]$msg, [string]$color = 'Cyan') { Write-Host "[studybridge] $msg" -ForegroundColor $color }
function Stop-Sb([string]$msg) { Write-Host "[studybridge] ERROR $msg" -ForegroundColor Red; exit 1 }

function Read-SbEnv {
  $map = [ordered]@{}
  if (Test-Path $SbEnv) {
    foreach ($line in [IO.File]::ReadAllLines($SbEnv, $Utf8NoBom)) {
      if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$') { $map[$Matches[1]] = $Matches[2] }
    }
  }
  return $map
}

# .env 의 KEY= 줄을 값만 바꾼다(주석·순서 유지). 없으면 끝에 추가. BOM 없는 UTF-8 + LF(docker compose 가 그대로 읽는다).
function Set-SbEnvValue([string]$key, [string]$value) {
  $lines = New-Object System.Collections.Generic.List[string]
  if (Test-Path $SbEnv) { $lines.AddRange([string[]][IO.File]::ReadAllLines($SbEnv, $Utf8NoBom)) }
  $found = $false
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match "^$([regex]::Escape($key))=") { $lines[$i] = "$key=$value"; $found = $true }
  }
  if (-not $found) { $lines.Add("$key=$value") }
  [IO.File]::WriteAllText($SbEnv, (($lines -join "`n") + "`n"), $Utf8NoBom)
}

function New-SbHex([int]$bytes = 32) {
  $b = New-Object byte[] $bytes
  $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
  $rng.GetBytes($b); $rng.Dispose()
  return (($b | ForEach-Object { $_.ToString('x2') }) -join '')
}

# 일반 함수($args)로 둔다 — [Parameter()] 를 쓰면 고급 함수가 되어 '-d' 가 PowerShell 공통 매개변수 -Debug 로 먹힌다
# (그러면 docker compose up 이 -d 없이 포그라운드로 붙는다).
function Invoke-SbCompose {
  $composeArgs = @($args)
  & docker compose --project-directory $SbRoot -f (Join-Path $SbRoot 'compose.yaml') --env-file $SbEnv -p $SbProject @composeArgs
  if ($LASTEXITCODE -ne 0) { throw "docker compose $($composeArgs -join ' ') 실패(종료코드 $LASTEXITCODE)" }
}

function Test-SbDocker {
  if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { Stop-Sb 'docker 명령이 없다 — Docker Desktop 설치 후 다시 실행' }
  $os = & docker info --format '{{.OSType}}' 2>$null
  if ($LASTEXITCODE -ne 0) { Stop-Sb 'Docker 엔진에 연결할 수 없다 — Docker Desktop 을 실행하고 Linux 컨테이너 모드인지 확인' }
  if ($os -ne 'linux') { Stop-Sb "Linux 컨테이너 모드가 아니다(현재 $os) — Docker Desktop 트레이 메뉴에서 'Switch to Linux containers'" }
  & docker compose version --short *> $null
  if ($LASTEXITCODE -ne 0) { Stop-Sb 'docker compose v2 가 없다 — Docker Desktop 을 최신으로 업데이트' }
}

function Get-SbImageLock {
  $f = Join-Path $SbRoot 'images\images.lock.tsv'
  $rows = @()
  foreach ($line in [IO.File]::ReadAllLines($f, $Utf8NoBom)) {
    if ($line -match '^\s*#' -or -not $line.Trim()) { continue }
    $c = $line -split "`t"
    $rows += [pscustomobject]@{ Key = $c[0]; Ref = $c[1]; Source = $c[2]; Id = $c[3]; Tar = $c[4]; TarTag = $c[5] }
  }
  return $rows
}

function Get-SbImageId([string]$ref) {
  $id = & docker image inspect $ref --format '{{.Id}}' 2>$null
  if ($LASTEXITCODE -ne 0) { return $null }
  return $id
}

# 이미지 준비: 이미 같은 ID 면 건너뜀 → (오프라인) images/*.tar 적재 → (온라인 또는 tar 없음) digest 로 pull. 마지막에 ID 대조.
function Initialize-SbImages([switch]$Online) {
  foreach ($e in Get-SbImageLock) {
    if ((Get-SbImageId $e.Ref) -eq $e.Id) { Write-Sb "이미지 OK  $($e.Key) $($e.Ref)"; Set-SbEnvValue "SB_IMG_$($e.Key)" $e.Ref; continue }
    $tar = Join-Path $SbRoot "images\$($e.Tar)"
    $held = ($e.Source -eq '-')   # 레지스트리에 올리지 않은(보류) 이미지 — 오프라인 tar 로만 설치
    if ($held -and -not (Test-Path $tar)) { Stop-Sb "$($e.Ref) 는 레지스트리 게시 보류 이미지다 — 오프라인 패키지의 images\$($e.Tar) 가 필요하다" }
    if ((-not $Online -or $held) -and (Test-Path $tar)) {
      Write-Sb "이미지 적재(오프라인) $($e.Tar)"
      & docker load -q -i $tar | Out-Null
      if ($LASTEXITCODE -ne 0) { Stop-Sb "docker load 실패: $tar" }
      & docker tag $e.TarTag $e.Ref
    } else {
      Write-Sb "이미지 받기(온라인) $($e.Source)"
      & docker pull -q $e.Source | Out-Null
      if ($LASTEXITCODE -ne 0) { Stop-Sb "pull 실패: $($e.Source) — 인터넷 확인, Private 저장소(kimdohyen/studybridge)는 먼저 'docker login -u kimdohyen'(읽기 권한 토큰), 또는 오프라인 설치(-Online 없이)" }
      & docker tag $e.Source $e.Ref
    }
    $got = Get-SbImageId $e.Ref
    if ($got -ne $e.Id) { Stop-Sb "이미지 ID 불일치 $($e.Ref): 기대 $($e.Id) / 실제 $got" }
    Write-Sb "이미지 OK  $($e.Key) $($e.Ref) ($($e.Id.Substring(0,19))…)"
    Set-SbEnvValue "SB_IMG_$($e.Key)" $e.Ref
  }
}

function Get-SbLanIPv4 {
  try {
    $r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop | Sort-Object RouteMetric, InterfaceMetric | Select-Object -First 1
    $ip = Get-NetIPAddress -InterfaceIndex $r.ifIndex -AddressFamily IPv4 -ErrorAction Stop | Where-Object { $_.IPAddress -notlike '169.254.*' } | Select-Object -First 1
    if ($ip) { return $ip.IPAddress }
  } catch {}
  return '127.0.0.1'
}

# 사설 CA·서버 인증서(./tls). openssl 은 백엔드 이미지 안의 것을 쓴다(호스트 도구 불필요). CA 는 있으면 재사용.
function Initialize-SbTls {
  $envm = Read-SbEnv
  $tls = Join-Path $SbRoot 'tls'
  New-Item -ItemType Directory -Force $tls | Out-Null
  & docker run --rm --network none --entrypoint sh `
    -e "SB_PUBLIC_HOST=$($envm['SB_PUBLIC_HOST'])" -e "SB_TLS_EXTRA_SANS=$($envm['SB_TLS_EXTRA_SANS'])" `
    -v "${tls}:/tls" -v "$(Join-Path $SbRoot 'scripts\tls'):/sb:ro" $envm['SB_IMG_SPRING'] /sb/gen-certs.sh
  if ($LASTEXITCODE -ne 0) { Stop-Sb 'TLS 인증서 생성 실패' }
  # 공개 CA 인증서만 APK 배포 폴더로(브라우저·기기 신뢰 설치용). 개인키(ca.key, server.key)는 tls/ 밖으로 나가지 않는다.
  Copy-Item (Join-Path $tls 'ca.crt') (Join-Path $SbRoot 'app\release\studybridge-ca.crt') -Force -ErrorAction Stop
}

function Wait-SbHealthy([string[]]$services, [int]$timeoutSec = 420) {
  $deadline = (Get-Date).AddSeconds($timeoutSec)
  foreach ($s in $services) {
    while ($true) {
      $cid = & docker compose -p $SbProject ps -q $s 2>$null
      $st = if ($cid) { & docker inspect $cid --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' 2>$null } else { 'missing' }
      if ($st -eq 'healthy') { Write-Sb "$s : $st" 'Green'; break }
      if ((Get-Date) -gt $deadline) { Write-Sb "$s : $st (대기 시간 초과)" 'Yellow'; return $false }
      Start-Sleep -Seconds 5
    }
  }
  return $true
}

function Show-SbSummary {
  $e = Read-SbEnv
  $h = "https://$($e['SB_PUBLIC_HOST']):$($e['SB_HTTPS_PORT'])"
  Write-Host ''
  Write-Sb "웹(HTTPS)      : $h   (사설 CA: tls\ca.crt — 브라우저 경고 시 app\release\studybridge-ca.crt 신뢰 설치)" 'Green'
  Write-Sb "웹(이 PC, HTTP): http://$($e['SB_HTTP_BIND']):$($e['SB_HTTP_PORT'])" 'Green'
  Write-Sb "Android APK    : $h/downloads/android/  (또는 http://$($e['SB_APP_BIND']):$($e['SB_APP_PORT'])/)" 'Green'
  Write-Sb "관리자 계정    : $($e['ADMIN_EMAIL']) / 비밀번호는 .env 의 ADMIN_INITIAL_PASSWORD (첫 로그인 후 변경)" 'Green'
  if ($e['AI_TEXT_BASE_URL']) { Write-Sb "외부 AI 서버   : $($e['AI_TEXT_BASE_URL']) (모델 $($e['AI_TEXT_MODEL'])) — verify 로 연결 확인" 'Green' }
  else { Write-Sb '외부 AI 서버   : 미설정 → AI 답변·요약·퀴즈 생성·비전 기능 사용 불가(그 밖의 기능은 정상). .env 의 AI_TEXT_BASE_URL 설정 후 start' 'Yellow' }
}
