#!/usr/bin/env bash
# Tek giriş noktası: MOK anahtarı (yoksa), hazırlık, mkarchiso ve ISO doğrulaması.
# Normal kullanıcı olarak çalıştırın; mkarchiso gerektiğinde sudo ister.
set -euo pipefail

root="$(cd -- "$(dirname -- "$0")" && pwd)"
key="${root}/keys/iso-MOK.key"
crt="${root}/keys/iso-MOK.crt"
build="${root}/build"
shim_dir="${build}/shim/usr/share/guvenos-secureboot"
profile="${build}/archiso/configs/releng"
mkarchiso="${build}/archiso/archiso/mkarchiso"
work="${build}/work"
out="${root}/out"

die() { echo "build.sh: HATA: $*" >&2; exit 1; }

(( EUID != 0 )) || die "root olarak çalıştırmayın; mkarchiso sudo ile çalışır"

if [[ ! -f "$key" || ! -f "$crt" ]]; then
    "${root}/scripts/make-keys.sh"
fi

"${root}/scripts/prepare.sh"

[[ -f "$shim_dir/shimx64.efi" && -f "$shim_dir/mmx64.efi" ]] || die "shim dosyaları yok: $shim_dir"
[[ -x "$mkarchiso" ]] || die "mkarchiso yok: $mkarchiso"

install -d -- "$out"
label_date="$(date +%Y%m%d-%H%M)"
# sudo ortam değişkenlerini sıfırlar; imzalama değişkenlerini env ile açıkça geçiriyoruz.
sudo env \
    "GUVENOS_MOK_KEY=${key}" \
    "GUVENOS_MOK_CRT=${crt}" \
    "GUVENOS_SHIM_DIR=${shim_dir}" \
    "$mkarchiso" -v -w "$work" -o "$out" "$profile"
sudo chown -R "$(id -u):$(id -g)" -- "$out"

iso="$(ls -t -- "$out"/*.iso 2>/dev/null | head -n1 || true)"
[[ -n "$iso" ]] || die "ISO bulunamadı: $out"
echo "build.sh: derleme zamanı damgası: ${label_date}"

"${root}/scripts/verify-iso.sh" "$iso"
echo "build.sh: ISO hazır: $iso"
