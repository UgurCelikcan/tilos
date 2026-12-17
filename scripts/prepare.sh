#!/usr/bin/env bash
# Derleme ön hazırlığı: sabitlenmiş ISO ve PKGBUILD depolarını alır, patch'leri uygular,
# calamares ile guvenos-secureboot paketlerini derler ve airootfs'e yerleştirir.
# Normal kullanıcı olarak çalıştırın; makepkg root'u reddeder.
set -euo pipefail

root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
build="${root}/build"
iso_dir="${build}/eos-iso"
# shellcheck source=../upstream.lock
. "${root}/upstream.lock"

die() { echo "prepare.sh: HATA: $*" >&2; exit 1; }

(( EUID != 0 )) || die "root olarak çalıştırmayın"
[[ -f /etc/arch-release ]] || die "Arch tabanlı bir sistem gerekli"
command -v pacman-conf >/dev/null || die "pacman-conf yok"
repos="$(pacman-conf --repo-list)"
grep -qx endeavouros <<<"$repos" || die "endeavouros deposu etkin değil"
for t in git makepkg patch bsdtar sbsign sbverify objdump openssl pacstrap arch-chroot mkfs.fat mmd mcopy \
         xorrisofs mksquashfs magick wget sudo findmnt; do
    command -v "$t" >/dev/null || die "eksik araç: $t"
done

mkdir -p -- "$build"

# build/eos-iso içinde bağlı bir şey varsa (yarım kalmış chroot'ta /dev gibi) silmeyi reddeder:
# bağlı bir yoldan silmek ana sistemi bozabilir. findmnt -r yolları \xHH ile kaçırır; çözüyoruz.
remove_iso_tree() {
    local dir="$1" t dec mounted="" foreign
    [[ -e "$dir" ]] || return 0
    while IFS= read -r t; do
        printf -v dec '%b' "$t"
        if [[ "$dec" == "$dir" || "$dec" == "$dir"/* ]]; then
            mounted+="$dec"$'\n'
        fi
    done < <(findmnt -rn -o TARGET)
    if [[ -n "$mounted" ]]; then
        die "$dir altında bağlı bağlantı noktaları var; önce açın ve tekrar deneyin:"$'\n'"$mounted"
    fi
    # work/ dizini sudo ile root olarak oluşmuş olabilir; yalnızca bu dizin silinir.
    foreign="$(find "$dir" -mindepth 1 -maxdepth 2 ! -user "$(id -un)" -print -quit)"
    if [[ -z "$foreign" ]]; then
        rm -rf --one-file-system -- "$dir"
    else
        sudo rm -rf --one-file-system -- "$dir"
    fi
}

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
remove_iso_tree "$iso_dir"
git clone --quiet -- "$ISO_REPO_URL" "$iso_dir"
git -C "$iso_dir" checkout --quiet --detach "$ISO_REPO_COMMIT"

echo "prepare.sh: ISO patch'leri uygulanıyor"
# Yalnızca patches/ düzeyindeki dosyalar; patches/calamares/ ayrı uygulanır.
shopt -s nullglob
iso_patches=("${root}/patches/"*.patch)
shopt -u nullglob
(( ${#iso_patches[@]} > 0 )) || die "ISO patch'i bulunamadı"
for p in "${iso_patches[@]}"; do
    git -C "$iso_dir" apply "$p"
    echo "  uygulandı: $(basename -- "$p")"
done

echo "prepare.sh: PKGBUILD deposu alınıyor (${PKGBUILDS_REPO_COMMIT:0:12})"
pin_repo "$PKGBUILDS_REPO_URL" "$PKGBUILDS_REPO_COMMIT" "${build}/eos-pkgbuilds"

iso_pkgs="${iso_dir}/airootfs/root/packages"
guvenos_pkgs="${iso_dir}/airootfs/usr/share/guvenos/pkg"
# Eski paketler gitmesin; README gibi izlenen dosyalara dokunulmaz.
rm -f -- "${iso_pkgs}/"*.pkg.tar.* "${guvenos_pkgs}/"*.pkg.tar.* 2>/dev/null || true
install -d -- "$iso_pkgs" "$guvenos_pkgs"

# calamares: makepkg -so ile kaynağı açar ve sadece hazırlar, sonra patch uygulanır,
# sonra makepkg -ef ile derlenir. "git apply" burada kullanılmaz: eos-pkgbuilds bir git
# deposu ve git apply, kaynağın bir kısmını sessizce atlayabiliyor. GNU patch kullanılır.
echo "prepare.sh: calamares kaynağı hazırlanıyor"
cal="${build}/eos-pkgbuilds/calamares"
(cd -- "$cal" && rm -rf -- src pkg && rm -f -- calamares-*.pkg.tar.zst && makepkg -so)
shopt -s nullglob
cal_src=("${cal}/src/"calamares-*/)
shopt -u nullglob
(( ${#cal_src[@]} == 1 )) || die "calamares kaynak dizini bulunamadı veya birden fazla"
cal_src="${cal_src[0]%/}"

patch -p1 --batch --forward -d "$cal_src" -i "${root}/patches/calamares/0001-bootloader-only-systemd-boot.patch"
ui="${cal_src}/src/modules/packagechooserq/UEFI.qml"
[[ "$(grep -c '^        visible: false$' "$ui")" == 2 ]] \
    || die "calamares yaması uygulanmadı: $ui içinde iki 'visible: false' bekleniyordu"

echo "prepare.sh: calamares derleniyor"
(cd -- "$cal" && makepkg -ef)
shopt -s nullglob
calamares_pkgs=("${cal}/"calamares-*.pkg.tar.zst)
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
(cd -- "$iso_dir" && ./prepare.sh)

echo "prepare.sh: tamam. Paketler: ${iso_pkgs}"
