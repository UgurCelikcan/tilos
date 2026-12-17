#!/usr/bin/env bash
# Tek giriş noktası: MOK anahtarı (yoksa), hazırlık, mkarchiso ve ISO doğrulaması.
# Normal kullanıcı olarak çalıştırın; mkarchiso gerektiğinde sudo ister.
set -euo pipefail

root="$(cd -- "$(dirname -- "$0")" && pwd)"
key="${root}/keys/iso-MOK.key"
crt="${root}/keys/iso-MOK.crt"
shim_dir="${root}/build/shim/usr/share/guvenos-secureboot"

die() { echo "build.sh: HATA: $*" >&2; exit 1; }

(( EUID != 0 )) || die "root olarak çalıştırmayın; mkarchiso sudo ile çalışır"

if [[ ! -f "$key" || ! -f "$crt" ]]; then
    "${root}/scripts/make-keys.sh"
fi

"${root}/scripts/prepare.sh"

[[ -f "$shim_dir/shimx64.efi" && -f "$shim_dir/mmx64.efi" ]] || die "shim dosyaları yok: $shim_dir"

# mkarchiso profil dizininden çalışmalı: run_before_squashfs.sh ./work altında arar.
# sudo, ortam değişkenlerini sıfırlar; bunları env ile açıkça geçiriyoruz.
cd -- "${root}/build/eos-iso"
sudo env \
    "GUVENOS_MOK_KEY=${key}" \
    "GUVENOS_MOK_CRT=${crt}" \
    "GUVENOS_SHIM_DIR=${shim_dir}" \
    ./mkarchiso -v -w work -o out .

iso="$(ls -t -- out/*.iso 2>/dev/null | head -n1 || true)"
[[ -n "$iso" ]] || die "ISO bulunamadı: ${root}/build/eos-iso/out"
iso="$(cd -- "$(dirname -- "$iso")" && pwd)/$(basename -- "$iso")"

"${root}/scripts/verify-iso.sh" "$iso"
echo "build.sh: ISO hazır: $iso"
