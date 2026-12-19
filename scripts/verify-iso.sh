#!/usr/bin/env bash
# ISO'nun Secure Boot zincirini ve özel anahtar sızıntısını kontrol eder.
# Kullanım: verify-iso.sh ISO_DOSYASI    (başarısızlıkta sıfırdan farklı çıkar)
set -euo pipefail

iso="${1:-}"
root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
# shellcheck source=../upstream.lock
. "${root}/upstream.lock"
crt="${root}/keys/iso-MOK.crt"

die() { echo "verify-iso.sh: HATA: $*" >&2; exit 1; }
ok() { echo "  tamam: $*"; }

# sfdisk -d çıktısından EFI bölüm satırlarını basar. ISO hem GPT (GUID C12A7328) hem MBR
# (tip ef) etiketiyle gelebilir; ikisi de kabul edilir. Satır sırası korunur.
efi_candidates() {
    grep -Ei 'type=(c12a7328-f81f-11d2-ba4b-00a0c93ec93b|ef)(,|[[:space:]]|$)' || true
}

# Bir sfdisk satırından başlangıç sektörünü ve sektör sayısını ayıklar.
part_start() { sed -E 's/.*start= *([0-9]+).*/\1/' <<<"$1"; }
part_size() { sed -E 's/.*size= *([0-9]+).*/\1/' <<<"$1"; }

# Çekirdek dosya adları: mdir -b tam yol basabilir (::/arch/...), bu yüzden taban adı alınır.
fat_kernel_names() {
    mdir -b -i "$1" "::/arch/boot/x86_64" 2>/dev/null | sed 's|.*/||' | grep '^vmlinuz-' || true
}

[[ -f "$iso" ]] || die "ISO yok: $iso"
[[ -f "$crt" ]] || die "sertifika yok: $crt"
for t in xorriso sfdisk dd mcopy mdir sbverify objdump openssl unsquashfs; do
    command -v "$t" >/dev/null || die "eksik araç: $t"
done

work="$(mktemp -d)"
cleanup() { chmod -R u+w -- "$work" 2>/dev/null || true; rm -rf -- "$work"; }
trap cleanup EXIT
tree="${work}/tree"

echo "ISO ağacı çıkarılıyor..."
xorriso -osirrox on -indev "$iso" -extract / "$tree" >/dev/null 2>&1 || die "ISO ağacı çıkarılamadı"

# EFI bölümü: sfdisk çıktısını değişkene alırız (pipefail ile erken kapanan boru hatası olmasın).
dump="$(sfdisk -d "$iso")"
efi_img="${work}/efiboot.img"
efi_found=0
while IFS= read -r efi_line; do
    [[ -n "$efi_line" ]] || continue
    start="$(part_start "$efi_line")"
    size="$(part_size "$efi_line")"
    dd if="$iso" of="$efi_img" bs=512 skip="$start" count="$size" status=none
    if mdir -i "$efi_img" "::/" >/dev/null 2>&1; then
        efi_found=1
        ok "EFI bölümü okunabilir (başlangıç=${start}, sektör=${size}): $efi_line"
        break
    fi
done < <(efi_candidates <<<"$dump")
(( efi_found )) || die "ISO içinde okunabilir bir EFI bölümü bulunamadı (GPT veya MBR tip ef)"

expected_cer="${work}/expected.cer"
openssl x509 -in "$crt" -outform DER -out "$expected_cer"

list_kernels() {
    if [[ "$1" == tree ]]; then
        (cd -- "$tree" && compgen -G 'arch/boot/x86_64/vmlinuz-*' | sed 's|.*/||' || true)
    else
        fat_kernel_names "$efi_img"
    fi
}

get_tree() { cp -- "${tree}/$1" "$2"; }
get_fat() { mcopy -n -i "$efi_img" "::/$1" "$2"; }

# Bir ortamı (ağaç veya FAT) denetler. $1: etiket, $2: dosya çıkarma fonksiyonu.
check_boot_env() {
    local label="$1" get="$2"
    local tmp="${work}/check-${label}" sigs sections name
    mkdir -- "$tmp"

    # shim: Microsoft'un iki CA'sıyla imzalı olmalı
    "$get" EFI/BOOT/BOOTx64.EFI "${tmp}/BOOTx64.EFI"
    sigs="$(sbverify --list "${tmp}/BOOTx64.EFI")"
    grep -E 'issuer.*Microsoft Corporation UEFI CA 2011' <<<"$sigs" >/dev/null \
        || die "[$label] shim 'Microsoft Corporation UEFI CA 2011' ile imzalı değil"
    grep -E 'issuer.*Microsoft UEFI CA 2023' <<<"$sigs" >/dev/null \
        || die "[$label] shim 'Microsoft UEFI CA 2023' ile imzalı değil"
    ok "[$label] shim iki Microsoft CA ile imzalı"

    # systemd-boot (grubx64.efi): ISO anahtarıyla imzalı ve .sbat bölümü var
    "$get" EFI/BOOT/grubx64.efi "${tmp}/grubx64.efi"
    sbverify --cert "$crt" "${tmp}/grubx64.efi" >/dev/null \
        || die "[$label] grubx64.efi ISO anahtarıyla imzalı değil"
    sections="$(objdump -h "${tmp}/grubx64.efi")"
    grep -q '[[:space:]]\.sbat[[:space:]]' <<<"$sections" || die "[$label] grubx64.efi içinde .sbat yok"
    ok "[$label] grubx64.efi imzalı ve .sbat içeriyor"

    # MokManager ve kayıt sertifikası
    "$get" EFI/BOOT/mmx64.efi "${tmp}/mmx64.efi"
    "$get" EFI/ENROLL-KEY.cer "${tmp}/ENROLL-KEY.cer"
    cmp -s "${tmp}/ENROLL-KEY.cer" "$expected_cer" || die "[$label] ENROLL-KEY.cer ISO sertifikasıyla aynı değil"
    ok "[$label] mmx64.efi ve ENROLL-KEY.cer mevcut"

    # Çekirdekler: ISO anahtarıyla imzalı olmalı
    local found=0
    for name in $(list_kernels "$label"); do
        found=1
        "$get" "arch/boot/x86_64/${name}" "${tmp}/${name}"
        sbverify --cert "$crt" "${tmp}/${name}" >/dev/null \
            || die "[$label] çekirdek ISO anahtarıyla imzalı değil: $name"
        ok "[$label] çekirdek imzalı: $name"
    done
    (( found )) || die "[$label] çekirdek bulunamadı"

    # Kök dizinde shell yok (imzasız UEFI kabuğu Secure Boot'u delerdi)
    if [[ "$label" == tree ]]; then
        leaked="$(find "$tree" -maxdepth 1 -iname 'shellx64.efi' -print -quit)"
        [[ -z "$leaked" ]] || die "[$label] kök dizinde shellx64.efi var"
    else
        mdir -i "$efi_img" "::/shellx64.efi" >/dev/null 2>&1 && die "[$label] kök dizinde shellx64.efi var"
    fi
    ok "[$label] shellx64.efi yok"
}

echo "Ağaç denetleniyor..."
check_boot_env tree get_tree
echo "FAT bölümü denetleniyor..."
check_boot_env fat get_fat

echo "Anahtar sızıntısı taranıyor..."
leaked="$(find "$tree" -name 'iso-MOK.key' -print -quit)"
[[ -z "$leaked" ]] || die "özel anahtar dosyası ISO ağacında: $leaked"
if grep -rl -- '-----BEGIN [A-Z ]*PRIVATE KEY-----' "$tree" >/dev/null 2>&1; then
    die "ISO ağacında özel anahtar içeriği bulundu"
fi
sfs="${tree}/arch/x86_64/airootfs.sfs"
[[ -f "$sfs" ]] || die "airootfs.sfs yok"
listing="$(unsquashfs -no-progress -l "$sfs")"
if grep -E '(^|/)iso-MOK\.key$' <<<"$listing" >/dev/null; then
    die "airootfs.sfs listesinde özel anahtar dosyası var"
fi
ok "özel anahtar yok (ağaç içeriği ve squashfs listesi)"

# İmzasız UEFI yardımcıları (memtest UEFI) olmamalı
if [[ -e "${tree}/boot/memtest86+/memtest.efi" ]]; then
    die "imzasız memtest.efi hâlâ ISO'da"
fi
ok "imzasız UEFI yardımcıları yok"

# Canlı sistem: yerel [tilos] deposu ISO içinde olmalı ve canlı pacman.conf derleme yolunu göstermemeli.
sfs_listing_has() { grep -qE "$1" <<<"$listing"; }
sfs_cat() { unsquashfs -no-progress -cat "$sfs" "$1"; }
sfs_has_file() { sfs_listing_has "(^|/)$1\$"; }
sfs_has_file 'usr/share/tilos/repo/tilos.db.tar.zst' || die "ISO'da /usr/share/tilos/repo/tilos.db.tar.zst yok"
ok "yerel [tilos] deposu ISO içinde"
sfs_has_file "usr/share/tilos/repo/yay-bin-${YAY_VERSION}-x86_64.pkg.tar.zst" \
    || die "ISO'da yay-bin-${YAY_VERSION} paketi yok"
ok "yay-bin paketi ISO içindeki [tilos] deposunda"
desk_ver="$(sed -n 's/^pkgver=//p' "${root}/packages/tilos-desktop/PKGBUILD")-$(sed -n 's/^pkgrel=//p' "${root}/packages/tilos-desktop/PKGBUILD")"
sfs_has_file "usr/share/tilos/repo/tilos-desktop-${desk_ver}-any.pkg.tar.zst" \
    || die "ISO'da tilos-desktop-${desk_ver} paketi yok"
ok "tilos-desktop paketi ISO içindeki [tilos] deposunda (canlı paket listesinde değil)"
live_conf="$(sfs_cat etc/pacman.conf)"
grep -q '^Server = file:///usr/share/tilos/repo$' <<<"$live_conf" \
    || die "canlı pacman.conf [tilos] yolu ISO içi yol değil"
live_active="$(grep -v '^[[:space:]]*#' <<<"$live_conf" || true)"
if grep -q '/home/' <<<"$live_active"; then
    die "canlı pacman.conf derleme makinesinin yolunu içeriyor"
fi
ok "canlı pacman.conf [tilos] yolu ISO içi"
for f in usr/bin/tilos-sb-sync usr/bin/tilos-gpu usr/bin/tilos-cpu usr/bin/tilos-btrfs usr/bin/tilos-post-install usr/local/bin/kur \
         usr/lib/initcpio/post/99-tilos-sign; do
    sfs_has_file "$f" || die "ISO'da $f yok"
done
ok "TILOS komutları ISO içinde"

echo "Tüm kontroller geçti: $iso"
