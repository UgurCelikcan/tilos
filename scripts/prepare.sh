#!/usr/bin/env bash
# Derleme ön hazırlığı: sabitlenmiş ISO ve PKGBUILD depolarını alır, patch'leri uygular,
# calamares ile guvenos-secureboot paketlerini derler ve airootfs'e yerleştirir.
# Normal kullanıcı olarak çalıştırın; makepkg root'u reddeder.
set -euo pipefail

root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
build="${root}/build"
# shellcheck source=../upstream.lock
. "${root}/upstream.lock"

die() { echo "prepare.sh: HATA: $*" >&2; exit 1; }

(( EUID != 0 )) || die "root olarak çalıştırmayın"
[[ -f /etc/arch-release ]] || die "Arch tabanlı bir sistem gerekli"
command -v pacman-conf >/dev/null || die "pacman-conf yok"
repos="$(pacman-conf --repo-list)"
grep -qx endeavouros <<<"$repos" || die "endeavouros deposu etkin değil"
for t in git makepkg bsdtar sbsign sbverify objdump openssl pacstrap arch-chroot mkfs.fat mmd mcopy \
         xorrisofs mksquashfs magick wget sudo; do
    command -v "$t" >/dev/null || die "eksik araç: $t"
done

mkdir -p -- "$build"

# Commit'i sabitle: aynı commit zaten varsa yeniden indirme.
pin_repo() {  # URL COMMIT DIZIN
    local url="$1" commit="$2" dir="$3"
    if [[ -d "$dir/.git" ]] && [[ "$(git -C "$dir" rev-parse HEAD 2>/dev/null)" == "$commit" ]]; then
        return 0
    fi
    rm -rf -- "$dir"
    git clone --quiet -- "$url" "$dir"
    git -C "$dir" checkout --quiet --detach "$commit"
}

echo "prepare.sh: ISO deposu alınıyor (${ISO_REPO_COMMIT:0:12})"
# ISO profili her seferinde temiz commit'ten başlar; patch'ler üstüne uygulanır.
rm -rf -- "${build}/eos-iso"
git clone --quiet -- "$ISO_REPO_URL" "${build}/eos-iso"
git -C "${build}/eos-iso" checkout --quiet --detach "$ISO_REPO_COMMIT"

echo "prepare.sh: patch'ler uygulanıyor"
for p in "${root}/patches/"*.patch; do
    git -C "${build}/eos-iso" apply "$p"
    echo "  uygulandı: $(basename -- "$p")"
done

echo "prepare.sh: PKGBUILD deposu alınıyor (${PKGBUILDS_REPO_COMMIT:0:12})"
pin_repo "$PKGBUILDS_REPO_URL" "$PKGBUILDS_REPO_COMMIT" "${build}/eos-pkgbuilds"

iso_pkgs="${build}/eos-iso/airootfs/root/packages"
guvenos_pkgs="${build}/eos-iso/airootfs/usr/share/guvenos/pkg"
# Eski paketler gitmesin; README gibi izlenen dosyalara dokunulmaz.
rm -f -- "${iso_pkgs}/"*.pkg.tar.* "${guvenos_pkgs}/"*.pkg.tar.* 2>/dev/null || true
install -d -- "$iso_pkgs" "$guvenos_pkgs"

# calamares yerel derlenir ve ISO'ya bu dosyadan kurulur. Önce kopyalanmalı: upstream
# prepare.sh, bu paket varsa packages.x86_64 içindeki calamares satırını yorumlar.
echo "prepare.sh: calamares derleniyor"
(cd -- "${build}/eos-pkgbuilds/calamares" && makepkg -sf)
shopt -s nullglob
calamares_pkgs=("${build}/eos-pkgbuilds/calamares/"calamares-*.pkg.tar.zst)
shopt -u nullglob
(( ${#calamares_pkgs[@]} == 1 )) || die "calamares paketi bulunamadı veya birden fazla"
cp -- "${calamares_pkgs[0]}" "$iso_pkgs/"

echo "prepare.sh: guvenos-secureboot derleniyor"
rm -rf -- "${build}/guvenos-secureboot"
cp -a -- "${root}/packages/guvenos-secureboot" "${build}/guvenos-secureboot"
(cd -- "${build}/guvenos-secureboot" && makepkg -sf)
shopt -s nullglob
gpkgs=("${build}/guvenos-secureboot/"guvenos-secureboot-*.pkg.tar.zst)
shopt -u nullglob
(( ${#gpkgs[@]} == 1 )) || die "guvenos-secureboot paketi bulunamadı veya birden fazla"
cp -- "${gpkgs[0]}" "$iso_pkgs/"
cp -- "${gpkgs[0]}" "$guvenos_pkgs/"

# ISO imzalama için shim dosyaları (build.sh GUVENOS_SHIM_DIR olarak kullanır).
rm -rf -- "${build}/shim"
install -d -- "${build}/shim"
bsdtar -xf "${gpkgs[0]}" -C "${build}/shim" usr/share/guvenos-secureboot

echo "prepare.sh: upstream prepare.sh çalıştırılıyor"
(cd -- "${build}/eos-iso" && ./prepare.sh)

echo "prepare.sh: tamam. Paketler: ${iso_pkgs}"
