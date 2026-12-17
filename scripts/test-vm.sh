#!/usr/bin/env bash
# ISO'yu Secure Boot açık bir QEMU sanal makinesinde açar. 40 GB'lık disk kurulum denemesi içindir.
# Kullanım: test-vm.sh ISO_DOSYASI
# Ortam değişkenleri: OVMF_CODE, OVMF_VARS_TEMPLATE, QEMU_ACCEL (varsayılan kvm)
set -euo pipefail

iso="${1:-}"
root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
state="${root}/build/vm"
ovmf_code="${OVMF_CODE:-/usr/share/edk2/x64/OVMF_CODE.secboot.4m.fd}"
ovmf_tpl="${OVMF_VARS_TEMPLATE:-/usr/share/edk2/x64/OVMF_VARS.4m.fd}"
accel="${QEMU_ACCEL:-kvm}"
vars="${state}/OVMF_VARS.secboot.fd"
disk="${state}/disk.qcow2"

die() { echo "test-vm.sh: HATA: $*" >&2; exit 1; }

[[ -f "$iso" ]] || die "ISO yok: $iso"
for t in qemu-system-x86_64 qemu-img virt-fw-vars; do
    command -v "$t" >/dev/null || die "eksik araç: $t (virt-fw-vars için virt-firmware paketi)"
done
[[ -f "$ovmf_code" ]] || die "OVMF Secure Boot kodu yok: $ovmf_code"
[[ -f "$ovmf_tpl" ]] || die "OVMF vars şablonu yok: $ovmf_tpl"

mkdir -p -- "$state"

# Arch'ın stok OVMF_VARS dosyasında anahtar yoktur; Microsoft anahtarları ve Secure Boot
# açık bir değişken dosyası üretilir. Dosya kalıcıdır: MOK kaydı yeniden başlatmada kalır.
# NOT: virt-fw-vars bayrakları sürüme göre değişebilir; "virt-fw-vars --help" ile doğrulayın.
if [[ ! -e "$vars" ]]; then
    virt-fw-vars --input "$ovmf_tpl" --output "$vars" --secure-boot --enroll-microsoft
fi

if [[ ! -e "$disk" ]]; then
    qemu-img create -f qcow2 "$disk" 40G
fi

cat <<EOF
Sanal makine açılıyor (Secure Boot açık, disk: $disk).

Açılışta kontrol edin:
  1) Açılış menüsünde GuvenOS girdisi seçilir. Secure Boot'un açık olduğunu
     canlı sistemde 'mokutil --sb-state' ile doğrulayın.
  2) MokManager çıkarsa: "Enroll MOK" yerine "Enroll key from disk" seçin, EFI/ENROLL-KEY.cer
     dosyasını seçin, onaylayıp yeniden başlatın. (Bu, ISO anahtarıdır.)
  3) Canlı sistemde 'bootctl status' ile systemd-boot'un göründüğünü kontrol edin.

Kurulum denemesi (installer):
  4) Kurulumda bootloader olarak systemd-boot kalsın (GRUB imzasızdır, engellenir).
  5) Kurulum bitince sistem yeniden başlar; yine MokManager çıkarsa aynı şekilde
     kendi makinenizin anahtarını kaydedin (ikinci kayıt).
  6) Kurulu sistemde 'mokutil --sb-state', 'bootctl status' ve
     'ls /efi/EFI/guvenos' ile zincirin yerinde olduğunu kontrol edin.

Çıkmak için QEMU penceresini kapatın.
EOF

exec qemu-system-x86_64 \
    -machine "q35,smm=on,accel=${accel}" \
    -global driver=cfi.pflash01,property=secure,value=on \
    -drive if=pflash,format=raw,unit=0,file="$ovmf_code",readonly=on \
    -drive if=pflash,format=raw,unit=1,file="$vars" \
    -m 6144 -smp 4 \
    -drive if=virtio,format=qcow2,file="$disk" \
    -drive if=none,id=cd,format=raw,media=cdrom,readonly=on,file="$iso" \
    -device ide-cd,drive=cd,bus=ide.0 \
    -boot order=dc \
    -device virtio-net-pci,netdev=n0 -netdev user,id=n0 \
    -device virtio-vga -display default
