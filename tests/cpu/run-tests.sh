#!/usr/bin/env bash
# tilos-cpu için sahte cpuinfo ve güç kaynağı dizinleriyle beklenen öneriyi denetler. Hiçbir paket kurulmaz.
set -euo pipefail
here="$(cd -- "$(dirname -- "$0")" && pwd)"
C="${here}/../../packages/tilos-cpu/tilos-cpu"
fake="${here}/fake-installed.sh"
fail=0
seen=0
out=""

# run AD CPUINFO GÜÇ_DİZİNİ [KURULU...]: tilos-cpu --list çıktısını OUT değişkenine koyar.
run() {
    local name="$1" info="$2" power="$3" rc=0
    shift 3
    out="$(TILOS_CPUINFO_FILE="${here}/${info}" \
        TILOS_POWER_SUPPLY_DIR="${here}/${power}" \
        TILOS_INSTALLED_CMD="$fake" \
        TILOS_FAKE_INSTALLED="$*" \
        "$C" --list 2>&1)" || rc=$?
    if (( rc != 0 )); then
        echo "FAIL ${name}: çıkış kodu sıfır değil ($rc)"; fail=1
    fi
}
want_text() {  # METİN: çıktıda geçmeli
    grep -qF -- "$1" <<<"$out" || { echo "FAIL ${AD}: beklenen metin yok: $1"; fail=1; }
}
want_line() {  # SATIR: çıktıda tam satır olarak bulunmalı
    grep -qxF -- "$1" <<<"$out" || { echo "FAIL ${AD}: beklenen satır yok: $1"; fail=1; }
}
want_absent() {  # METİN: çıktıda geçmemeli
    if grep -qF -- "$1" <<<"$out"; then echo "FAIL ${AD}: olmaması gereken metin var: $1"; fail=1; fi
}
report() {  # AD: bu durum için sonuç yazılır
    if (( fail == seen )); then echo "ok   $1"; fi
    seen=$fail
}

AD="i7-6820hq-laptop"
run "$AD" i7-6820hq-laptop.cpuinfo power/battery
want_text "Üretici: Intel"
want_text "İşlemci (mantıksal) sayısı: 8"
want_text "Ortam: dizüstü (pil algılandı)"
want_line "Kurulacak (resmî depo): intel-ucode thermald power-profiles-daemon lm_sensors"
want_line "Zaten kurulu: yok"
report "$AD"

AD="intel-desktop"
run "$AD" intel-desktop.cpuinfo power/mains
want_text "Ortam: masaüstü (pil yok)"
want_line "Kurulacak (resmî depo): intel-ucode thermald lm_sensors"
want_absent "power-profiles-daemon"
report "$AD"

AD="ryzen-laptop"
run "$AD" ryzen-laptop.cpuinfo power/battery
want_text "Üretici: AMD"
want_text "Ortam: dizüstü (pil algılandı)"
want_line "Kurulacak (resmî depo): amd-ucode power-profiles-daemon lm_sensors"
want_text "amd-pstate"
want_absent "thermald"
report "$AD"

AD="intel-hyperv-vm"
run "$AD" intel-hyperv-vm.cpuinfo power/battery
want_text "Ortam: sanal makine (hypervisor)"
want_text "mikrokodu ana makine uygular"
want_line "Kurulacak (resmî depo): yok"
want_absent "intel-ucode"
want_absent "power-profiles-daemon"
report "$AD"

AD="laptop-tlp-kurulu"
run "$AD" i7-6820hq-laptop.cpuinfo power/battery tlp
want_text "Güç yöneticisi zaten kurulu (tlp)"
want_line "Kurulacak (resmî depo): intel-ucode thermald lm_sensors"
want_absent "  - power-profiles-daemon:"
report "$AD"

AD="intel-ucode-kurulu"
run "$AD" i7-6820hq-laptop.cpuinfo power/battery intel-ucode
want_line "Zaten kurulu: intel-ucode"
want_line "Kurulacak (resmî depo): thermald power-profiles-daemon lm_sensors"
want_absent "  - intel-ucode:"
report "$AD"

AD="bilinmeyen-uretici"
run "$AD" unknown-vendor.cpuinfo power/mains
want_text "Üretici: bilinmeyen (CentaurHauls)"
want_text "İşlemci üreticisi tanınmadı"
want_line "Kurulacak (resmî depo): lm_sensors"
report "$AD"

AD="dry-run-laptop"
out="$(TILOS_CPUINFO_FILE="${here}/i7-6820hq-laptop.cpuinfo" \
    TILOS_POWER_SUPPLY_DIR="${here}/power/battery" \
    TILOS_INSTALLED_CMD="$fake" TILOS_FAKE_INSTALLED="" \
    "$C" --dry-run 2>&1)" || { echo "FAIL ${AD}: çıkış kodu sıfır değil"; fail=1; }
want_text "pacman -S --needed -- intel-ucode thermald power-profiles-daemon lm_sensors"
want_text "systemctl enable --now thermald.service"
want_text "systemctl enable --now power-profiles-daemon.service"
report "$AD"

AD="kurulum-onaysiz-iptal"
out="$(TILOS_CPUINFO_FILE="${here}/i7-6820hq-laptop.cpuinfo" \
    TILOS_POWER_SUPPLY_DIR="${here}/power/battery" \
    TILOS_INSTALLED_CMD="$fake" TILOS_FAKE_INSTALLED="" \
    "$C" </dev/null 2>&1)" || { echo "FAIL ${AD}: çıkış kodu sıfır değil"; fail=1; }
want_text "Kurulum iptal edildi. Değişiklik yapılmadı."
report "$AD"

exit "$fail"
