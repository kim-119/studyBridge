#Requires -Version 5.1
<#
StudyBridge 설치 점검 — 결과를 PASS / FAIL / NOT TESTED 로 출력하고, FAIL 이 있으면 종료코드 1.
  .\verify.ps1          # 구성·상태·이미지·DB·Redis·MinIO·FastAPI·Spring·HTTPS·APK·외부 AI 연결 설정(추론 없음)
  .\verify.ps1 -Full    # + 실제 API 통합 검사(회원가입·로그인·JWT·파일·플래너·게시판·WebSocket 등, 합성 테스트 계정 생성)
AI 추론·모델 다운로드는 하지 않는다. Android 앱 기능은 기기/에뮬레이터에서 확인한다(여기서는 APK 배포 경로만).
#>
param([switch]$Full)
. (Join-Path $PSScriptRoot 'scripts\lib\common.ps1')
Test-SbDocker
$e = Read-SbEnv
$results = New-Object System.Collections.Generic.List[object]
function Add-R([string]$id, [string]$item, [string]$status, [string]$detail) {
  $results.Add([pscustomobject]@{ ID = $id; Item = $item; Result = $status; Detail = $detail })
  $c = @{ 'PASS' = 'Green'; 'FAIL' = 'Red'; 'NOT TESTED' = 'Yellow' }[$status]
  Write-Host ("[{0,-10}] {1} {2} — {3}" -f $status, $id, $item, $detail) -ForegroundColor $c
}
function Get-Cid([string]$svc) { (& docker compose -p $SbProject ps -a -q $svc 2>$null) | Select-Object -First 1 }
function Invoke-In([string]$svc, [string[]]$cmd) { $cid = Get-Cid $svc; if (-not $cid) { return $null }; (& docker exec $cid @cmd 2>$null) -join "`n" }

$hostName = $e['SB_PUBLIC_HOST']; $port = $e['SB_HTTPS_PORT']; $base = "https://${hostName}:$port"
$bind = $e['SB_HTTPS_BIND']; $target = if ($bind -and $bind -notin @('0.0.0.0', '127.0.0.1')) { $bind } else { 'host.docker.internal' }
$tlsDir = Join-Path $SbRoot 'tls'
# 검사용 일회성 컨테이너(백엔드 이미지의 curl/openssl). 다른 PC 처럼 '호스트에 공개된 포트'로 접속하고 사설 CA 로 인증서를 검증한다.
function Invoke-Probe([string]$sh) {
  (& docker run --rm --add-host host.docker.internal:host-gateway -v "${tlsDir}:/tls:ro" --entrypoint bash $e['SB_IMG_SPRING'] -c $sh 2>&1) -join "`n"
}
$curl = "curl -sS --max-time 20 --cacert /tls/ca.crt --connect-to ${hostName}:${port}:${target}:${port}"

# V01 Compose 프로젝트·서비스 구성
$svcs = @((& docker compose -p $SbProject ps -a --format '{{.Service}}') | Sort-Object -Unique)
$need = @('fastapi', 'spring', 'database', 'frontend', 'app', 'redis', 'minio', 'minio-init', 'tls-proxy')
$miss = @($need | Where-Object { $_ -notin $svcs })
if ($svcs.Count -gt 0 -and -not $miss) { Add-R V01 "Compose 프로젝트 '$SbProject' 서비스 구성" PASS ($svcs -join ', ') }
else { Add-R V01 "Compose 프로젝트 '$SbProject' 서비스 구성" FAIL "없음: $($miss -join ', ')" }

# V02 컨테이너 상태
$bad = @()
foreach ($s in $need) {
  $cid = Get-Cid $s; if (-not $cid) { $bad += "$s=없음"; continue }
  if ($s -eq 'minio-init') { $x = & docker inspect $cid --format '{{.State.Status}}/{{.State.ExitCode}}'; if ($x -ne 'exited/0') { $bad += "$s=$x" }; continue }
  $st = & docker inspect $cid --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}'
  if ($st -ne 'healthy') { $bad += "$s=$st" }
}
if (-not $bad) { Add-R V02 '컨테이너 상태(healthy, minio-init 정상 종료)' PASS '8개 healthy + minio-init exit 0' } else { Add-R V02 '컨테이너 상태' FAIL ($bad -join ', ') }

# V03 이미지 ID(잠금 목록과 일치, 재빌드·변조 없음)
$bad = @()
foreach ($x in Get-SbImageLock) {
  $got = Get-SbImageId $x.Ref; if ($got -ne $x.Id) { $bad += "$($x.Ref)=$got" }
}
if (-not $bad) { Add-R V03 '이미지 ID = images.lock.tsv' PASS "$((Get-SbImageLock).Count)개 일치(FastAPI sha256:8354e8b6…)" } else { Add-R V03 '이미지 ID' FAIL ($bad -join '; ') }

# V04 데이터베이스(스키마·관계·확장·권한)
$q = "select (select count(*) from information_schema.tables where table_schema in ('public','ai','rag') and table_type='BASE TABLE')||','||(select count(*) from pg_constraint c join pg_namespace n on n.oid=c.connamespace where n.nspname in ('public','ai','rag') and contype='f')||','||(select count(*) from pg_constraint c join pg_namespace n on n.oid=c.connamespace where n.nspname in ('public','ai','rag') and contype='p')||','||coalesce((select extversion from pg_extension where extname='vector'),'none')||','||(select rolsuper from pg_roles where rolname='studybridge_app')"
$r = Invoke-In database @('psql', '-U', $e['DB_ADMIN_USER'], '-d', $e['DB_NAME'], '-Atc', $q)
$p = "$r" -split ','
if ($p.Count -eq 5 -and [int]$p[0] -ge 54 -and [int]$p[1] -ge 48 -and $p[3] -eq '0.8.2' -and $p[4] -eq 'false') { Add-R V04 'DB 스키마·관계·pgvector·앱 역할' PASS "테이블 $($p[0]), FK $($p[1]), PK $($p[2]), vector $($p[3]), 앱 역할 슈퍼유저=$($p[4])" }
else { Add-R V04 'DB 스키마·관계·pgvector·앱 역할' FAIL "결과: $r" }

# V05 Redis
$r = Invoke-In redis @('redis-cli', 'ping')
if ($r -eq 'PONG') { Add-R V05 'Redis 연결' PASS 'PING → PONG' } else { Add-R V05 'Redis 연결' FAIL "$r" }

# V06 MinIO(버킷 비공개 + Android 릴리스 메타데이터)
$cid = Get-Cid minio
$mcEnv = "MC_HOST_sb=http://$($e['MINIO_ROOT_USER']):$($e['MINIO_ROOT_PASSWORD'])@127.0.0.1:9000"
$anon = (& docker exec -e $mcEnv $cid mc anonymous get "sb/$($e['AWS_S3_BUCKET'])" 2>&1) -join ' '
$ver = (& docker exec -e $mcEnv $cid mc stat "sb/$($e['AWS_S3_BUCKET'])/android/latest/version.json" 2>&1) -join ' '
if ($anon -match 'private|none' -and $ver -match 'version\.json') { Add-R V06 'MinIO 버킷 비공개·릴리스 메타데이터' PASS "익명 접근 차단, android/latest/version.json 존재" }
else { Add-R V06 'MinIO 버킷·메타데이터' FAIL "anonymous=[$anon] stat=[$($ver.Substring(0, [Math]::Min(120, $ver.Length)))]" }

# V07 FastAPI(헬스·라우트 수). /api/ai/health 는 임베딩 모델 로드를 시도하므로 호출하지 않는다.
$py = "import json,urllib.request as u; h=json.load(u.urlopen('http://127.0.0.1:8000/health',timeout=5)); o=json.load(u.urlopen('http://127.0.0.1:8000/openapi.json',timeout=10)); print(h.get('status'), len(o.get('paths',{})))"
$r = Invoke-In fastapi @('python', '-c', $py)
if ($r -match '^ok (\d+)$' -and [int]$Matches[1] -ge 79) { Add-R V07 'FastAPI 기동·API 라우트' PASS "health ok, OpenAPI 경로 $($Matches[1])개" } else { Add-R V07 'FastAPI 기동·API 라우트' FAIL "$r" }

# V08 HTTPS 진입점 → frontend(SPA) / Spring(/api) / APK 메타데이터
$r = Invoke-Probe "$curl -o /dev/null -w '%{http_code} %{ssl_verify_result}' $base/ ; echo; $curl -o /dev/null -w '%{http_code}' $base/planner; echo; $curl $base/api/app/version"
$lines = $r -split "`n"
if ($lines[0] -eq '200 0' -and $lines[1] -eq '200') { Add-R V08 'HTTPS 진입점·인증서·SPA 라우팅' PASS "$base/ 200(사설 CA 검증 OK), /planner 200" } else { Add-R V08 'HTTPS 진입점' FAIL ($lines[0..1] -join ' | ') }
$vj = $null; try { $vj = ($lines[2..($lines.Count - 1)] -join "`n") | ConvertFrom-Json } catch {}
if ($vj -and $vj.versionName -and $vj.downloadUrl -like "$base/downloads/android/*") { Add-R V09 'Spring /api/app/version(Android 배포 연동)' PASS "versionName $($vj.versionName), package $($vj.packageName), downloadUrl $($vj.downloadUrl)" }
else { Add-R V09 'Spring /api/app/version' FAIL ($lines[2..($lines.Count - 1)] -join ' ') }

# V10 APK 다운로드(HTTPS 경로) + SHA-256 대조
$meta = Get-Content (Join-Path $SbRoot 'app\release\version.json') -Raw | ConvertFrom-Json
$r = Invoke-Probe "$curl -o /tmp/a.apk -w '%{http_code} %{content_type}' $base/downloads/android/StudyBridge-latest.apk && echo && sha256sum /tmp/a.apk | cut -d' ' -f1"
$l = $r -split "`n"
if ($l[0] -like '200 application/vnd.android.package-archive*' -and $l[1] -eq $meta.sha256) { Add-R V10 'APK 다운로드(HTTPS)·SHA-256' PASS "200, sha256 $($meta.sha256.Substring(0,16))… = version.json" } else { Add-R V10 'APK 다운로드' FAIL ($l -join ' | ') }

# V11 로컬 HTTP 포트(frontend, app)
$f = & curl.exe -s -o NUL -w '%{http_code}' "http://$($e['SB_HTTP_BIND']):$($e['SB_HTTP_PORT'])/"
$a = & curl.exe -s -o NUL -w '%{http_code}' "http://$($e['SB_APP_BIND']):$($e['SB_APP_PORT'])/downloads/android/version.json"
if ($f -eq '200' -and $a -eq '200') { Add-R V11 '호스트 포트(frontend HTTP·app HTTP)' PASS "frontend $f, app $a" } else { Add-R V11 '호스트 포트' FAIL "frontend $f, app $a" }

# V12 외부 AI 서버 연결 설정(추론 없음 — /api/tags 목록 조회만)
if (-not $e['AI_TEXT_BASE_URL']) {
  Add-R V12 '외부 AI 서버 연결' 'NOT TESTED' 'AI_TEXT_BASE_URL 미설정 → AI 답변·요약·퀴즈·비전 기능 사용 불가(설정 후 다시 verify)'
} else {
  $py = "import json,os,urllib.request as u; b=os.environ['OLLAMA_BASE_URL'].rstrip('/'); m=os.environ.get('OLLAMA_MODEL',''); t=json.load(u.urlopen(b+'/api/tags',timeout=5)); n=[x.get('name') for x in t.get('models',[])]; print('reachable', 'model-present' if m in n else 'model-missing', len(n))"
  $r = Invoke-In fastapi @('python', '-c', $py)
  if ($r -like 'reachable model-present*') { Add-R V12 '외부 AI 서버 연결' PASS "도달 OK, 모델 $($e['AI_TEXT_MODEL']) 등록됨(추론은 NOT TESTED)" }
  elseif ($r -like 'reachable*') { Add-R V12 '외부 AI 서버 연결' FAIL "도달 OK, 모델 $($e['AI_TEXT_MODEL']) 없음 — AI 서버에서 모델 준비 필요" }
  else { Add-R V12 '외부 AI 서버 연결' FAIL "도달 실패: $($e['AI_TEXT_BASE_URL'])" }
}
Add-R V13 'AI 실제 추론' 'NOT TESTED' '이 점검은 추론을 실행하지 않는다'

# V14(선택) 실제 API 통합 검사 — FastAPI 이미지의 Python 으로 실행(호스트 Python 불필요)
if ($Full) {
  $tests = Join-Path $SbRoot 'scripts\tests'; $out = Join-Path $SbRoot 'state'; New-Item -ItemType Directory -Force $out | Out-Null
  $stamp = Get-Date -Format 'yyyyMMddTHHmmss'
  # 서버 주소가 도메인이면 컨테이너 안에서 호스트로 풀리게 한다(IP 면 그대로 접속)
  $addHost = if ($hostName -match '^\d{1,3}(\.\d{1,3}){3}$') { @() } else { @('--add-host', "${hostName}:host-gateway") }
  & docker run --rm @addHost -v "${tlsDir}:/tls:ro" -v "${tests}:/t:ro" -v "${out}:/out" `
    --entrypoint python $e['SB_IMG_FASTAPI'] /t/api_check.py --base $base --ca /tls/ca.crt --bucket $e['AWS_S3_BUCKET'] `
    --state "/out/api-state-$stamp.json" --report "/out/api-report-$stamp.json"
  if ($LASTEXITCODE -eq 0) { Add-R V14 '실제 API 통합 검사(-Full)' PASS "보고서 state\api-report-$stamp.json" } else { Add-R V14 '실제 API 통합 검사(-Full)' FAIL "state\api-report-$stamp.json 확인" }
} else { Add-R V14 '실제 API 통합 검사' 'NOT TESTED' '-Full 로 실행(합성 테스트 계정 생성)' }

$sum = $results | Group-Object Result | ForEach-Object { "$($_.Name) $($_.Count)" }
Write-Host ''; Write-Sb ("결과: " + ($sum -join ' / '))
if ($results | Where-Object Result -eq 'FAIL') { exit 1 }
