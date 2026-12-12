#!/usr/bin/env bash
# One-time setup: creates a self-signed code-signing certificate ("QuickType Local Signing")
# in your login keychain. build-app.sh signs with it automatically when present.
#
# Why: macOS ties the Accessibility permission to the app's code signature. Ad-hoc
# signatures change on every rebuild, so the permission gets lost. A certificate
# signature stays the same, so you grant Accessibility once and it sticks.
#
# Everything stays local: the private key is created on this Mac and never leaves it.
# To remove: open Keychain Access, search "QuickType Local Signing", delete the
# certificate and its private key.
set -euo pipefail

NAME="QuickType Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
OPENSSL=/usr/bin/openssl # macOS LibreSSL: writes .p12 files the keychain can import

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "Signing certificate \"$NAME\" already exists. Nothing to do."
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# Throwaway password only protects the temporary .p12 during import; it is deleted afterwards.
P12_PASS="$("$OPENSSL" rand -hex 16)"

cat > "$TMP/cert.cnf" <<CNF
[ req ]
distinguished_name = dn
x509_extensions = ext
prompt = no
[ dn ]
CN = $NAME
[ ext ]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CNF

echo "==> Creating certificate (valid 10 years)"
"$OPENSSL" req -new -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" 2>/dev/null
"$OPENSSL" pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -name "$NAME" -out "$TMP/id.p12" -passout "pass:$P12_PASS"

echo "==> Importing into login keychain (codesign allowed to use the key)"
security import "$TMP/id.p12" -k "$KEYCHAIN" -P "$P12_PASS" -T /usr/bin/codesign >/dev/null

echo "Done. Created \"$NAME\". Run scripts/build-app.sh --install to sign with it."
