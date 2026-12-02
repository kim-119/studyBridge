#Requires -Version 5.1
<#
StudyBridge 시작(설치 후). 이미지·.env·인증서가 이미 준비돼 있어야 한다(없으면 install.ps1).
  .\start.ps1            # 전체 기동 후 healthy 대기
  .\start.ps1 -Media     # + 그룹스터디 화상(openvidu·coturn, Linux 서버 전용 — Windows 에서는 동작하지 않음)
#>
param([switch]$Media)
. (Join-Path $PSScriptRoot 'scripts\lib\common.ps1')
Test-SbDocker
if (-not (Test-Path $SbEnv)) { Stop-Sb '.env 가 없다 — 먼저 .\install.ps1' }
if (-not (Test-Path (Join-Path $SbRoot 'tls\server.crt'))) { Stop-Sb 'tls\server.crt 가 없다 — 먼저 .\install.ps1' }
foreach ($x in Get-SbImageLock) { if ((Get-SbImageId $x.Ref) -ne $x.Id) { Stop-Sb "이미지 없음/불일치: $($x.Ref) — .\install.ps1 로 준비" } }
$profileArgs = if ($Media) { @('--profile', 'media') } else { @() }
Invoke-SbCompose @profileArgs up -d
$ok = Wait-SbHealthy @('database', 'redis', 'minio', 'fastapi', 'spring', 'frontend', 'app', 'tls-proxy')
Show-SbSummary
if (-not $ok) { exit 1 }
