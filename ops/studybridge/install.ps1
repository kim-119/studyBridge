#Requires -Version 5.1
<#
StudyBridge 통합 배포 — 설치(Windows, Docker Desktop 만 필요). 여러 번 실행해도 안전하다(멱등).
  .\install.ps1                           # 오프라인: images\*.tar 적재(인터넷 불필요) → .env·인증서 생성 → 전체 기동
  .\install.ps1 -Online                   # 온라인: Docker Hub 등에서 digest 고정으로 pull(이미지 tar 불필요)
  .\install.ps1 -PublicHost 192.168.0.10  # 웹·Android 가 접속할 서버 주소 지정(기본: 이 PC 의 LAN IPv4)
  .\install.ps1 -NoStart                  # 준비만 하고 기동하지 않음
하는 일: Docker 점검 → .env(비밀값 새로 생성, 기존 값 유지) → 이미지 준비·ID 대조 → TLS 사설 CA·서버 인증서 → docker compose up(프로젝트 studybridge)
지우지 않는 것: 기존 데이터 볼륨·다른 Compose 프로젝트·다른 컨테이너(정리 명령을 쓰지 않는다)
#>
param([switch]$Online, [string]$PublicHost = '', [string]$HttpsBind = '', [switch]$NoStart)
. (Join-Path $PSScriptRoot 'scripts\lib\common.ps1')

Write-Sb "설치 위치: $SbRoot"
Test-SbDocker

# 1) .env — 없으면 예시에서 만들고, 비어 있는 비밀만 채운다(이미 있는 값은 절대 바꾸지 않는다)
if (-not (Test-Path $SbEnv)) {
  [IO.File]::WriteAllText($SbEnv, [IO.File]::ReadAllText((Join-Path $SbRoot '.env.example'), $Utf8NoBom).Replace("`r`n", "`n"), $Utf8NoBom)
  Write-Sb '.env 생성(.env.example 복사)'
}
$e = Read-SbEnv
$gen = [ordered]@{
  DB_ADMIN_PASSWORD = { New-SbHex 24 }; DB_APP_PASSWORD = { New-SbHex 24 }
  JWT_SECRET = { New-SbHex 48 }; AI_SERVER_API_KEY = { New-SbHex 32 }; AI_ADAPTIVE_PLANNER_PROPOSAL_SECRET = { New-SbHex 32 }
  MINIO_ROOT_USER = { 'sbroot' + (New-SbHex 4) }; MINIO_ROOT_PASSWORD = { New-SbHex 24 }
  S3_ACCESS_KEY = { 'sbapp' + (New-SbHex 6) }; S3_SECRET_KEY = { New-SbHex 24 }
  ADMIN_INITIAL_PASSWORD = { New-SbHex 12 }
  OPENVIDU_SECRET = { New-SbHex 16 }; TURN_PASSWORD = { New-SbHex 16 }
}
$made = @()
foreach ($k in $gen.Keys) { if (-not $e[$k]) { Set-SbEnvValue $k (& $gen[$k]); $made += $k } }
if ($made) { Write-Sb ("비밀값 새로 생성: " + ($made -join ', ') + ' (값은 .env 에만 저장, 화면 출력 안 함)') }

$e = Read-SbEnv
if ($PublicHost) { Set-SbEnvValue SB_PUBLIC_HOST $PublicHost }
elseif (-not $e['SB_PUBLIC_HOST']) { $ip = Get-SbLanIPv4; Set-SbEnvValue SB_PUBLIC_HOST $ip; Write-Sb "서버 주소 자동 선택: $ip (바꾸려면 -PublicHost)" }
$e = Read-SbEnv
if ($HttpsBind) { Set-SbEnvValue SB_HTTPS_BIND $HttpsBind }
elseif (-not $e['SB_HTTPS_BIND']) {
  $bind = if ($e['SB_PUBLIC_HOST'] -match '^\d{1,3}(\.\d{1,3}){3}$') { $e['SB_PUBLIC_HOST'] } else { '0.0.0.0' }
  Set-SbEnvValue SB_HTTPS_BIND $bind
}
$cfg = Join-Path $SbRoot 'config\fastapi.env'
if (-not (Test-Path $cfg)) { Copy-Item (Join-Path $SbRoot 'config\fastapi.env.example') $cfg -ErrorAction Stop; Write-Sb 'config\fastapi.env 생성(운영 튜닝 값, 비밀 없음)' }

# 2) 이미지
Initialize-SbImages -Online:$Online

# 3) HTTPS 인증서(사설 CA). 기존 CA 는 재사용 — 새로 만들면 이미 설치한 APK·브라우저 신뢰가 깨진다
Initialize-SbTls

# 4) 기동
if ($NoStart) { Write-Sb '준비 완료(-NoStart). 기동: .\start.ps1'; exit 0 }
Invoke-SbCompose up -d --remove-orphans
$ok = Wait-SbHealthy @('database', 'redis', 'minio', 'fastapi', 'spring', 'frontend', 'app', 'tls-proxy')
$initCode = & docker inspect (& docker compose -p $SbProject ps -a -q minio-init) --format '{{.State.ExitCode}}' 2>$null
if ($initCode -ne '0') { Write-Sb "minio-init 종료코드 $initCode — docker compose -p studybridge logs minio-init 확인" 'Red'; $ok = $false }
Show-SbSummary
if (-not $ok) { Write-Sb '일부 서비스가 healthy 가 아니다 — .\verify.ps1 와 docker compose -p studybridge logs <서비스> 로 확인' 'Red'; exit 1 }
Write-Sb '설치 완료. 점검: .\verify.ps1' 'Green'
