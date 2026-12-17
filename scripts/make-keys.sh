#!/usr/bin/env bash
# ISO için MOK anahtarı üretir: keys/iso-MOK.{key,crt,cer}.
# Özel anahtar yalnızca bu makinede kalır; ISO'ya, pakete ya da git'e girmez.
set -euo pipefail

# Git Bash, /CN= gibi argümanları Windows yoluna çevirir; bu değişken bunu kapatır (Linux'ta etkisiz).
export MSYS_NO_PATHCONV=1

root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
keydir="${root}/keys"

command -v openssl >/dev/null || { echo "Hata: openssl gerekli." >&2; exit 1; }

mkdir -p -- "$keydir"
cd -- "$keydir"

for f in iso-MOK.key iso-MOK.crt iso-MOK.cer; do
    if [[ -e "$f" ]]; then
        echo "Hata: ${keydir}/${f} zaten var; üzerine yazılmıyor." >&2
        exit 1
    fi
done

umask 077
chmod 0700 -- .

# Geçici dosyalar göreli yolda tutulur: Windows'taki openssl MSYS /tmp yollarını açamaz.
work=".work.$$"
mkdir -- "$work"
trap 'rm -rf -- "$work"' EXIT

# Kod imzalama sertifikası: CA değil, yalnızca codeSigning.
# Modül imzalama EKU'su (1.3.6.1.4.1.2312.16.1.2) bilerek yok.
cat > "$work/ext.cnf" <<'EOF'
[v3_mok]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = codeSigning
subjectKeyIdentifier = hash
EOF

openssl req -new -newkey rsa:2048 -nodes -keyout iso-MOK.key -out "$work/req.csr" \
    -subj "/CN=GuvenOS ISO Secure Boot MOK"
chmod 0600 -- iso-MOK.key

openssl x509 -req -in "$work/req.csr" -signkey iso-MOK.key -sha256 -days 3650 \
    -set_serial "0x$(openssl rand -hex 8)" -extfile "$work/ext.cnf" -extensions v3_mok \
    -out iso-MOK.crt
openssl x509 -in iso-MOK.crt -outform DER -out iso-MOK.cer
chmod 0600 -- iso-MOK.crt iso-MOK.cer

# Doğrulama: codeSigning var, modül imzalama EKU'su yok, CA değil.
text="$(openssl x509 -in iso-MOK.crt -noout -text)"
grep -q 'Code Signing' <<<"$text" || { echo "Hata: codeSigning EKU yok." >&2; exit 1; }
if grep -q '1\.3\.6\.1\.4\.1\.2312\.16\.1\.2' <<<"$text"; then
    echo "Hata: modül imzalama EKU'su bulundu." >&2
    exit 1
fi
grep -q 'CA:FALSE' <<<"$text" || { echo "Hata: CA:FALSE yok." >&2; exit 1; }

echo "Tamam: ${keydir}/iso-MOK.key (özel, gizli tutun), iso-MOK.crt, iso-MOK.cer"
