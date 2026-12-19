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
anyfail=0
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

# Her denetim kendi başarısızlık bayrağını kullanır; önceki bir hata sonrakileri gizlemez.
begin() { AD="$1"; fail=0; }
end() { if (( fail == 0 )); then echo "ok   $AD"; else anyfail=1; fi; fail=0; }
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
    [sh]=bash [mkdir]=coreutils [date]=coreutils [sleep]=coreutils
    [tilos-menu]=tilos-desktop [tilos-yardim]=tilos-desktop [tilos-ipucu]=tilos-desktop
    [tilos-hosgeldin]=tilos-desktop [autotiling]=autotiling
)
BASE=" bash coreutils tilos-desktop "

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
    case "$p" in if|then|else|elif|fi|do|done|while|until|case|esac|'['|test) continue ;; esac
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

# ================= Yeni masaüstü: betikler, paket, kısayol listesi, ipuçları =================
# Gerçek HOME'a dokunulmaz: her denetim geçici bir HOME ve sahte programlarla (foot, fuzzel, notify-send, ...) çalışır.
NEWSCRIPTS=(tilos-menu tilos-yardim tilos-hosgeldin tilos-ipucu tilos-oturum tilos-masaustu)
TSV="$D/kisayollar.tsv"
IPU="$D/ipuclari.txt"

pick_python() {
    local c
    for c in python3 python; do
        if "$c" -c 'import json' >/dev/null 2>&1; then printf '%s' "$c"; return 0; fi
    done
    return 1
}
PY="$(pick_python || true)"

# pkg_array AD: PKGBUILD'deki bir dizinin öğelerini (tırnaksız, satır satır) basar.
pkg_array() {
    awk -v n="$1" '
        $0 ~ "^" n "=\\(" { on = 1; sub("^" n "=\\(", "") }
        on {
            line = $0
            end = (line ~ /\)/)
            sub(/\).*/, "", line)
            gsub(/[\047"]/, "", line)
            k = split(line, a, /[ \t]+/)
            for (i = 1; i <= k; i++) if (a[i] != "") print a[i]
            if (end) on = 0
        }' "$PKGB"
}

# Sahte ortam: temiz bir HOME, sahte programlar ve her çağrıyı kaydeden bir günlük.
TW="$work/t"
LOGF="$TW/log"
setup_stubs() {
    rm -rf -- "$TW"
    mkdir -p "$TW/bin" "$TW/home" "$TW/cwd"
    : > "$LOGF"
    local p
    for p in foot notify-send swaymsg swaylock swayidle systemctl pacman sudo pkexec firefox thunar \
             pavucontrol wpctl brightnessctl grim slurp wl-copy less yay; do
        mkstub "$p"
    done
}
mkstub() {
    cat > "$TW/bin/$1" <<EOF
#!/usr/bin/env bash
echo "$1 \$*" >> "$LOGF"
exit 0
EOF
    chmod +x "$TW/bin/$1"
}
# Fuzzel sahtesi: 1. çağrıda $TW/fz-pick içindeki düzenli ifadeyle eşleşen ilk satırı basar;
# sonraki çağrılarda $TW/fz-ans-N dosyasının içeriğini basar. Dosya yoksa iptal (çıkış 1).
mkfuzzel() {
    cat > "$TW/bin/fuzzel" <<EOF
#!/usr/bin/env bash
n=\$(cat "$TW/fz-n" 2>/dev/null || echo 0); n=\$((n + 1)); echo "\$n" > "$TW/fz-n"
input="\$(cat)"
echo "fuzzel #\$n" >> "$LOGF"
printf '%s\n' "\$input" > "$TW/fz-in-\$n"
if [[ "\$n" == 1 && -f "$TW/fz-pick" ]]; then
    printf '%s\n' "\$input" | grep -m1 -E "\$(cat "$TW/fz-pick")" && exit 0
    exit 1
fi
if [[ -f "$TW/fz-ans-\$n" ]]; then cat "$TW/fz-ans-\$n"; exit 0; fi
exit 1
EOF
    chmod +x "$TW/bin/fuzzel"
    rm -f "$TW/fz-n" "$TW/fz-pick"
}
# trun BETIK ARGÜMANLAR: betiği sahte ortamda çalıştırır; çıktı out'ta, çıkış kodu rc'de.
trun() {
    local s="$1"; shift
    rc=0
    out="$(cd "$TW/cwd" && env -i PATH="$TW/bin:$PATH" HOME="$TW/home" \
        TILOS_MASAUSTU_SHARE="$D" \
        bash "$D/$s" "$@" 2>&1 </dev/null)" || rc=$?
}
# sistem_sayisi: günlükte fuzzel dışındaki (gerçek program) çağrı sayısı
calls() { grep -v '^fuzzel' "$LOGF" | grep -c . || true; }

# ---- Betikler: var, çalıştırılabilir, sözdizimi doğru ----
# ---- Duvar kâğıdı: PNG, 1920x1080, 1.5 MB altı ----
begin "duvar-kagidi-png-1920x1080-boyut"
WP="$D/duvar-kagidi.png"
if [[ ! -f "$WP" ]]; then
    echo "FAIL ${AD}: duvar-kagidi.png yok"; fail=1
else
    boyut="$(wc -c < "$WP" | tr -d ' ')"
    if (( boyut >= 1572864 )); then echo "FAIL ${AD}: $boyut bayt (1.5 MB altı olmalı)"; fail=1; fi
    imza="$(od -An -tx1 -N8 "$WP" | tr -d ' \n')"
    if [[ "$imza" != 89504e470d0a1a0a ]]; then echo "FAIL ${AD}: PNG imzası yok"; fail=1; fi
    gen="$(od -An -tu1 -j16 -N4 "$WP" | awk '{ print $1*16777216 + $2*65536 + $3*256 + $4 }')"
    yuk="$(od -An -tu1 -j20 -N4 "$WP" | awk '{ print $1*16777216 + $2*65536 + $3*256 + $4 }')"
    if [[ "$gen" != 1920 || "$yuk" != 1080 ]]; then echo "FAIL ${AD}: boyut ${gen}x${yuk} (1920x1080 bekleniyor)"; fail=1; fi
fi
end

begin "yeni-betikler-var-calisir-ve-sozdizimi"
for s in "${NEWSCRIPTS[@]}"; do
    f="$D/$s"
    if [[ ! -f "$f" ]]; then echo "FAIL ${AD}: $s yok"; fail=1; continue; fi
    [[ -x "$f" ]] || { echo "FAIL ${AD}: $s çalıştırılabilir değil"; fail=1; }
    bash -n "$f" || { echo "FAIL ${AD}: $s sözdizimi hatası"; fail=1; }
done
end

# ---- PKGBUILD: her kaynak dosya kurulur, sha256sums sayısı kaynak sayısına eşit ve SKIP ----
begin "pkgbuild-tum-kaynaklar-kurulur"
srcs="$(pkg_array source)"
nsrc=0
while IFS= read -r s; do
    [[ -n "$s" ]] || continue
    nsrc=$((nsrc + 1))
    if ! grep -qF "\${srcdir}/$s\"" "$PKGB"; then echo "FAIL ${AD}: $s package() içinde kurulmuyor"; fail=1; fi
    if [[ ! -f "$D/$s" ]]; then echo "FAIL ${AD}: kaynak dosya yok: $s"; fail=1; fi
done <<<"$srcs"
if (( nsrc == 0 )); then echo "FAIL ${AD}: source dizisi okunamadı"; fail=1; fi
end

begin "pkgbuild-sha256-skip-sayisi"
nsrc="$(pkg_array source | grep -c . || true)"
nsum="$(pkg_array sha256sums | grep -c . || true)"
nskip="$(pkg_array sha256sums | grep -c '^SKIP$' || true)"
if [[ "$nsrc" != "$nsum" || "$nsum" != "$nskip" ]]; then
    echo "FAIL ${AD}: source=$nsrc sha256sums=$nsum SKIP=$nskip"; fail=1
fi
end

begin "pkgbuild-kisayollar-txt-kaldirildi"
if [[ -e "$D/kisayollar.txt" ]]; then echo "FAIL ${AD}: kisayollar.txt hâlâ var"; fail=1; fi
if grep -rq 'kisayollar\.txt' "$D" 2>/dev/null; then echo "FAIL ${AD}: kisayollar.txt'e hâlâ başvuru var"; fail=1; fi
end

# ---- Kısayol listesi (TSV): 4 sütun ----
begin "kisayollar-tsv-dort-sutun"
if [[ ! -f "$TSV" ]]; then
    echo "FAIL ${AD}: kisayollar.tsv yok"; fail=1
else
    bad="$(grep -vE '^[[:space:]]*(#|$)' "$TSV" | awk -F'\t' 'NF != 4 { c++ } END { print c + 0 }')"
    if [[ "$bad" != 0 ]]; then echo "FAIL ${AD}: 4 sütunlu olmayan satır sayısı: $bad"; fail=1; fi
fi
end

# ---- İpuçları ----
begin "ipuclari-en-az-25-tekil"
if [[ ! -f "$IPU" ]]; then
    echo "FAIL ${AD}: ipuclari.txt yok"; fail=1
else
    n="$(grep -vE '^[[:space:]]*(#|$)' "$IPU" | grep -c . || true)"
    (( n >= 25 )) || { echo "FAIL ${AD}: ipucu sayısı $n (en az 25)"; fail=1; }
    dup="$(grep -vE '^[[:space:]]*(#|$)' "$IPU" | sort | uniq -d)"
    if [[ -n "$dup" ]]; then echo "FAIL ${AD}: yinelenen ipucu: $dup"; fail=1; fi
fi
end

begin "ipucu-yaz-bir-ipucu-basar"
setup_stubs
trun tilos-ipucu --yaz
want_rc 0
if [[ -z "$out" ]]; then echo "FAIL ${AD}: --yaz boş çıktı"; fail=1; fi
end

begin "ipucu-kapat-ve-ac"
setup_stubs
trun tilos-ipucu --kapat
want_rc 0
if [[ ! -e "$TW/home/.config/tilos/ipucu-kapali" ]]; then echo "FAIL ${AD}: --kapat işareti oluşturmadı"; fail=1; fi
trun tilos-ipucu --ac
want_rc 0
if [[ -e "$TW/home/.config/tilos/ipucu-kapali" ]]; then echo "FAIL ${AD}: --ac işareti silmedi"; fail=1; fi
end

begin "ipucu-giris-kapaliyken-sessiz"
setup_stubs
mkdir -p "$TW/home/.config/tilos" && : > "$TW/home/.config/tilos/ipucu-kapali"
trun tilos-ipucu --giris
want_rc 0
if (( $(calls) != 0 )); then echo "FAIL ${AD}: kapalıyken bildirim gönderildi"; fail=1; fi
end

begin "ipucu-giris-acikken-bildirim"
setup_stubs
trun tilos-ipucu --giris
want_rc 0
if ! grep -q '^notify-send' "$LOGF"; then echo "FAIL ${AD}: açıkken bildirim gönderilmedi"; fail=1; fi
end

# ---- Karşılama turu ----
begin "hosgeldin-ilk-isaretci-varken-acmaz"
setup_stubs
mkstub foot
mkdir -p "$TW/home/.config/tilos" && : > "$TW/home/.config/tilos/hosgeldin-goruldu"
trun tilos-hosgeldin --ilk
want_rc 0
if grep -q '^foot' "$LOGF"; then echo "FAIL ${AD}: işaret varken tur açıldı"; fail=1; fi
end

begin "hosgeldin-ilk-isaretsizken-acar"
setup_stubs
mkstub foot
trun tilos-hosgeldin --ilk
if ! grep -q '^foot' "$LOGF"; then echo "FAIL ${AD}: işaret yokken tur açılmadı"; fail=1; fi
end

# ---- Menü ve oturum menüsü: iptal edilince hiçbir şey başlamaz ----
for s in tilos-menu tilos-oturum tilos-yardim; do
    begin "$s-iptal-hicbir-sey-baslatmaz"
    setup_stubs
    mkfuzzel
    trun "$s"
    if (( $(calls) != 0 )); then echo "FAIL ${AD}: iptalde şunlar çalıştı: $(grep -v '^fuzzel' "$LOGF" | head -3)"; fail=1; fi
    end
done

# Program kurma: enjekte edilen metin hiçbir komut olarak çalışmaz.
# (1) Menüden: "Program ara ve kur" seçilir, ad olarak enjeksiyon yazılır. Terminal sahte olduğundan
#     burada yalnızca paket yöneticisi çağrılarına ve X dosyasına bakılır.
# (2) Doğrudan --ara ile: ad doğrulamasından geçmeden reddedilmeli.
for inj in "-Rns foo" "a; touch X"; do
    begin "menu-program-kurma-enjeksiyon-${inj// /_}"
    setup_stubs
    mkfuzzel
    printf '%s\n' 'Program ara' > "$TW/fz-pick"
    printf '%s\n' "$inj" > "$TW/fz-ans-2"
    trun tilos-menu
    if grep -qE '^(yay|pacman|sudo|pkexec) ' "$LOGF"; then echo "FAIL ${AD}: paket yöneticisi çağrıldı: $(grep -E '^(yay|pacman|sudo|pkexec) ' "$LOGF" | head -2)"; fail=1; fi
    if [[ -e "$TW/cwd/X" ]]; then echo "FAIL ${AD}: enjekte komut çalıştı (X oluştu)"; fail=1; fi
    end

    begin "menu-ara-dogrudan-enjeksiyon-${inj// /_}"
    setup_stubs
    trun tilos-menu --ara "$inj"
    want_rc 1
    if grep -qE '^(yay|pacman|sudo|pkexec) ' "$LOGF"; then echo "FAIL ${AD}: paket yöneticisi çağrıldı"; fail=1; fi
    if [[ -e "$TW/cwd/X" ]]; then echo "FAIL ${AD}: enjekte komut çalıştı (X oluştu)"; fail=1; fi
    end
done

# Arama sonuçları: resmî depo önce gelir, seçilen paket depo adıyla kurma penceresine gider; onaysız kurulum olmaz.
begin "menu-ara-resmi-once-ve-secim"
setup_stubs
mkfuzzel
cat > "$TW/bin/yay" <<'YAYEOF'
#!/usr/bin/env bash
printf '%s\n' '1 aur/vlc-git 4.0-1 (+10 0.10)' '    Gelistirme surumu' '2 extra/vlc 3.0-1 (10 MiB 60 MiB) (Installed)' '    Medya oynatici'
YAYEOF
chmod +x "$TW/bin/yay"
printf '%s\n' 'resmî' > "$TW/fz-pick"
trun tilos-menu --ara vlc
want_rc 0
sleep 1   # pencere arka planda açılır
head -n 1 "$TW/fz-in-1" | grep -q 'resmî.*vlc.*\[kurulu\] Medya oynatici' || { echo "FAIL ${AD}: resmî sonuç ilk sırada değil"; fail=1; }
if command -v setsid >/dev/null && ! grep -q '^foot .*--kur extra/vlc$' "$LOGF"; then echo "FAIL ${AD}: kurma penceresi doğru paketle açılmadı"; fail=1; fi
end

begin "menu-kur-onaysiz-kurmaz"
for ad in extra/vlc aur/vlc-git "-Rns foo" "extra/-x" "a;b/c"; do
    setup_stubs
    trun tilos-menu --kur "$ad"
    if (( $(calls) != 0 )); then echo "FAIL ${AD}: onaysız çağrı ($ad): $(head -1 "$LOGF")"; fail=1; fi
done
end

# Karşılama turu: --metin bütün sayfaları basar; her sayfada çıkış tuşları yazılı.
begin "hosgeldin-metin-tum-sayfalar"
setup_stubs
trun tilos-hosgeldin --metin
want_rc 0
for n in 1 2 3 4 5 6; do
    grep -qF "Sayfa $n/6" <<<"$out" || { echo "FAIL ${AD}: Sayfa $n/6 yok"; fail=1; }
done
cikis="$(grep -cF 'q veya Esc: kapat' <<<"$out" || true)"
if [[ "$cikis" != 6 ]]; then echo "FAIL ${AD}: çıkış tuşu satırı $cikis kez (6 bekleniyor)"; fail=1; fi
end

# Karşılama metnindeki menü adları tilos-menu'de birebir bulunmalı.
begin "hosgeldin-menu-adlari-tutarli"
for ad in "Sistemi güncelle" "Program ara ve kur" "Yedekler ve geri dönüş"; do
    if ! grep -qF "$ad" "$D/tilos-menu"; then echo "FAIL ${AD}: '$ad' tilos-menu içinde yok"; fail=1; fi
    if ! grep -qF "$ad" "$D/tilos-hosgeldin"; then echo "FAIL ${AD}: '$ad' tilos-hosgeldin içinde yok"; fail=1; fi
done
end

# ---- Kısayol listesi ile sway-config tutarlılığı ----
# Anahtar: sway tuşu, Türkçeleştirilmiş ve sadeleştirilmiş biçimde (Super, Enter, Boşluk, ok tuşları, ekran numaraları)
# TSV satırının tuş sütununda (aynı biçimde sadeleştirilerek) geçmeli. Komut sütunu dolu olan her TSV satırı,
# sway-config'te aynı komutla bağlanmış olmalı (değişkenler açılmış hâlde karşılaştırılır).
fold_tr() {  # küçük harf, Türkçe harfler ASCII'ye: ş→s ı→i ğ→g ü→u ö→o ç→c
    tr 'A-Z' 'a-z' | sed -e 's/ş/s/g' -e 's/ı/i/g' -e 's/ğ/g/g' -e 's/ü/u/g' -e 's/ö/o/g' -e 's/ç/c/g'
}
canon_key() {  # sway tuşu → super+shift+bosluk biçimi
    local k="$1" out="" t
    local IFS='+'
    local -a parts
    read -ra parts <<<"$k"
    for t in "${parts[@]}"; do
        case "$t" in
            '$mod'|Mod4) t=super ;;
            Return) t=enter ;;
            Escape) t=esc ;;
            space) t=bosluk ;;
            idotless) t=i ;;
            Left|Right|Up|Down|h|j|k|l) t=ok ;;   # ok tuşları ve H J K L takma adları: TSV'de "Ok tuşları"
            1[0-8]) t=$(( t - 9 )) ;;   # bindcode tuş numaraları: 10..18 = 1..9
            *) t="$(printf '%s' "$t" | tr 'A-Z' 'a-z')" ;;
        esac
        out="${out:+$out+}$t"
    done
    printf '%s' "$out"
}
# sway-config içinde değişken açılmış komutlar: KEY<TAB>KOMUT
sway_bindings() {
    local line
    while IFS= read -r line; do
        [[ "$line" =~ ^(bindsym|bindcode)[[:space:]]+(--locked[[:space:]]+)?([^[:space:]]+)[[:space:]]+(.*)$ ]] || continue
        printf '%s\t%s\n' "${BASH_REMATCH[3]}" "${BASH_REMATCH[4]}"
    done < "$SWAYCFG"
}
# Değişken açılımı: $term, $menu, $kilit gibi set satırlarındaki değerler yerine konur.
expand_vars() {
    local c="$1" name
    for name in "${!VAR[@]}"; do
        c="${c//\$$name/${VAR[$name]}}"
    done
    printf '%s' "$c"
}
TSVF="$(fold_tr < "$TSV" 2>/dev/null || true)"

begin "sway-tuslari-tsvde"
if [[ ! -f "$TSV" ]]; then
    echo "FAIL ${AD}: kisayollar.tsv yok"; fail=1
else
    while IFS=$'\t' read -r key cmd; do
        case "$key" in XF86*) continue ;; esac
        canon="$(canon_key "$key")"
        # Sayı aralığı (Super+1 … Super+9): TSV'de aralığın başı yazılıdır; 2..9 için başı denetlenir.
        if [[ "$canon" =~ (^|\+)[2-9]$ ]]; then canon="${canon%?}1"; fi
        if ! grep -qF -- "$canon" <<<"$TSVF"; then
            echo "FAIL ${AD}: sway tuşu '$key' (→ $canon) kisayollar.tsv'de yok"; fail=1
        fi
    done < <(sway_bindings)
fi
end

begin "xf86-tuslari-tsvde"
if [[ -f "$TSV" ]]; then
    while IFS=$'\t' read -r key cmd; do
        case "$key" in
            XF86AudioRaiseVolume|XF86AudioLowerVolume) w=ses ;;
            XF86AudioMute) w=sessiz ;;
            XF86AudioMicMute) w=mikrofon ;;
            XF86MonBrightness*) w=parlakl ;;
            *) continue ;;
        esac
        if ! grep -qF -- "$w" <<<"$TSVF"; then echo "FAIL ${AD}: $key için '$w' satırı kisayollar.tsv'de yok"; fail=1; fi
    done < <(sway_bindings)
fi
end

begin "tsv-komutlari-swayde"
if [[ -f "$TSV" ]]; then
    swcmds="$(while IFS=$'\t' read -r key cmd; do expand_vars "$cmd"; printf '\n'; done < <(sway_bindings))"
    while IFS=$'\t' read -r kategori tus aciklama komut; do
        [[ -n "$kategori" && "$kategori" != \#* ]] || continue
        [[ -n "$komut" && "$komut" != "-" ]] || continue
        if ! grep -qxF -- "$komut" <<<"$swcmds"; then echo "FAIL ${AD}: TSV komutu sway-config'de yok: $komut"; fail=1; fi
    done < "$TSV"
fi
end

# ---- Waybar: her modülün ipucu (tooltip) değeri false değil, JSON geçerli ----
begin "waybar-json-ve-ipucu"
if [[ -z "$PY" ]]; then
    echo "FAIL ${AD}: python yok (JSON denetimi yapılamadı)"; fail=1
else
    sed -E '/^[[:space:]]*\/\//d' "$D/waybar-config" > "$work/waybar.json"
    if ! "$PY" - "$work/waybar.json" <<'PYEOF'
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception as e:
    print("JSON hatası:", e); sys.exit(1)
mods = []
for k in ("modules-left", "modules-center", "modules-right"):
    mods += d.get(k, [])
bad = []
for m in mods:
    if m not in d:
        bad.append(m + " (ayar yok)"); continue
    t = d[m].get("tooltip", None)
    # waybar sway/workspaces için balon desteklemez; tek istisna budur.
    if m == "sway/workspaces": continue
    if t is False or t is None:
        bad.append(m + " (tooltip=%r)" % (t,))
if bad:
    print("ipucu eksik veya kapalı:", ", ".join(bad)); sys.exit(1)
PYEOF
    then echo "FAIL ${AD}: waybar denetimi başarısız"; fail=1; fi
fi
end

# ---- Yeni betiklerin kullandığı programlar paket eşlemesinde ve depends'te ----
begin "yeni-programlar-paketlerde"
declare -A PKG2=(
    [fuzzel]=fuzzel [foot]=foot [notify-send]=libnotify [xdg-user-dir]=xdg-user-dirs [less]=less [swaymsg]=sway
    [swaylock]=swaylock [systemctl]=systemd [pkexec]=polkit [pacman]=pacman
    [sudo]=sudo [wpctl]=wireplumber [grim]=grim [slurp]=slurp [wl-copy]=wl-clipboard
    [firefox]=firefox [thunar]=thunar [brightnessctl]=brightnessctl
)
BASE2=" bash coreutils systemd pacman "
for s in "${NEWSCRIPTS[@]}"; do
    f="$D/$s"
    [[ -f "$f" ]] || continue
    for p in "${!PKG2[@]}"; do
        grep -qE "(^|[;&|(\`]|then|do|exec)[[:space:]]+${p}([[:space:]]|\$)" "$f" || continue
        pk="${PKG2[$p]}"
        [[ "$BASE2" == *" $pk "* ]] && continue
        [[ "$deps" == *" $pk "* ]] || { echo "FAIL ${AD}: $s içinde $p, $pk depends listesinde yok"; fail=1; }
    done
done
end

echo
if (( anyfail == 0 )); then
    echo "Tüm masaüstü denetimleri geçti."
else
    echo "Bazı masaüstü denetimleri başarısız."
    exit 1
fi
