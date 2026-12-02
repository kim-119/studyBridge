#!/usr/bin/env bash
# StudyBridge 설치 점검(verify.ps1 과 같은 항목) — PASS / FAIL / NOT TESTED, FAIL 이 있으면 종료코드 1.
#   ./verify.sh          구성·상태·이미지·DB·Redis·MinIO·FastAPI·Spring·HTTPS·APK·외부 AI 연결 설정(추론 없음)
#   ./verify.sh --full   + 실제 API 통합 검사(합성 테스트 계정 생성)
. "$(dirname "$0")/scripts/lib/common.sh"
check_docker
full=""; [ "${1:-}" = --full ] && full=1
P=0; F=0; N=0
r() { local id="$1" item="$2" st="$3" d="$4"
  case "$st" in PASS) P=$((P+1)); c=32 ;; FAIL) F=$((F+1)); c=31 ;; *) N=$((N+1)); c=33 ;; esac
  printf '\033[%sm[%-10s]\033[0m %s %s — %s\n' "$c" "$st" "$id" "$item" "$d"; }
cid() { docker compose -p "$SB_PROJECT" ps -a -q "$1" 2>/dev/null | head -1; }
inx() { local s="$1"; shift; local c; c="$(cid "$s")"; [ -n "$c" ] && docker exec "$c" "$@" 2>/dev/null || true; }
HOST="$(env_get SB_PUBLIC_HOST)"; PORT="$(env_get SB_HTTPS_PORT)"; BASE="https://$HOST:$PORT"; BIND="$(env_get SB_HTTPS_BIND)"
TARGET="$BIND"; case "$BIND" in ''|0.0.0.0|127.0.0.1) TARGET=host.docker.internal ;; esac
TLS="$(host_path "$SB_ROOT/tls")"
probe() { docker run --rm --add-host host.docker.internal:host-gateway -v "$TLS:/tls:ro" --entrypoint bash "$(env_get SB_IMG_SPRING)" -c "$1" 2>&1; }
CURL="curl -sS --max-time 20 --cacert /tls/ca.crt --connect-to $HOST:$PORT:$TARGET:$PORT"

need=(fastapi spring database frontend app redis minio minio-init tls-proxy)
svcs="$(docker compose -p "$SB_PROJECT" ps -a --format '{{.Service}}' | sort -u | tr '\n' ' ')"
miss=""; for s in "${need[@]}"; do [[ " $svcs " == *" $s "* ]] || miss="$miss $s"; done
[ -z "$miss" ] && r V01 "Compose 프로젝트 '$SB_PROJECT' 서비스 구성" PASS "$svcs" || r V01 "Compose 프로젝트 서비스 구성" FAIL "없음:$miss"

bad=""
for s in "${need[@]}"; do c="$(cid "$s")"; [ -n "$c" ] || { bad="$bad $s=없음"; continue; }
  if [ "$s" = minio-init ]; then x="$(docker inspect "$c" --format '{{.State.Status}}/{{.State.ExitCode}}')"; [ "$x" = exited/0 ] || bad="$bad $s=$x"; continue; fi
  st="$(docker inspect "$c" --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}')"; [ "$st" = healthy ] || bad="$bad $s=$st"
done
[ -z "$bad" ] && r V02 "컨테이너 상태" PASS "8개 healthy + minio-init exit 0" || r V02 "컨테이너 상태" FAIL "$bad"

bad=""; n=0; while IFS=$'\t' read -r key ref src id tar tag; do n=$((n+1)); [ "$(image_id "$ref")" = "$id" ] || bad="$bad $ref"; done < <(lock_rows)
[ -z "$bad" ] && r V03 "이미지 ID = images.lock.tsv" PASS "${n}개 일치" || r V03 "이미지 ID" FAIL "$bad"

q="select (select count(*) from information_schema.tables where table_schema in ('public','ai','rag') and table_type='BASE TABLE')||','||(select count(*) from pg_constraint c join pg_namespace n on n.oid=c.connamespace where n.nspname in ('public','ai','rag') and contype='f')||','||(select count(*) from pg_constraint c join pg_namespace n on n.oid=c.connamespace where n.nspname in ('public','ai','rag') and contype='p')||','||coalesce((select extversion from pg_extension where extname='vector'),'none')||','||(select rolsuper from pg_roles where rolname='studybridge_app')"
o="$(inx database psql -U "$(env_get DB_ADMIN_USER)" -d "$(env_get DB_NAME)" -Atc "$q")"; IFS=, read -r t fk pk vx su <<< "$o"
[ "${t:-0}" -ge 54 ] && [ "${fk:-0}" -ge 48 ] && [ "$vx" = 0.8.2 ] && [ "$su" = false ] && r V04 "DB 스키마·관계·pgvector·앱 역할" PASS "테이블 $t, FK $fk, PK $pk, vector $vx, 앱 역할 슈퍼유저=$su" || r V04 "DB 스키마" FAIL "$o"

[ "$(inx redis redis-cli ping)" = PONG ] && r V05 "Redis 연결" PASS "PING → PONG" || r V05 "Redis 연결" FAIL "응답 없음"

mc="MC_HOST_sb=http://$(env_get MINIO_ROOT_USER):$(env_get MINIO_ROOT_PASSWORD)@127.0.0.1:9000"; b="$(env_get AWS_S3_BUCKET)"
an="$(docker exec -e "$mc" "$(cid minio)" mc anonymous get "sb/$b" 2>&1 || true)"; vs="$(docker exec -e "$mc" "$(cid minio)" mc stat "sb/$b/android/latest/version.json" 2>&1 || true)"
[[ "$an" =~ private|none ]] && [[ "$vs" == *version.json* ]] && r V06 "MinIO 버킷 비공개·릴리스 메타데이터" PASS "익명 차단, android/latest/version.json 존재" || r V06 "MinIO" FAIL "$an"

o="$(inx fastapi python -c "import json,urllib.request as u; h=json.load(u.urlopen('http://127.0.0.1:8000/health',timeout=5)); o=json.load(u.urlopen('http://127.0.0.1:8000/openapi.json',timeout=10)); print(h.get('status'), len(o.get('paths',{})))")"
[[ "$o" =~ ^ok\ ([0-9]+)$ ]] && [ "${BASH_REMATCH[1]}" -ge 79 ] && r V07 "FastAPI 기동·API 라우트" PASS "health ok, OpenAPI 경로 ${BASH_REMATCH[1]}개" || r V07 "FastAPI" FAIL "$o"

o="$(probe "$CURL -o /dev/null -w '%{http_code} %{ssl_verify_result}' $BASE/; echo; $CURL -o /dev/null -w '%{http_code}' $BASE/planner; echo; $CURL $BASE/api/app/version")"
l1="$(sed -n 1p <<< "$o")"; l2="$(sed -n 2p <<< "$o")"; js="$(sed -n '3,$p' <<< "$o")"
[ "$l1" = "200 0" ] && [ "$l2" = 200 ] && r V08 "HTTPS 진입점·인증서·SPA 라우팅" PASS "$BASE/ 200(사설 CA 검증 OK), /planner 200" || r V08 "HTTPS 진입점" FAIL "$l1 | $l2"
[[ "$js" == *'"versionName"'* ]] && [[ "$js" == *"\"downloadUrl\":\"$BASE/downloads/android/"* ]] && r V09 "Spring /api/app/version(Android 배포 연동)" PASS "$(cut -c1-160 <<< "$js")" || r V09 "Spring /api/app/version" FAIL "$(cut -c1-200 <<< "$js")"

want="$(sed -n 's/.*"sha256"[[:space:]]*:[[:space:]]*"\([0-9a-f]*\)".*/\1/p' "$SB_ROOT/app/release/version.json" | head -1)"
o="$(probe "$CURL -o /tmp/a.apk -w '%{http_code} %{content_type}' $BASE/downloads/android/StudyBridge-latest.apk && echo && sha256sum /tmp/a.apk | cut -d' ' -f1")"
[[ "$(sed -n 1p <<< "$o")" == "200 application/vnd.android.package-archive"* ]] && [ "$(sed -n 2p <<< "$o")" = "$want" ] && r V10 "APK 다운로드(HTTPS)·SHA-256" PASS "200, sha256 ${want:0:16}… = version.json" || r V10 "APK 다운로드" FAIL "$(tr '\n' ' ' <<< "$o")"

f="$(curl -s -o /dev/null -w '%{http_code}' "http://$(env_get SB_HTTP_BIND):$(env_get SB_HTTP_PORT)/" || true)"; a="$(curl -s -o /dev/null -w '%{http_code}' "http://$(env_get SB_APP_BIND):$(env_get SB_APP_PORT)/downloads/android/version.json" || true)"
[ "$f" = 200 ] && [ "$a" = 200 ] && r V11 "호스트 포트(frontend HTTP·app HTTP)" PASS "frontend $f, app $a" || r V11 "호스트 포트" FAIL "frontend $f, app $a"

if [ -z "$(env_get AI_TEXT_BASE_URL)" ]; then r V12 "외부 AI 서버 연결" "NOT TESTED" "AI_TEXT_BASE_URL 미설정 → AI 답변·요약·퀴즈·비전 기능 사용 불가"
else
  o="$(inx fastapi python -c "import json,os,urllib.request as u; b=os.environ['OLLAMA_BASE_URL'].rstrip('/'); m=os.environ.get('OLLAMA_MODEL',''); t=json.load(u.urlopen(b+'/api/tags',timeout=5)); n=[x.get('name') for x in t.get('models',[])]; print('reachable', 'model-present' if m in n else 'model-missing', len(n))")"
  case "$o" in "reachable model-present"*) r V12 "외부 AI 서버 연결" PASS "도달 OK, 모델 등록됨(추론은 NOT TESTED)" ;;
    reachable*) r V12 "외부 AI 서버 연결" FAIL "도달 OK, 모델 $(env_get AI_TEXT_MODEL) 없음" ;; *) r V12 "외부 AI 서버 연결" FAIL "도달 실패: $(env_get AI_TEXT_BASE_URL)" ;; esac
fi
r V13 "AI 실제 추론" "NOT TESTED" "이 점검은 추론을 실행하지 않는다"

if [ -n "$full" ]; then
  mkdir -p "$SB_ROOT/state"; stamp="$(date +%Y%m%dT%H%M%S)"; ua=(); mapfile -t ua < <(user_args)
  ah=(); [[ "$HOST" =~ ^[0-9.]+$ ]] || ah=(--add-host "$HOST:host-gateway")
  if docker run --rm "${ua[@]}" "${ah[@]}" -v "$TLS:/tls:ro" -v "$(host_path "$SB_ROOT/scripts/tests"):/t:ro" -v "$(host_path "$SB_ROOT/state"):/out" \
       --entrypoint python "$(env_get SB_IMG_FASTAPI)" /t/api_check.py --base "$BASE" --ca /tls/ca.crt --bucket "$b" \
       --state "/out/api-state-$stamp.json" --report "/out/api-report-$stamp.json"; then r V14 "실제 API 통합 검사(--full)" PASS "state/api-report-$stamp.json"
  else r V14 "실제 API 통합 검사(--full)" FAIL "state/api-report-$stamp.json 확인"; fi
else r V14 "실제 API 통합 검사" "NOT TESTED" "--full 로 실행(합성 테스트 계정 생성)"; fi
echo; log "결과: PASS $P / FAIL $F / NOT TESTED $N"
[ "$F" = 0 ]
