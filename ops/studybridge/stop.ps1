#Requires -Version 5.1
<#
StudyBridge 중지. 데이터(DB·파일·캐시 볼륨)는 절대 지우지 않는다.
  .\stop.ps1          # 컨테이너 중지(그대로 남김 → .\start.ps1 로 바로 재개)
  .\stop.ps1 -Remove  # 컨테이너·네트워크 제거(볼륨 유지 — 다시 start 하면 데이터 그대로 새 컨테이너 생성)
#>
param([switch]$Remove)
. (Join-Path $PSScriptRoot 'scripts\lib\common.ps1')
Test-SbDocker
if ($Remove) { Invoke-SbCompose --profile media down --remove-orphans; Write-Sb '컨테이너 제거 완료(데이터 볼륨 유지)' 'Green' }
else { Invoke-SbCompose --profile media stop; Write-Sb '중지 완료(데이터 볼륨 유지)' 'Green' }
