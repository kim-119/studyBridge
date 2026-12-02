#!/usr/bin/env bash
# 서버 주소(IP/도메인) 감지·변경 — 웹·Android·presigned 파일 URL·TLS 인증서가 한 주소(SB_PUBLIC_HOST)를 쓴다.
#   scripts/server-host.sh detect                 # 이 PC 의 기본 경로(인터넷 방향) IPv4 와 후보 목록
#   scripts/server-host.sh show                   # 현재 설정
#   scripts/server-host.sh set auto|<IP|도메인> [--bind <IP>|0.0.0.0|127.0.0.1]
# set 이 하는 일: .env(SB_PUBLIC_HOST·SB_HTTPS_BIND) 백업 후 변경 → 서버 인증서만 재발급(CA 유지) → spring·tls-proxy 재생성/재시작
#               → 헬스체크. 데이터(DB·MinIO 파일·모델)는 건드리지 않는다. Android 앱은 주소가 APK 에 들어가므로 rebuild-android 필요.
set -euo pipefail
. "$(dirname "$0")/lib/common.sh"

detect_ip() {
  if command -v ip >/dev/null 2>&1; then
    ip route get 1.1.1.1 2>/dev/null | awk '{for (i = 1; i <= NF; i++) if ($i == "src") { print $(i + 1); exit }}'
  elif command -v powershell.exe >/dev/null 2>&1; then
    powershell.exe -NoProfile -Command "(Get-NetIPConfiguration | Where-Object { \$_.IPv4DefaultGateway -ne \$null -and \$_.NetAdapter.Status -eq 'Up' } | Select-Object -First 1).IPv4Address.IPAddress" | tr -d '\r'
  fi
}
candidates() {
  if command -v ip >/dev/null 2>&1; then
    ip -4 -o addr show | awk '$2 !~ /^(lo|docker|br-|veth|virbr)/ {split($4, a, "/"); print $2, a[1]}'
  elif command -v powershell.exe >/dev/null 2>&1; then
    powershell.exe -NoProfile -Command "Get-NetIPAddress -AddressFamily IPv4 | Where-Object { \$_.IPAddress -notlike '127.*' -and \$_.IPAddress -notlike '169.254*' } | ForEach-Object { \$_.InterfaceAlias + ' ' + \$_.IPAddress }" | tr -d '\r'
  fi
}
is_ip() { echo "$1" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; }

cmd="${1:-}"; shift || true
case "$cmd" in
  detect)
    ip_now="$(detect_ip)"
    log "기본 경로 IPv4(권장): ${ip_now:-<감지 실패>}"
    log "후보(인터페이스 IP):"; candidates | sed 's/^/    /' >&2
    echo "${ip_now}"
    ;;
  show)
    log "SB_PUBLIC_HOST=$(env_get SB_PUBLIC_HOST)  SB_HTTPS_BIND=$(env_get SB_HTTPS_BIND)  SB_HTTPS_PORT=$(env_get SB_HTTPS_PORT)"
    [ -f "$PORTABLE_DIR/tls/server.crt" ] && log "인증서 SAN: $(openssl x509 -in "$PORTABLE_DIR/tls/server.crt" -noout -ext subjectAltName 2>/dev/null | tail -1 | tr -s ' ')"
    ;;
  set)
    target="${1:?사용법: server-host.sh set auto|<IP|도메인> [--bind IP]}"; shift
    bind=""
    while [ $# -gt 0 ]; do case "$1" in --bind) bind="$2"; shift 2 ;; *) die "알 수 없는 인자: $1" ;; esac; done
    if [ "$target" = auto ]; then
      target="$(detect_ip)"; [ -n "$target" ] || die "IP 자동 감지 실패 — 'server-host.sh set <IP>' 로 직접 지정(확인: ipconfig / ip -4 addr)"
    fi
    echo "$target" | grep -Eq '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$' || die "주소 형식 오류: $target"
    [ -n "$bind" ] || { if is_ip "$target"; then bind="$target"; else bind="0.0.0.0"; fi; }
    old="$(env_get SB_PUBLIC_HOST)"
    log "서버 주소 변경: ${old:-<없음>} → $target (HTTPS 바인드 $bind)"
    set_env_kv SB_PUBLIC_HOST "$target"
    set_env_kv SB_HTTPS_BIND "$bind"
    "$PORTABLE_DIR/scripts/tls-init.sh"
    load_env
    log "spring(presigned 공개 주소)·tls-proxy(바인드·인증서) 반영"
    compose up -d --wait spring
    compose up -d --force-recreate --wait tls-proxy   # 바인드 주소 + bind-mount 인증서 재로드, healthy 까지 대기
    "$PORTABLE_DIR/scripts/healthcheck.sh" || warn "헬스체크 경고 — RECOVERY.md #10"
    log "완료. 웹: https://$target:${SB_HTTPS_PORT:-8443}/  — Android 앱은 새 주소로 다시 빌드해야 한다: scripts/rebuild-android.sh"
    log "다른 기기에서 접속하려면 OS 방화벽에서 TCP ${SB_HTTPS_PORT:-8443} 인바운드 허용(스크립트는 방화벽을 바꾸지 않는다)"
    ;;
  *) sed -n '2,8p' "$0"; exit 2 ;;
esac
