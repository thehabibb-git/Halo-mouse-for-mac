#!/bin/zsh
# Creates a self-signed code-signing certificate, "Halo Local Signing", in your login keychain.
# build.sh signs Halo with it, so macOS keeps Halo's Accessibility permission across rebuilds.
# It never leaves your Mac. Remove it in Keychain Access → login → My Certificates.
set -e
NAME="Halo Local Signing"
if security find-identity -p codesigning 2>/dev/null | grep -q "\"$NAME\""; then
  echo "\"$NAME\" is already in your keychain."; exit 0
fi
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT; umask 077
cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name = dn
prompt = no
x509_extensions = ext
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TMP/key.pem" -out "$TMP/cert.pem" \
  -days 3650 -config "$TMP/cert.cnf" 2>/dev/null
PW=$(/usr/bin/openssl rand -hex 16)
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
  -out "$TMP/cert.p12" -passout pass:"$PW"
security import "$TMP/cert.p12" -k ~/Library/Keychains/login.keychain-db -P "$PW" -T /usr/bin/codesign
echo "Added \"$NAME\" to your login keychain. Run ./build.sh --install."
