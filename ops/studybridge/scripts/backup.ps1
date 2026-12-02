#Requires -Version 5.1
<#
StudyBridge 백업 — DB(pg_dump custom 형식) + 파일 저장소(버킷 객체 mc mirror). 서비스는 계속 실행된다.
  .\scripts\backup.ps1                 # backups\<시각>\ 에 db-studybridge.dump, storage\<버킷>\…, SHA256SUMS
  .\scripts\backup.ps1 -DbOnly
결과물에는 실사용자 데이터가 들어 있다 — 외부 반출·업로드 금지(학교·기관 보안 매체로만 이동).
#>
param([switch]$DbOnly)
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts\lib\common.ps1')
Test-SbDocker
$e = Read-SbEnv
$stamp = Get-Date -Format 'yyyyMMddTHHmmss'
$out = Join-Path $SbRoot "backups\$stamp"; New-Item -ItemType Directory -Force $out | Out-Null
$db = (& docker compose -p $SbProject ps -q database) | Select-Object -First 1
if (-not $db) { Stop-Sb 'database 컨테이너가 실행 중이 아니다(.\start.ps1)' }
# 바이너리 덤프는 PowerShell 파이프를 거치면 깨지므로 컨테이너 안에 쓰고 docker cp 로 꺼낸다
& docker exec $db sh -c "pg_dump -U `"`$POSTGRES_USER`" -d `"`$POSTGRES_DB`" -Fc --no-owner --no-privileges -f /tmp/sb-backup.dump"
if ($LASTEXITCODE -ne 0) { Stop-Sb 'pg_dump 실패' }
& docker cp "${db}:/tmp/sb-backup.dump" (Join-Path $out 'db-studybridge.dump') | Out-Null
& docker exec $db rm -f /tmp/sb-backup.dump
Write-Sb "DB 백업: $out\db-studybridge.dump"
if (-not $DbOnly) {
  # 파일: 버킷 객체만 논리 복사(mc mirror). MinIO 내부 메타(.minio.sys: IAM·암호화 설정)는 설치마다 달라 백업하지 않는다.
  New-Item -ItemType Directory -Force (Join-Path $out 'storage') | Out-Null
  & docker run --rm --network "${SbProject}_sb-internal" -e "MC_HOST_sb=http://$($e['MINIO_ROOT_USER']):$($e['MINIO_ROOT_PASSWORD'])@minio:9000" `
    -v "$(Join-Path $out 'storage'):/out" $e['SB_IMG_MINIO_CLIENT'] mirror --quiet "sb/$($e['AWS_S3_BUCKET'])" "/out/$($e['AWS_S3_BUCKET'])" | Out-Null
  if ($LASTEXITCODE -ne 0) { Stop-Sb '파일 저장소 백업 실패(mc mirror)' }
  Write-Sb "파일 백업: $out\storage\$($e['AWS_S3_BUCKET']) ($((Get-ChildItem (Join-Path $out 'storage') -Recurse -File).Count)개)"
}
$lines = Get-ChildItem $out -Recurse -File | Where-Object Name -ne 'SHA256SUMS' | ForEach-Object {
  "$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLower())  $($_.FullName.Substring($out.Length + 1).Replace([string][char]92, '/'))" }
[IO.File]::WriteAllText((Join-Path $out 'SHA256SUMS'), (($lines -join "`n") + "`n"), $Utf8NoBom)
Write-Sb "완료: $out" 'Green'
