#!/bin/sh
# 사설 CA + 서버 인증서 생성(컨테이너 안에서 openssl 로 실행 — scripts/tls-init.sh|ps1 가 호출).
#   /tls/ca.key, ca.crt      : 사설 CA(있으면 재사용 — 다시 만들면 이미 설치한 APK·브라우저 신뢰가 깨진다)
#   /tls/server.key, server.crt : tls-proxy 용 서버 인증서. SAN = SB_PUBLIC_HOST + localhost + 127.0.0.1 + 10.0.2.2(+ SB_TLS_EXTRA_SANS)
#   SAN 에 SB_PUBLIC_HOST 가 없거나 30일 안에 만료되면(또는 SB_TLS_FORCE_SERVER=1) 서버 인증서만 다시 발급한다.
# 개인키는 /tls 밖으로 나가지 않는다(저장소 커밋·업로드 금지 — .gitignore 의 tls/).
# 원본: ops/portable/scripts/tls/gen-certs.sh (+ Windows 에서 chmod 실패를 경고로 처리)
set -eu
umask 077
D=/tls
HOST="${SB_PUBLIC_HOST:?SB_PUBLIC_HOST 필요}"
EXTRA="${SB_TLS_EXTRA_SANS:-}"
CA_DAYS="${SB_TLS_CA_DAYS:-3650}"
SERVER_DAYS="${SB_TLS_SERVER_DAYS:-825}"

is_ip() { echo "$1" | awk -F. 'NF==4 { for (i=1;i<=4;i++) if ($i !~ /^[0-9]+$/ || $i > 255) exit 1; exit 0 } { exit 1 }'; }
san_of() { if is_ip "$1"; then echo "IP:$1"; else echo "DNS:$1"; fi; }

SAN="$(san_of "$HOST"),DNS:localhost,IP:127.0.0.1,IP:10.0.2.2"
OLD_IFS=$IFS; IFS=','
for h in $EXTRA; do h=$(echo "$h" | tr -d ' '); [ -n "$h" ] && SAN="$SAN,$(san_of "$h")"; done
IFS=$OLD_IFS

if [ -s "$D/ca.key" ] && [ -s "$D/ca.crt" ]; then
  echo "[tls] 기존 CA 재사용: $(openssl x509 -in "$D/ca.crt" -noout -subject -enddate | tr '\n' ' ')"
else
  echo "[tls] 사설 CA 생성(${CA_DAYS}일)"
  openssl req -x509 -new -newkey rsa:3072 -nodes -sha256 -days "$CA_DAYS" \
    -keyout "$D/ca.key" -out "$D/ca.crt" \
    -subj "/O=StudyBridge Portable/CN=StudyBridge Portable Local CA" \
    -addext "basicConstraints=critical,CA:TRUE,pathlen:0" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" \
    -addext "subjectKeyIdentifier=hash" 2>/dev/null
fi

need=1
if [ -s "$D/server.crt" ] && [ -s "$D/server.key" ] && [ "${SB_TLS_FORCE_SERVER:-0}" != 1 ]; then
  cur="$(openssl x509 -in "$D/server.crt" -noout -ext subjectAltName 2>/dev/null | tr -d ' \n' | sed 's/IPAddress:/IP:/g; s/^X509v3SubjectAlternativeName://')"
  want="$(echo "$SAN" | tr -d ' ')"
  if [ "$cur" = "$want" ] && openssl x509 -in "$D/server.crt" -noout -checkend 2592000 >/dev/null \
     && openssl verify -CAfile "$D/ca.crt" "$D/server.crt" >/dev/null 2>&1; then
    need=0
    echo "[tls] 서버 인증서 유지(SAN 동일·30일 이상 유효·CA 검증 OK)"
  else
    echo "[tls] 서버 인증서 재발급 필요(SAN 변경/만료 임박/CA 불일치) — 이전: ${cur:-없음}"
  fi
fi

if [ "$need" = 1 ]; then
  echo "[tls] 서버 인증서 발급(${SERVER_DAYS}일) SAN=$SAN"
  cfg="$D/.server.cnf"
  printf '%s\n' "basicConstraints=critical,CA:FALSE" "keyUsage=critical,digitalSignature,keyEncipherment" \
    "extendedKeyUsage=serverAuth" "subjectAltName=$SAN" "subjectKeyIdentifier=hash" "authorityKeyIdentifier=keyid" > "$cfg"
  openssl req -new -newkey rsa:2048 -nodes -sha256 -keyout "$D/server.key" -out "$D/server.csr" \
    -subj "/O=StudyBridge Portable/CN=$HOST" 2>/dev/null
  openssl x509 -req -in "$D/server.csr" -CA "$D/ca.crt" -CAkey "$D/ca.key" -CAcreateserial \
    -days "$SERVER_DAYS" -sha256 -extfile "$cfg" -out "$D/server.crt" 2>/dev/null
  rm -f "$D/server.csr" "$cfg"
fi

# Windows 바인드 마운트에서 Windows 쪽이 만든 파일(예: 기존 CA 를 복사해 넣은 경우)은 chmod 가 거부된다 → 경고만(폴더 접근 권한으로 보호)
chmod 600 "$D/ca.key" "$D/server.key" 2>/dev/null || echo "[tls] 경고: 개인키 권한 변경 불가(Windows 바인드 마운트) — tls 폴더를 다른 사용자가 읽지 못하게 유지"
chmod 644 "$D/ca.crt" "$D/server.crt" 2>/dev/null || true
openssl verify -CAfile "$D/ca.crt" "$D/server.crt"
echo "[tls] server: $(openssl x509 -in "$D/server.crt" -noout -subject -enddate | tr '\n' ' ')"
echo "[tls] SAN   : $(openssl x509 -in "$D/server.crt" -noout -ext subjectAltName | tail -1 | tr -s ' ')"
echo "[tls] CA SHA-256 지문: $(openssl x509 -in "$D/ca.crt" -noout -fingerprint -sha256 | cut -d= -f2)"
