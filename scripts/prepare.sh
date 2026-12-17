#!/usr/bin/env bash
# Derleme hazırlığı: archiso'yu sabit commit'te alır, yamaları ve overlay'i uygular,
# GuvenOS paketlerini derleyip yerel [guvenos] deposunu kurar.
# Normal kullanıcı olarak çalıştırın; makepkg root'u reddeder.
set -euo pipefail

root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
build="${root}/build"
archiso_dir="${build}/archiso"
profile="${archiso_dir}/configs/releng"
repo="${build}/repo"
pkgs="${build}/pkgs"
# shellcheck source=../upstream.lock
. "${root}/upstream.lock"

die() { echo "prepare.sh: HATA: $*" >&2; exit 1; }
say() { echo "prepare.sh: $*"; }

(( EUID != 0 )) || die "root olarak çalıştırmayın"
[[ -f /etc/arch-release ]] || die "Arch tabanlı bir sistem gerekli"
for t in git makepkg patch bsdtar sbsign sbverify objdump openssl pacstrap arch-chroot mkfs.fat mmd mcopy \
         xorrisofs mksquashfs sudo findmnt repo-add pacman-conf; do
    command -v "$t" >/dev/null || die "eksik araç: $t"
done

# build/ içinde bağlı bir şey varsa silmeyi reddeder: bağlı bir yoldan silmek ana sistemi bozabilir.
# findmnt -r yolları \xHH ile kaçırır; çözüyoruz.
remove_build_tree() {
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
    # mkarchiso'nun work dizini sudo ile root olarak oluşmuş olabilir.
    foreign="$(find "$dir" -mindepth 1 -maxdepth 3 ! -user "$(id -un)" -print -quit)"
    if [[ -z "$foreign" ]]; then
        rm -rf --one-file-system -- "$dir"
    else
        sudo rm -rf --one-file-system -- "$dir"
    fi
}

mkdir -p -- "$build"
say "eski derleme ağacı temizleniyor"
remove_build_tree "$build"
mkdir -p -- "$build"

say "archiso ${ARCHISO_TAG} alınıyor (${ARCHISO_COMMIT:0:12})"
git clone --quiet -- "$ARCHISO_REPO_URL" "$archiso_dir"
git -C "$archiso_dir" checkout --quiet --detach "$ARCHISO_COMMIT"

say "yamalar uygulanıyor"
shopt -s nullglob
patches=("${root}/patches/"*.patch)
shopt -u nullglob
(( ${#patches[@]} > 0 )) || die "yama bulunamadı"
for p in "${patches[@]}"; do
    git -C "$archiso_dir" apply "$p"
    say "  uygulandı: $(basename -- "$p")"
done

say "overlay kopyalanıyor"
cp -a -- "${root}/overlay/." "$profile/"

say "GuvenOS paketleri derleniyor"
install -d -- "$repo" "$pkgs"
guvenos_pkgs=(guvenos-secureboot guvenos-gpu guvenos-shell)
for name in "${guvenos_pkgs[@]}"; do
    src="${root}/packages/${name}"
    [[ -f "${src}/PKGBUILD" ]] || die "PKGBUILD yok: $src"
    rm -rf -- "${pkgs:?}/${name}"
    cp -a -- "$src" "${pkgs}/${name}"
    (cd -- "${pkgs}/${name}" && makepkg -sf --noconfirm)
    shopt -s nullglob
    built=("${pkgs}/${name}/${name}"-*.pkg.tar.zst)
    shopt -u nullglob
    (( ${#built[@]} == 1 )) || die "${name} paketi bulunamadı veya birden fazla"
    cp -- "${built[0]}" "$repo/"
done
rm -f -- "$repo"/guvenos.db* "$repo"/guvenos.files*
shopt -s nullglob
pkgfiles=("$repo"/*.pkg.tar.zst)
shopt -u nullglob
repo-add --quiet "$repo/guvenos.db.tar.zst" "${pkgfiles[@]}"

# ISO imzalama için shim dosyaları (build.sh GUVENOS_SHIM_DIR olarak kullanır).
install -d -- "${build}/shim"
shopt -s nullglob
secure_pkg=("$repo"/guvenos-secureboot-*.pkg.tar.zst)
shopt -u nullglob
bsdtar -xf "${secure_pkg[0]}" -C "${build}/shim" usr/share/guvenos-secureboot

say "[guvenos] deposu ayarlanıyor"
# pacstrap (derleme) yerel depoyu build/repo üzerinden alır; ISO içindeki kopya yolu farklıdır.
profile_conf_section() {  # YOL
    printf '\n[guvenos]\nSigLevel = Optional TrustAll\nServer = file://%s\n' "$1"
}
profile_conf_section "$repo" >> "$profile/pacman.conf"
# Canlı sistemde yol /usr/share/guvenos/repo olur; kurulum bu yolu pacstrap'ta kullanır.
install -d -- "$profile/airootfs/usr/share/guvenos/repo"
cp -a -- "$repo/." "$profile/airootfs/usr/share/guvenos/repo/"
install -d -- "$profile/airootfs/etc"
cp -- "$profile/pacman.conf" "$profile/airootfs/etc/pacman.conf"
# Canlı /etc/pacman.conf'ta [guvenos] yolu ISO içi kopyayı gösterir; derleme yolu değil.
sed -i -- "s|^Server = file://${repo}\$|Server = file:///usr/share/guvenos/repo|" "$profile/airootfs/etc/pacman.conf"
grep -q '^Server = file:///usr/share/guvenos/repo$' "$profile/airootfs/etc/pacman.conf" \
    || die "canlı pacman.conf yolu ayarlanamadı"

say "tamam. Profil: ${profile}"
