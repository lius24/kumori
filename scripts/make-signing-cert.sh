#!/bin/zsh
# Creates a self-signed code-signing certificate "Orbit Local Signing" in the login keychain (once).
# A stable signature keeps macOS permission grants (e.g. Automation → Word) valid across rebuilds.
set -euo pipefail
# The name predates the rename to Kumori (2026-12-07); the certificate already in the keychain carries it.
NAME="Orbit Local Signing"
if security find-certificate -c "$NAME" >/dev/null 2>&1; then
  echo "'$NAME' already exists — nothing to do."; exit 0
fi
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
PASS=$(uuidgen)
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$NAME" \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" \
  -addext "basicConstraints=critical,CA:false" -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
  -passout "pass:$PASS" -out "$TMP/kumori.p12"
security import "$TMP/kumori.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$PASS" -T /usr/bin/codesign
echo "created '$NAME'"
