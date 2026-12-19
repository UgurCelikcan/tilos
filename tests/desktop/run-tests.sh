#!/usr/bin/env bash
# tilos-masaustu için ortam denetimi (Sway başlatılmaz) ve sway yapılandırması denetimi:
# bindsym tekrarı, kullanılan programların paketlerinin depends listesinde olması.
# Sahte vconsole, modül listesi, render dizini ve kullanıcı yapılandırmasıyla çalışır; geçici dizin dışına yazılmaz.
set -euo pipefail
here="$(cd -- "$(dirname -- "$0")" && pwd)"
D="${here}/../../packages/tilos-desktop"
T="${D}/tilos-masaustu"
SWAYCFG="${D}/sway-config"
PKGB="${D}/PKGBUILD"
fail=0
before=0
AD=""
out=""
rc=0

work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

mkdir -p "$work/home" "$work/home-bos" "$work/dri-yok" "$work/dri-var" "$work/share"
: > "$work/dri-var/renderD128"
printf 'nvidia 1234 0 - Live 0x0\n' > "$work/modules-nvidia"
printf 'i915 1234 0 - Live 0x0\n' > "$work/modules-intel"
mkdir -p "$work/home/.config/sway"
: > "$work/home/.config/sway/config"

# Sahte vconsole dosyaları.
VC_TR="$work/vc-tr"
printf 'KEYMAP=trq\nXKBLAYOUT=tr\nXKBVARIANT=f\nXKBOPTIONS="caps:escape"\nFONT=ter-v16n\n' > "$VC_TR"
VC_FALLBACK="$work/vc-keymap"
printf 'KEYMAP=trq\nFONT=ter-v16n\n' > "$VC_FALLBACK"
VC_US="$work/vc-us"
printf 'KEYMAP=us\n' > "$VC_US"
VC_YOK="$work/vc-yok"

# Ortam değişkenleri: her çalıştırmada değişir.
VC="$VC_TR"
MOD="$work/modules-intel"
DRI="$work/dri-var"
UIDV=1000
HOMEV="$work/home-bos"
EXTRA=()

begin() { AD="$1"; before=$fail; }
end() { if (( fail == before )); then echo "ok   $AD"; fi; }
want_text() { grep -qF -- "$1" <<<"$out" || { echo "FAIL ${AD}: beklenen metin yok: $1"; fail=1; }; }
want_absent() { if grep -qF -- "$1" <<<"$out"; then echo "FAIL ${AD}: olmaması gereken metin var: $1"; fail=1; fi; }
want_rc() { [[ "$rc" == "$1" ]] || { echo "FAIL ${AD}: çıkış kodu $rc, beklenen $1"; fail=1; }; }

# run ARGÜMANLAR: tilos-masaustu'yu sahte ortamda çalıştırır; çıktı out'ta, çıkış kodu rc'de.
run() {
    rc=0
    out="$(env -i PATH="$PATH" HOME="$HOMEV" \
        TILOS_MASAUSTU_VCONSOLE="$VC" \
        TILOS_MASAUSTU_MODULES="$MOD" \
        TILOS_MASAUSTU_DRI_DIR="$DRI" \
        TILOS_MASAUSTU_UID="$UIDV" \
        TILOS_MASAUSTU_SHARE="$work/share" \
        ${EXTRA[@]+"${EXTRA[@]}"} \
        bash "$T" "$@" 2>&1)" || rc=$?
}

# ---- Klavye düzeni ----
begin "klavye-vconsole"
VC="$VC_TR"
run --dry-run
want_rc 0
want_text "XKB_DEFAULT_LAYOUT=tr"
want_text "XKB_DEFAULT_VARIANT=f"
want_text "XKB_DEFAULT_OPTIONS=caps:escape"
want_absent "FONT"
end

begin "klavye-keymap-tr-yedegi"
VC="$VC_FALLBACK"
run --dry-run
want_rc 0
want_text "XKB_DEFAULT_LAYOUT=tr"
want_text "XKB_DEFAULT_VARIANT=(tanımsız)"
end

begin "klavye-us-tanimsiz"
VC="$VC_US"
run --dry-run
want_rc 0
want_text "XKB_DEFAULT_LAYOUT=(tanımsız)"
end

begin "klavye-vconsole-yok"
VC="$VC_YOK"
run --dry-run
want_rc 0
want_text "XKB_DEFAULT_LAYOUT=(tanımsız)"
VC="$VC_TR"
end

# ---- NVIDIA ----
begin "nvidia-bayragi"
MOD="$work/modules-nvidia"
run --dry-run
want_rc 0
want_text "--unsupported-gpu"
want_text "NVIDIA tescilli sürücüsü algılandı"
MOD="$work/modules-intel"
end

begin "nvidia-yok-bayrak-yok"
run --dry-run
want_rc 0
want_absent "--unsupported-gpu"
want_absent "NVIDIA"
end

# ---- Render düğümü (sanal makine) ----
begin "pixman-render-dugumu-yok"
DRI="$work/dri-yok"
run --dry-run
want_rc 0
want_text "WLR_RENDERER=pixman"
DRI="$work/dri-var"
end

begin "render-dugumu-var-pixman-yok"
run --dry-run
want_rc 0
want_absent "WLR_RENDERER=pixman"
want_text "WLR_RENDERER=(tanımsız)"
end

# ---- Yapılandırma seçimi ----
begin "kullanici-yapilandirmasi-tercih"
HOMEV="$work/home"
run --dry-run
want_rc 0
want_text "yapılandırma: $work/home/.config/sway/config"
HOMEV="$work/home-bos"
end

begin "varsayilan-yapilandirma"
run --dry-run
want_rc 0
want_text "yapılandırma: $work/share/sway/config"
end

begin "xdg-current-desktop-ve-komut"
run --dry-run
want_rc 0
want_text "XDG_CURRENT_DESKTOP=sway"
want_text "\$ sway -c $work/share/sway/config"
end

begin "deneme-gunluk-olusturmaz"
rm -rf -- "$work/home-bos/.local"
run --dry-run
want_rc 0
want_text "deneme (--dry-run); hiçbir şey başlatılmadı."
if [[ -e "$work/home-bos/.local" ]]; then echo "FAIL ${AD}: deneme günlük dizini oluşturdu"; fail=1; fi
end

# ---- Reddetme koşulları ----
begin "oturum-icinde-reddedilir-wayland"
EXTRA=(WAYLAND_DISPLAY=wayland-1)
run --dry-run
want_rc 1
want_text "zaten bir grafik oturumunda çalışıyorsunuz"
want_absent "XKB_DEFAULT_LAYOUT="
EXTRA=()
end

begin "oturum-icinde-reddedilir-x"
EXTRA=(DISPLAY=:0)
run --dry-run
want_rc 1
want_text "zaten bir grafik oturumunda çalışıyorsunuz"
EXTRA=()
end

begin "root-reddedilir"
UIDV=0
run --dry-run
want_rc 1
want_text "root olarak çalıştırmayın"
UIDV=1000
end

begin "bilinmeyen-secenek-reddedilir"
run --bilinmeyen
want_rc 1
want_text "bilinmeyen seçenek"
end

begin "yardim"
run --help
want_rc 0
want_text "Kullanım: tilos-masaustu"
end

# ---- Sway yapılandırması ----
# bindsym ve bindcode tuş tanımları tekrarsız olmalı (aynı tuş iki kez bağlanırsa ilki sessizce kaybolur).
dup_keys() {  # KEYWORD: bu anahtar kelimeli satırlarda yinelenen tuşları basar
    grep -E "^[[:space:]]*$1[[:space:]]" "$SWAYCFG" \
        | sed -E "s/^[[:space:]]*$1[[:space:]]+//" \
        | sed -E 's/^(--[a-z-]+[[:space:]]+)*//' \
        | awk '{ print $1 }' | sort | uniq -d
}
begin "bindsym-tekrarsiz"
d="$(dup_keys bindsym)"
if [[ -n "$d" ]]; then echo "FAIL ${AD}: yinelenen tuş: $d"; fail=1; fi
end

begin "bindcode-tekrarsiz"
d="$(dup_keys bindcode)"
if [[ -n "$d" ]]; then echo "FAIL ${AD}: yinelenen tuş kodu: $d"; fail=1; fi
end

begin "sway-include-en-sonda"
last="$(grep -vE '^[[:space:]]*(#|$)' "$SWAYCFG" | tail -n 1)"
if [[ "$last" != "include ~/.config/tilos/sway.d/*.conf" ]]; then
    echo "FAIL ${AD}: son etkin satır include değil: $last"; fail=1
fi
end

begin "sway-xkb-layout-yazilmaz"
if grep -qE '^[[:space:]]*input[^#]*xkb_layout' "$SWAYCFG"; then
    echo "FAIL ${AD}: xkb_layout yapılandırmada tanımlı"; fail=1
fi
end

# Yapılandırmada çalıştırılan her program bir pakete eşlenir; paket depends listesinde olmalı.
# Taban paketler (bash, coreutils) her kurulumda vardır ve depends'te yazılmaz.
declare -A PKG=(
    [sway]=sway [swaymsg]=sway [swaynag]=sway [tilos-oturum]=sway [swaybg]=swaybg
    [swaylock]=swaylock [swayidle]=swayidle [foot]=foot [fuzzel]=fuzzel
    [waybar]=waybar [mako]=mako [firefox]=firefox [thunar]=thunar
    [pavucontrol]=pavucontrol [grim]=grim [slurp]=slurp [wl-copy]=wl-clipboard
    [wpctl]=wireplumber [brightnessctl]=brightnessctl [less]=less
    [dbus-update-activation-environment]=dbus
    [polkit-gnome-authentication-agent-1]=polkit-gnome
    [sh]=bash [mkdir]=coreutils [date]=coreutils
)
BASE=" bash coreutils "

# depends listesi (PKGBUILD'den)
deps=" $(sed -n "/^depends=(/,/)/p" "$PKGB" | tr '\n' ' ' | sed -e 's/.*depends=(//' -e 's/).*//' -e "s/'//g") "

# Bir komut dizesinin ilk sözcüğünü (değişkenler açılmış, yol kırpılmış) basar.
first_word() {
    local w="$1"
    w="${w#"${w%%[![:space:]]*}"}"
    if [[ "$w" == \$* ]]; then
        local name="${w#\$}"; name="${name%%[!A-Za-z_]*}"
        w="${VAR[$name]:-}"
    fi
    w="${w%% *}"
    printf '%s' "${w##*/}"
}

declare -A VAR=()
while IFS= read -r line; do
    if [[ "$line" =~ ^set[[:space:]]+\$([A-Za-z_]+)[[:space:]]+(.*)$ ]]; then
        VAR[${BASH_REMATCH[1]}]="${BASH_REMATCH[2]}"
    fi
done < "$SWAYCFG"

# Programlar: exec satırlarının ilk sözcükleri; sh -c ve swayidle tırnaklarının içindekiler de incelenir.
progs=()
while IFS= read -r line; do
    [[ "$line" =~ (^|[[:space:]])exec[[:space:]]+(.*)$ ]] || continue
    cmd="${BASH_REMATCH[2]}"
    p="$(first_word "$cmd")"
    progs+=("$p")
    # Super+F1: terminal içinde çalışan less da bir programdır (ilk sözcük değil).
    if [[ "$cmd" == *" less "* ]]; then progs+=(less); fi
    if [[ "$p" == sh || "$p" == swayidle ]]; then
        # Tek tırnaklı her parça (sh -c betiği ya da swayidle komutu) ayrıca incelenir:
        # her boru, && ya da ; sonrasındaki ve $( içindeki ilk sözcük bir programdır.
        while IFS= read -r q; do
            q="${q#\'}"; q="${q%\'}"
            q="$(sed -E 's/\$\(/\n/g; s/ *(\||&&|;) */\n/g' <<<"$q")"
            while IFS= read -r seg; do
                seg="${seg#"${seg%%[![:space:]]*}"}"
                [[ -n "$seg" ]] || continue
                fw="${seg%% *}"
                fw="${fw%%[^a-zA-Z0-9_./-]*}"
                fw="${fw##*/}"
                [[ "$fw" =~ ^[a-z][a-z0-9-]*$ ]] && progs+=("$fw")
            done <<<"$q"
        done < <(grep -oE "'[^']*'" <<<"$cmd" || true)
    fi
done < "$SWAYCFG"

begin "programlar-paketlerde"
for p in $(printf '%s\n' "${progs[@]}" | sort -u); do
    if [[ -n "${PKG[$p]:-}" ]]; then
        pk="${PKG[$p]}"
        [[ "$BASE" == *" $pk "* ]] && continue
        [[ "$deps" == *" $pk "* ]] || { echo "FAIL ${AD}: $p için $pk depends listesinde yok"; fail=1; }
    else
        echo "FAIL ${AD}: yapılandırmada tanınmayan program: $p (paket eşlemesi yok)"; fail=1
    fi
done
end

begin "swaybg-cikisi-depends"
if [[ "$deps" != *" swaybg "* ]] || ! grep -qE '^output \* bg ' "$SWAYCFG"; then
    echo "FAIL ${AD}: swaybg eksik ya da arka plan satırı yok"; fail=1
fi
end

echo
if (( fail == 0 )); then
    echo "Tüm masaüstü denetimleri geçti."
else
    echo "Bazı masaüstü denetimleri başarısız."
    exit 1
fi
