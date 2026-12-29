#!/bin/sh
# Chạy một lần: tạo chứng chỉ ký mã riêng trên máy để macOS giữ quyền của app qua các lần build.
set -eu
NAME="VoiceTyper Local Signing"
if security find-certificate -c "$NAME" >/dev/null 2>&1; then echo "Đã có chứng chỉ: $NAME"; exit 0; fi
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT   # khoá riêng không để lại trên đĩa
cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
PASS=$(/usr/bin/openssl rand -hex 16)
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.cnf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12" -passout "pass:$PASS"
security import "$TMP/id.p12" -P "$PASS" -T /usr/bin/codesign
echo "Đã tạo chứng chỉ: $NAME"
