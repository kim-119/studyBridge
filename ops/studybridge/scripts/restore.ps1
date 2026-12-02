#Requires -Version 5.1
<#
StudyBridge 복원 — backup.ps1 결과(또는 같은 스키마의 pg_dump -Fc 덤프)를 현재 설치에 덮어쓴다.
  .\scripts\restore.ps1 -From backups\20261201T120000            # DB + 파일 저장소
  .\scripts\restore.ps1 -Db database\sample\sample.dump           # DB 만(예: 합성 샘플 데이터)
복원하는 동안 spring·fastapi 를 멈춘다. 기존 DB 내용은 덤프 내용으로 바뀐다(되돌리려면 먼저 backup.ps1).
#>
param([string]$From = '', [string]$Db = '', [switch]$Yes)
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts\lib\common.ps1')
Test-SbDocker
$e = Read-SbEnv
if ($From) { $Db = Join-Path $From 'db-studybridge.dump'; $storage = Join-Path $From 'storage' } else { $storage = '' }
if (-not $Db -or -not (Test-Path $Db)) { Stop-Sb "덤프 파일이 없다: $Db" }
if ($From -and (Test-Path (Join-Path $From 'SHA256SUMS'))) {
  foreach ($l in Get-Content (Join-Path $From 'SHA256SUMS')) {
    if (-not $l.Trim()) { continue }
    $h, $n = $l -split '\s+', 2
    $n = $n.TrimStart('*')   # sha256sum 바이너리 모드 표시
    if ((Get-FileHash -LiteralPath (Join-Path $From $n) -Algorithm SHA256).Hash.ToLower() -ne $h) { Stop-Sb "무결성 불일치: $n" }
  }
  Write-Sb '백업 무결성(SHA-256) 확인'
}
if (-not $Yes) { $a = Read-Host "현재 DB$(if($storage){'·파일'})를 '$Db' 내용으로 바꾼다. 계속하려면 yes"; if ($a -ne 'yes') { Stop-Sb '취소' } }
Invoke-SbCompose stop spring fastapi
# 주의: PowerShell 변수는 대소문자를 구분하지 않는다 — 매개변수 $Db(덤프 경로)와 다른 이름을 쓴다
$dbCid = (& docker compose -p $SbProject ps -q database) | Select-Object -First 1
& docker cp $Db "${dbCid}:/tmp/sb-restore.dump" | Out-Null
# 객체 소유자는 앱 역할로(--role), 기존 객체는 지우고 다시 만든다(--clean --if-exists).
# vector 확장은 01-extensions.sql 이 만든 슈퍼유저 소유 → 복원 목록에서 빼야 앱 역할로 DROP 하다 실패하지 않는다.
# --single-transaction: 하나라도 실패하면 전체 취소(기존 DB 그대로 유지).
& docker exec $dbCid sh -c "pg_restore -l /tmp/sb-restore.dump | grep -v -E ' EXTENSION | COMMENT - EXTENSION ' > /tmp/sb-restore.list && pg_restore -U `"`$POSTGRES_USER`" -d `"`$POSTGRES_DB`" --clean --if-exists --no-owner --no-privileges --role=studybridge_app --single-transaction --exit-on-error -L /tmp/sb-restore.list /tmp/sb-restore.dump"
$rc = $LASTEXITCODE
& docker exec $dbCid rm -f /tmp/sb-restore.dump /tmp/sb-restore.list
if ($rc -ne 0) { Write-Sb 'pg_restore 실패 — 단일 트랜잭션이라 DB 는 복원 전 상태 그대로다. spring·fastapi 는 멈춘 상태(.\start.ps1)' 'Red'; exit 1 }
# 코드 호환 패치(운영 덤프의 좁은 CHECK·타입을 코드 정의에 맞춤, 멱등) → 조회 역할 권한 재적용
foreach ($f in @('/sb-patches/001-code-compat.sql', '/docker-entrypoint-initdb.d/04-dcl.sql')) {
  & docker exec $dbCid psql -v ON_ERROR_STOP=1 -U $e['DB_ADMIN_USER'] -d $e['DB_NAME'] -q -f $f
  if ($LASTEXITCODE -ne 0) { Stop-Sb "적용 실패: $f" }
}
Write-Sb "DB 복원 완료: $Db"
if ($storage -and (Test-Path $storage)) {
  # 버킷 객체를 현재 MinIO 에 덮어쓰기 복사(mc mirror). 설치마다 다른 MinIO 계정·내부 메타는 그대로 둔다.
  $src = Join-Path $storage $e['AWS_S3_BUCKET']
  if (-not (Test-Path $src)) { Stop-Sb "백업에 버킷 폴더가 없다: $src" }
  & docker run --rm --network "${SbProject}_sb-internal" -e "MC_HOST_sb=http://$($e['MINIO_ROOT_USER']):$($e['MINIO_ROOT_PASSWORD'])@minio:9000" `
    -v "${src}:/in:ro" $e['SB_IMG_MINIO_CLIENT'] mirror --quiet --overwrite /in "sb/$($e['AWS_S3_BUCKET'])" | Out-Null
  if ($LASTEXITCODE -ne 0) { Stop-Sb '파일 저장소 복원 실패(mc mirror)' }
  Write-Sb "파일 복원 완료: $src"
}
Invoke-SbCompose up -d
Wait-SbHealthy @('database', 'minio', 'fastapi', 'spring', 'tls-proxy') | Out-Null
Write-Sb '복원 후 기동 완료 — .\verify.ps1 로 점검' 'Green'
