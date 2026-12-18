#!/usr/bin/env bash
# tilos-gpu için sahte lspci çıktılarıyla beklenen öneriyi denetler. Hiçbir paket kurulmaz.
set -euo pipefail
here="$(cd -- "$(dirname -- "$0")" && pwd)"
G="${here}/../../packages/tilos-gpu/tilos-gpu"
fail=0
expect() {  # DOSYA DESEN [DESEN...]: çıktı her desene uymalı
    local f="$1" out; shift
    out="$(TILOS_LSPCI_FILE="${here}/${f}.txt" "$G" --list 2>&1)" || { echo "FAIL ${f}: çıkış kodu sıfır değil"; fail=1; return; }
    for pat in "$@"; do
        if ! grep -qF -- "$pat" <<<"$out"; then
            echo "FAIL ${f}: beklenen metin yok: ${pat}"; fail=1
        fi
    done
    echo "ok   ${f}"
}
expect laptop-hd530-m2000m "Intel [8086:191b]" "vulkan-intel" "intel-media-driver" "nvidia-prime" "nvidia-580xx-utils AUR paket tabanıdır"
expect intel-hd620 "mesa vulkan-intel intel-media-driver"
expect amd-rx6600 "mesa vulkan-radeon"
expect nvidia-rtx3060 "nvidia-open-dkms nvidia-utils"
expect nvidia-gtx1050ti "nvidia-580xx-utils AUR paket tabanıdır" "Kurulacak (resmî depo): mesa vulkan-nouveau"
expect nvidia-gtx780-kepler "NVIDIA Kepler" "nvidia-470xx-utils AUR paket tabanıdır"
expect nvidia-gt710-kepler "NVIDIA Kepler"
expect nvidia-940a-kepler "NVIDIA Kepler"
expect nvidia-gtx580-fermi "eski ya da tanınmıyor" "Kurulacak (resmî depo): mesa vulkan-nouveau"
expect nvidia-tesla-v100 "nvidia-580xx-utils AUR paket tabanıdır" "Kurulacak (resmî depo): mesa vulkan-nouveau"
expect laptop-amd-rtx2060m "mesa vulkan-radeon" "nvidia-open-dkms" "nvidia-prime"
expect unknown-virtio "otomatik sürücü önerisi yok"
expect none "Ekran kartı bulunamadı"
exit "$fail"
