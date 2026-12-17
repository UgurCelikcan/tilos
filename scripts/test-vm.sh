#!/usr/bin/env bash
# ISO'yu Secure Boot açık bir QEMU sanal makinesinde açar. Diske dokunmaz: yalnızca bir qcow2 disk
# (kurulum denemesi için) ve OVMF değişken dosyası üretir.
#
# Kullanım: test-vm.sh [--mok] [--headless] [--monitor SOKET] ISO_DOSYASI
#   --mok        ISO sertifikasını (keys/iso-MOK.cer) MokList'e ekler (virt-fw-vars --add-mok).
#                Varsayılan: yalnızca Microsoft anahtarları kayıtlı; bu durumda shim reddetmelidir.
#   --headless   pencere açmaz (-display none). Ekran görüntüsü için --monitor kullanın.
#   --monitor S  QEMU monitor'ünü S unix soketinde açar (screendump için).
# Ortam değişkenleri: OVMF_CODE, OVMF_VARS_TEMPLATE, QEMU_ACCEL (varsayılan: /dev/kvm varsa kvm, yoksa tcg)
set -euo pipefail

root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
state="${root}/build/vm"
ovmf_code="${OVMF_CODE:-/usr/share/edk2/x64/OVMF_CODE.secboot.4m.fd}"
ovmf_tpl="${OVMF_VARS_TEMPLATE:-/usr/share/edk2/x64/OVMF_VARS.4m.fd}"
cer="${root}/keys/iso-MOK.cer"
shim_guid="605dab50-e046-4300-abb6-3dd810dd8b23"
disk="${state}/disk.qcow2"

use_mok=0
headless=0
monitor=""
iso=""

die() { echo "test-vm.sh: HATA: $*" >&2; exit 1; }

while (( $# )); do
    case "$1" in
        --mok) use_mok=1; shift ;;
        --headless) headless=1; shift ;;
        --monitor) [[ $# -ge 2 ]] || die "--monitor bir yol ister"; monitor="$2"; shift 2 ;;
        -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
        -*) die "bilinmeyen seçenek: $1" ;;
        *) iso="$1"; shift ;;
    esac
done

[[ -f "$iso" ]] || die "ISO yok: $iso"
for t in qemu-system-x86_64 qemu-img virt-fw-vars; do
    command -v "$t" >/dev/null || die "eksik araç: $t (qemu-base ve virt-firmware paketleri)"
done
[[ -f "$ovmf_code" ]] || die "OVMF Secure Boot kodu yok: $ovmf_code"
[[ -f "$ovmf_tpl" ]] || die "OVMF vars şablonu yok: $ovmf_tpl"

if [[ -z "${QEMU_ACCEL:-}" ]]; then
    if [[ -w /dev/kvm ]]; then QEMU_ACCEL=kvm; else QEMU_ACCEL=tcg; fi
fi
accel="$QEMU_ACCEL"

mkdir -p -- "$state"
suffix=""
(( use_mok )) && suffix=".mok"
vars="${state}/OVMF_VARS.secboot${suffix}.fd"

# Her değişken dosyası ayrı üretilir: Microsoft anahtarları + Secure Boot açık; --mok ise ISO sertifikası.
rm -f -- "$vars"
virt-fw-vars --input "$ovmf_tpl" --output "$vars" --secure-boot --enroll-microsoft
if (( use_mok )); then
    [[ -f "$cer" ]] || die "ISO sertifikası yok: $cer"
    virt-fw-vars --inplace "$vars" --add-mok "$shim_guid" "$cer"
fi

# Kurulum denemesi için disk: her çalıştırmada yeniden oluşturulur, gerçek bir disk değildir.
rm -f -- "$disk"
qemu-img create -q -f qcow2 "$disk" 40G

display_args=(-display default)
(( headless )) && display_args=(-display none)
monitor_args=()
[[ -n "$monitor" ]] && monitor_args=(-monitor "unix:${monitor},server,nowait")

echo "test-vm.sh: ISO=$iso"
echo "test-vm.sh: değişken dosyası=$vars (MOK: $( (( use_mok )) && echo eklendi || echo yok ))"
echo "test-vm.sh: hızlandırma=$accel"

exec qemu-system-x86_64 \
    -machine "q35,smm=on,accel=${accel}" \
    -global driver=cfi.pflash01,property=secure,value=on \
    -drive if=pflash,format=raw,unit=0,file="$ovmf_code",readonly=on \
    -drive if=pflash,format=raw,unit=1,file="$vars" \
    -m 4096 -smp 2 \
    -drive if=virtio,format=qcow2,file="$disk" \
    -drive if=none,id=cd,format=raw,media=cdrom,readonly=on,file="$iso" \
    -device ide-cd,drive=cd,bus=ide.0 \
    -boot order=dc \
    -device virtio-net-pci,netdev=n0 -netdev user,id=n0 \
    -device virtio-vga \
    -serial "file:${state}/serial${suffix}.log" \
    "${display_args[@]}" "${monitor_args[@]}"
