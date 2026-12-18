#!/usr/bin/env bash
# tilos-btrfs için sahte bağlantı tablosu, oturum ve çekirdek dizinleriyle beklenen çıktıyı denetler.
# Gerçek btrfs, pacman, snapper veya systemctl komutu çalıştırılmaz; geçici dizin dışına yazılmaz.
set -euo pipefail
here="$(cd -- "$(dirname -- "$0")" && pwd)"
T="${here}/../../packages/tilos-btrfs/tilos-btrfs"
fake="${here}/fake-installed.sh"
fail=0
before=0
AD=""
out=""
rc=0

work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

# Test ortamı: sorular ve sonuçlar değişkenlerle seçilir. Değişkenler run'dan önce ayarlanır.
MOUNTS=""
FSTYPE="btrfs"
SESS="$work/sessions-yok"
INST=""
EUIDV=1000
UNAME="6.1.0-test"
CONF="$work/snapper-yok"
ROOTV=""

mkdir -p "$work/sessions-yok" "$work/sessions-gui" "$work/modules/6.1.0-test"
printf "linux\n" > "$work/modules/6.1.0-test/pkgbase"; : > "$work/modules/6.1.0-test/vmlinuz"; mkdir -p "$work/boot"
: > "$work/sessions-yok/.gitkeep"
: > "$work/sessions-gui/tilos.desktop"
: > "$work/modules/6.1.0-test/.keep"
mkdir -p "$work/snapper-ok"
: > "$work/snapper-ok/root"

# Bağlantı tabloları (TARGET FSTYPE KAYNAK SEÇENEKLER). Anlık görüntü hedefi $work/snap.
MOUNTS_AT="$work/mounts-at"
cat > "$MOUNTS_AT" <<EOF
/ btrfs /dev/vda2[/@] rw,relatime,compress=zstd:3,subvolid=256,subvol=/@
EOF
MOUNTS_TOP="$work/mounts-top"
cat > "$MOUNTS_TOP" <<EOF
/ btrfs /dev/vda2[/] rw,relatime,subvolid=5,subvol=/
EOF
MOUNTS_AYRI="$work/mounts-ayri"
cat > "$MOUNTS_AYRI" <<EOF
/ btrfs /dev/vda2[/@] rw,relatime,compress=zstd:3,subvolid=256,subvol=/@
$work/snap btrfs /dev/vda2[/@snapshots] rw,relatime,compress=zstd:3,subvolid=257,subvol=/@snapshots
/home btrfs /dev/vda2[/@home] rw,relatime,compress=zstd:3,subvolid=258,subvol=/@home
EOF

# run ARGÜMANLAR: tilos-btrfs'i test ortamında çalıştırır; çıktı out'ta, çıkış kodu rc'de.
run() {
    rc=0
    out="$(env -u TILOS_BTRFS_ROOT_SUBVOL \
        ${ROOTV:+TILOS_BTRFS_ROOT_SUBVOL=$ROOTV} \
        TILOS_BTRFS_FSTYPE="$FSTYPE" \
        TILOS_BTRFS_MOUNTS_FILE="$MOUNTS" \
        TILOS_BTRFS_SNAPPER_DIR="$CONF" \
        TILOS_BTRFS_SNAP_DIR="$work/snap" \
        TILOS_BTRFS_STATE_DIR="$work/state" \
        TILOS_BTRFS_SESSIONS_DIR="$SESS" \
        TILOS_BTRFS_MODULES_DIR="$work/modules" \
        TILOS_BTRFS_BOOT_DIR="$work/boot" \
        TILOS_BTRFS_UNAME="$UNAME" \
        TILOS_BTRFS_EUID="$EUIDV" \
        TILOS_INSTALLED_CMD="$fake" \
        TILOS_FAKE_INSTALLED="$INST" \
        "$T" "$@" </dev/null 2>&1)" || rc=$?
}

begin() { AD="$1"; before=$fail; }
end() { if (( fail == before )); then echo "ok   $AD"; fi; }
want_text() { grep -qF -- "$1" <<<"$out" || { echo "FAIL ${AD}: beklenen metin yok: $1"; fail=1; }; }
want_absent() { if grep -qF -- "$1" <<<"$out"; then echo "FAIL ${AD}: olmaması gereken metin var: $1"; fail=1; fi; }
want_rc() { [[ "$rc" == "$1" ]] || { echo "FAIL ${AD}: çıkış kodu $rc, beklenen $1"; fail=1; }; }
want_empty() { [[ -z "$out" ]] || { echo "FAIL ${AD}: çıktı boş olmalı: $out"; fail=1; }; }

# ---- Kök dosya sistemi btrfs değil ----
begin "ext4-kok-yapilacak-yok"
MOUNTS="$MOUNTS_AT"; FSTYPE="ext4"
run --list
want_rc 0
want_text "btrfs değil; yapılacak bir şey yok"
end

# ---- Çalıştırılacak komutlar (deneme) ----
FSTYPE="btrfs"; MOUNTS="$MOUNTS_AT"; SESS="$work/sessions-yok"; INST=""; CONF="$work/snapper-yok"; EUIDV=1000; ROOTV=""

begin "btrfs-masaustu-yok"
run --dry-run
want_rc 0
want_text "pacman -S --needed --noconfirm snapper snap-pac"
want_absent "btrfs-assistant"
want_text "snapper --no-dbus -c root create-config /"
want_text "systemctl enable --now snapper-timeline.timer snapper-cleanup.timer"
end

begin "btrfs-masaustu-var"
SESS="$work/sessions-gui"
run --dry-run
want_rc 0
want_text "pacman -S --needed --noconfirm snapper snap-pac btrfs-assistant"
SESS="$work/sessions-yok"
end

begin "gui-bayragi-masaustu-olmadan"
run --dry-run --gui
want_rc 0
want_text "pacman -S --needed --noconfirm snapper snap-pac btrfs-assistant"
end

begin "hepsi-kurulu-pacman-yok"
INST="snapper snap-pac"
run --dry-run
want_rc 0
want_absent "pacman -S"
want_text "Gerekli paketler zaten kurulu."
INST=""
end

begin "kok-at-degil-reddedilir"
MOUNTS="$MOUNTS_TOP"
run --dry-run
want_rc 1
want_text "kök alt birimi @ değil"
want_absent "pacman -S"
MOUNTS="$MOUNTS_AT"
end

begin "kok-alt-birimi-ortam-degiskeni-reddedilir"
ROOTV="@foo"
run --dry-run
want_rc 1
want_text "kök alt birimi @ değil"
ROOTV=""
end

begin "deneme-hicbir-sey-degistirmez"
rm -rf -- "$work/state" "$work/snapper-yok"
run --dry-run
want_rc 0
want_text "Deneme (--dry-run): hiçbir şey değiştirilmedi."
if [[ -e "$work/state" || -e "$work/snapper-yok" ]]; then echo "FAIL ${AD}: deneme dosya oluşturdu"; fail=1; fi
end

begin "onaysiz-iptal"
EUIDV=0
run
want_rc 0
want_text "İptal edildi. Değişiklik yapılmadı."
if [[ -e "$work/state" ]]; then echo "FAIL ${AD}: iptalde işaret oluştu"; fail=1; fi
EUIDV=1000
end

begin "root-olmadan-uygulama-reddedilir"
run
want_rc 1
want_text "root olarak çalıştırın"
end

begin "mevcut-snapper-yapilandirmasi"
CONF="$work/snapper-ok"; MOUNTS="$MOUNTS_AYRI"
run --dry-run
want_rc 0
want_absent "-c root create-config"
want_text "zaten üst düzey @snapshots"
want_text "-c home create-config /home"
CONF="$work/snapper-yok"; MOUNTS="$MOUNTS_AT"
end

begin "ayri-layout-iç-ice-degil"
MOUNTS="$MOUNTS_AYRI"; CONF="$work/snapper-ok"
run --dry-run
want_rc 0
want_absent "btrfs subvolume delete"
want_text "zaten üst düzey @snapshots"
MOUNTS="$MOUNTS_AT"; CONF="$work/snapper-yok"
end

# ---- Durum ----
begin "durum-listesi"
run --list
want_rc 0
want_text "Kök alt birimi (subvolume): @"
want_text "/.snapshots: yok"
want_text "Yalnızca durum (--list): hiçbir şey değiştirilmedi."
end

# ---- Paket kurulumu (archinstall sonrası) ----
begin "install-packages-plan"
run --dry-run --install-packages
want_rc 0
want_text "pacman -S --needed --noconfirm snapper snap-pac"
want_text "systemctl enable tilos-btrfs-ilk-kurulum.service tilos-btrfs-cekirdek.service"
end

begin "install-packages-btrfs-degil"
FSTYPE="ext4"
run --install-packages --yes
want_rc 0
want_text "btrfs değil; yapılacak bir şey yok"
want_absent "pacman"
FSTYPE="btrfs"
end

# ---- Geri alma ----
begin "geri-al-@snapshots-yok-reddedilir"
EUIDV=0
run --geri-al 3
want_rc 1
want_text "@snapshots"
EUIDV=1000
end

begin "geri-al-numara-gerekir"
EUIDV=0
run --geri-al abc
want_rc 1
want_text "snapper numarası"
EUIDV=1000
end

# ---- Çekirdek uyumu ----
begin "cekirdek-uyumlu-sessiz"
UNAME="6.1.0-test"
run --cekirdek-denetle
want_rc 0
want_empty
end

begin "cekirdek-uyumsuz-deneme"
UNAME="9.9.9-yok"
run --dry-run --cekirdek-denetle
want_rc 0
want_text "mkinitcpio -P"
want_text "install -Dm644"
want_text "tilos-sb-sync --if-configured"
UNAME="6.1.0-test"
end

if [[ "$fail" == 0 ]]; then
    echo "tüm tilos-btrfs testleri geçti"
fi
exit "$fail"
