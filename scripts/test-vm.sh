#!/usr/bin/env bash
# ISO'yu veya kurulu diski Secure Boot açık bir QEMU sanal makinesinde açar. Gerçek bir diske dokunmaz.
#
# Kullanım: test-vm.sh [seçenekler] [ISO_DOSYASI]
#   --mok            ISO sertifikasını (keys/iso-MOK.cer) MokList'e ekler (virt-fw-vars --add-mok).
#   --headless       pencere açmaz (-display none). Ekran görüntüsü için --monitor kullanın.
#   --monitor S      QEMU monitor'ünü S unix soketinde açar (screendump ve tuş olayları için).
#   --vars DOSYA     OVMF değişken dosyasını kullanır; yoksa oluşturur ve kalıcı tutar.
#                    Canlı ortam ve kurulu sistem aynı değişken dosyasını paylaşabilir.
#   --disk DOSYA     hedef qcow2 diski; yoksa 40 GB oluşturulur ve SİLİNMEZ. Yoksa geçici disk üretilir.
#   --cfgimg DOSYA   ikinci bir sürücü olarak (salt okunur) bağlanır: test yapılandırması için.
#   --no-iso         ISO takmadan açar (kurulu disk testi).
# Ortam değişkenleri: OVMF_CODE, OVMF_VARS_TEMPLATE, QEMU_ACCEL (/dev/kvm yoksa tcg)
set -euo pipefail

root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
state="${root}/build/vm"
ovmf_code="${OVMF_CODE:-/usr/share/edk2/x64/OVMF_CODE.secboot.4m.fd}"
ovmf_tpl="${OVMF_VARS_TEMPLATE:-/usr/share/edk2/x64/OVMF_VARS.4m.fd}"
cer="${root}/keys/iso-MOK.cer"
shim_guid="605dab50-e046-4300-abb6-3dd810dd8b23"

use_mok=0
headless=0
monitor=""
vars_arg=""
disk_arg=""
cfgimg=""
use_iso=1
iso=""

die() { echo "test-vm.sh: HATA: $*" >&2; exit 1; }

while (( $# )); do
    case "$1" in
        --mok) use_mok=1; shift ;;
        --headless) headless=1; shift ;;
        --monitor) [[ $# -ge 2 ]] || die "--monitor bir yol ister"; monitor="$2"; shift 2 ;;
        --vars) [[ $# -ge 2 ]] || die "--vars bir yol ister"; vars_arg="$2"; shift 2 ;;
        --disk) [[ $# -ge 2 ]] || die "--disk bir yol ister"; disk_arg="$2"; shift 2 ;;
        --cfgimg) [[ $# -ge 2 ]] || die "--cfgimg bir yol ister"; cfgimg="$2"; shift 2 ;;
        --no-iso) use_iso=0; shift ;;
        -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
        -*) die "bilinmeyen seçenek: $1" ;;
        *) iso="$1"; shift ;;
    esac
done

if (( use_iso )); then
    [[ -f "$iso" ]] || die "ISO yok: $iso"
fi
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

if [[ -n "$vars_arg" ]]; then
    vars="$vars_arg"
    if [[ ! -e "$vars" ]]; then
        virt-fw-vars --input "$ovmf_tpl" --output "$vars" --secure-boot --enroll-microsoft
        if (( use_mok )); then
            [[ -f "$cer" ]] || die "ISO sertifikası yok: $cer"
            virt-fw-vars --inplace "$vars" --add-mok "$shim_guid" "$cer"
        fi
    fi
else
    vars="${state}/OVMF_VARS.secboot${suffix}.fd"
    rm -f -- "$vars"
    virt-fw-vars --input "$ovmf_tpl" --output "$vars" --secure-boot --enroll-microsoft
    if (( use_mok )); then
        [[ -f "$cer" ]] || die "ISO sertifikası yok: $cer"
        virt-fw-vars --inplace "$vars" --add-mok "$shim_guid" "$cer"
    fi
fi

if [[ -n "$disk_arg" ]]; then
    disk="$disk_arg"
    [[ -e "$disk" ]] || qemu-img create -q -f qcow2 "$disk" 40G
    disk_note="kalıcı: $disk"
else
    disk="${state}/disk.qcow2"
    rm -f -- "$disk"
    qemu-img create -q -f qcow2 "$disk" 40G
    disk_note="geçici: $disk"
fi

display_args=(-display default)
(( headless )) && display_args=(-display none)
monitor_args=()
[[ -n "$monitor" ]] && monitor_args=(-monitor "unix:${monitor},server,nowait")
cfg_args=()
[[ -n "$cfgimg" ]] && cfg_args=(-drive "if=virtio,format=raw,readonly=on,file=${cfgimg}")
iso_args=()
if (( use_iso )); then
    iso_args=(-drive "if=none,id=cd,format=raw,media=cdrom,readonly=on,file=${iso}" -device "ide-cd,drive=cd,bus=ide.0")
fi
boot_order="order=dc"
(( use_iso )) || boot_order="order=c"

echo "test-vm.sh: ISO=${iso:-yok}"
echo "test-vm.sh: değişken dosyası=$vars (MOK: $( (( use_mok )) && echo eklendi || echo yok ))"
echo "test-vm.sh: disk=$disk_note"
echo "test-vm.sh: hızlandırma=$accel"

exec qemu-system-x86_64 \
    -machine "q35,smm=on,accel=${accel}" \
    -global driver=cfi.pflash01,property=secure,value=on \
    -drive if=pflash,format=raw,unit=0,file="$ovmf_code",readonly=on \
    -drive if=pflash,format=raw,unit=1,file="$vars" \
    -m 4096 -smp 2 \
    -drive if=virtio,format=qcow2,file="$disk" \
    "${cfg_args[@]}" \
    "${iso_args[@]}" \
    -boot "$boot_order" \
    -device virtio-net-pci,netdev=n0 -netdev user,id=n0 \
    -vga std \
    -serial "file:${state}/serial${suffix}.log" \
    "${display_args[@]}" "${monitor_args[@]}"
