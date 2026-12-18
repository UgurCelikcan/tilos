# TILOS (Secure Boot)

TILOS, Arch Linux'un archiso profili üzerine kurulmuş kişisel bir canlı ISO ve kurulum sistemidir.
Hedef: canlı ISO ve kurulu sistem UEFI Secure Boot **açıkken** açılsın; kullanıcının BIOS'ta Secure Boot'u kapatması gerekmesin.

TILOS resmî bir proje değildir. Arch Linux ile veya Arch Linux ekibiyle bir bağlantısı yoktur. Arch Linux'un
archiso profili (`releng`) ve paketleri üzerine yapılmış bir katmandır.

**Durum (2026-12-18):**

- Canlı ISO, Secure Boot **açıkken** test edildi:
  - QEMU (OVMF) ve Windows Hyper-V'de (Generation 2, Secure Boot şablonu "Microsoft UEFI Certificate Authority"): anahtar
    kaydedilmeden shim reddeder ("Verification failed: (0x1A) Security Violation"). `EFI/ENROLL-KEY.cer` kaydedildikten
    sonra canlı sistem açılır ve `mokutil --sb-state` "SecureBoot enabled" yazar.
- Kurulum Hyper-V'de archinstall ile TILOS önayarıyla test edildi (test yapılandırması etkileşimsiz):
  - Kurulum tamamlandı. Kurulu disk, makinenin kendi anahtarı kaydedildikten sonra Secure Boot açıkken açıldı.
  - UKI, vmlinuz ve systemd-boot makinenin anahtarıyla imzalandı. `linux` paketi yeniden kurulunca yeni UKI otomatik
    imzalandı ve açıldı.
- Test edilmedi: gerçek donanım; NVIDIA tescilli sürücüsünün yüklenmesi; Windows yanında çift önyükleme; etkileşimli
  `kur` menüsünün kendisi (test aynı önayarı kullandı).

## Hızlı başlangıç (USB)

Son kullanıcı için kısa yol:

1. USB belleği yedekleyin; içindeki tüm veriler silinir. ISO'yu Rufus ile **DD Image** modunda yazın (Linux'ta `dd`).
2. Windows BitLocker kullanıyorsa BitLocker kurtarma anahtarını elinizin altında bulundurun; firmware değişiklikleri
   BitLocker'ı kurtarma ekranına geçirebilir.
3. USB'den önyükleyin. Secure Boot **AÇIK** kalsın (ör. Lenovo'da F12).
4. İlk açılışta "Security Violation" görünür: Enter'a basın, ardından birkaç saniye içinde bir tuşa basarak MokManager'ı
   açın. [Tek seferlik anahtar kayıtları](#tek-seferlik-anahtar-kayıtları) bölümündeki adımları izleyin.
5. Yeniden başlatmadan sonra canlı sistem root olarak oturum açar. `mokutil --sb-state` ile Secure Boot durumunu, ardından
   `tilos-gpu --list` ile ekran kartlarını, `tilos-cpu --list` ile işlemciyi kontrol edin.
6. Kurulum için `kur` komutunu yalnızca verilerinizi yedekledikten sonra çalıştırın. Windows'un yanına kurulum test
   edilmedi.

## Önyükleme zinciri

Canlı ISO ve kurulu sistem aynı zinciri kullanır:

1. Firmware, `EFI/BOOT/BOOTx64.EFI` dosyasını açar. Bu, Debian'ın Microsoft imzalı **shim** dosyasıdır.
2. shim, `grubx64.efi` dosyasını yükler. Bu, **systemd-boot**'un TILOS anahtarıyla imzalanmış hâlidir. shim bu dosya adını arar.
3. `mmx64.efi` (MokManager) shim'in yanında durur. Anahtar kayıtlı değilse shim onu açar.
4. systemd-boot, TILOS anahtarıyla imzalanmış çekirdeği ya da UKI'yi açar.

Kurulu sistemde zincir `ESP/EFI/tilos/` altındadır. Her makine kendi anahtarını üretir; bu yüzden her makinede
anahtar ayrıca kaydedilir.

### Ne imzalanır, ne korunur

- **UKI kullanılıyorsa** (kurulumda varsayılan): çekirdek, initramfs ve kernel komut satırı tek bir imzalı dosyadadır.
  Değiştirilirse Secure Boot açılışı reddeder. Yani initramfs ve komut satırı da korunur.
- **UKI kullanılmıyorsa** (düz `vmlinuz` ve ayrı initramfs): yalnızca çekirdek imzalanır. **initramfs ve komut satırı
  korunmaz**; fiziksel erişimi olan biri initramfs'i değiştirebilir.

## Tek seferlik anahtar kayıtları

Anahtar kaydı iki kez yapılır: bir kez canlı ISO için, bir kez kurulu sistem için.

MokManager (shim'in mavi/gri ekranı) açıldığında:

1. **Enroll key from disk** seçin (`Enroll MOK` değil).
2. `EFI/ENROLL-KEY.cer` dosyasına gidin ve seçin. Canlı ISO için bu ISO'nun anahtarıdır; kurulu sistemde ise o makinenin
   kendi anahtarıdır.
3. **Enroll the key(s)?** sorusuna **Yes** deyin.
4. **Reboot** ile yeniden başlatın.

## Derleme

Gereksinimler (Arch tabanlı, normal kullanıcı, `sudo` parolasız):

- `git`, `base-devel` (`makepkg`), `bsdtar` (libarchive), `sbsigntools`, `openssl`, `binutils` (`objdump`)
- `archiso` paketinin `mkarchiso`'su **kullanılmaz**; derleme v92 commit'inden alınan kendi `mkarchiso` kopyasını kullanır
- `arch-install-scripts` (`pacstrap`, `arch-chroot`), `dosfstools`, `mtools`, `libisoburn` (`xorrisofs`), `squashfs-tools`
- `pacman-contrib` değil; `pacman-conf` ve `repo-add` (`pacman` ile gelir)
- `util-linux` (`findmnt`, `sfdisk`), `wget`
- Sanal makine testi için: `qemu-base`, `edk2-ovmf`, `virt-firmware`
- İnternet: `aur.archlinux.org` (yay-bin deposu) ve `github.com` (yay sürüm dosyası) erişilebilir olmalı

Komut:

```sh
./build.sh
```

`build.sh` sırasıyla şunları yapar: MOK anahtarı yoksa üretir (`scripts/make-keys.sh`), hazırlığı çalıştırır
(`scripts/prepare.sh`: archiso'yu sabit commit'te alır, yamaları ve `overlay/` dizinini uygular, TILOS paketlerini derleyip
yerel `[tilos]` deposunu kurar), `mkarchiso`'yu çağırır ve ISO'yu `out/` altına yazar. Sonunda ISO'yu
`scripts/verify-iso.sh` ile doğrular. `mkarchiso` root gerektirdiği için `sudo` ile çalışır; imzalama değişkenleri
`sudo env` ile geçirilir.

Sabit dış kaynaklar `upstream.lock` içindedir: archiso deposu ve commit'i, yay-bin AUR deposu, commit'i ve sürümü
(`YAY_VERSION`). Sürüm değişirse `upstream.lock` güncellenir ve ISO yeniden derlenir. Debian shim paketlerinin URL'leri ve
SHA256'ları `packages/tilos-secureboot/PKGBUILD` içindedir.

## Anahtarlar

- `keys/iso-MOK.key`: **özel anahtar.** Yalnızca bu makinede kalmalıdır. ISO'ya, pakete veya git'e girmez (`keys/` `.gitignore`
  içindedir). Kaybederseniz yeni ISO'lar eski ISO anahtarıyla imzalanamaz ve eski ISO'lara kayıtlı anahtar işe yaramaz.
- `keys/iso-MOK.crt` ve `keys/iso-MOK.cer`: genel sertifika. `.cer` (DER) ISO içine `EFI/ENROLL-KEY.cer` olarak girer.

Özel anahtarı çevrimdışı bir yedek diskte saklayın ve yedeğin izinlerini kısıtlayın. Anahtar üretme betiği mevcut
dosyaların üzerine yazmaz.

## Sanal makinede test

Gerçek donanımdan önce sanal makinede deneyin. QEMU (Linux) ve Hyper-V (Windows) için ayrı yönergeler var.

### QEMU

```sh
scripts/test-vm.sh out/<iso-dosyası>.iso            # yalnızca Microsoft anahtarları: shim reddetmeli
scripts/test-vm.sh --mok out/<iso-dosyası>.iso      # ISO sertifikası MokList'te: canlı sisteme gelmeli
```

Betik diske dokunmaz: `build/vm/` altında OVMF değişken dosyası ve 40 GB'lık bir qcow2 disk üretir. KVM yoksa TCG ile
çalışır ve yavaştır. `--headless --monitor SOKET` ile ekran görüntüsü alınabilir.

### Hyper-V (Windows)

Gereksinim: Windows Pro veya Enterprise ve etkin Hyper-V.

- Generation 2 bir sanal makine oluşturun.
- Secure Boot'u açın ve şablonu **"Microsoft UEFI Certificate Authority"** yapın. Varsayılan "Microsoft Windows" şablonu
  shim'i reddeder.
- Bellek 4 GB. ISO'yu DVD sürücüsüne, boş bir sanal sabit diski de diske bağlayın. Ağ: "Default Switch".
- Hyper-V'de disk `/dev/sda` olarak görünür (QEMU'da virtio disk `/dev/vda`). Kurulum testinde kullanılan
  `tests/install/test-only-install.json` içindeki `device` alanı bu yüzden `/dev/sda` olarak düzenlenmelidir.

Canlı sistemde kontrol (her iki ortamda): `mokutil --sb-state` (SecureBoot enabled olmalı) ve `bootctl status`.

## Kurulum (canlı ISO)

Canlı ortamda oturum root olarak açılır; `sudo` gerekmez:

```sh
kur
```

`kur` UEFI ve internet bağlantısını denetler (kablosuz için `iwctl`), sonra archinstall'ın normal etkileşimli menüsünü açar.
Önayar (`/usr/share/tilos/install-preset.json`) şunları ayarlar: systemd-boot ve UKI, Türkçe klavye (`trq`), konsol fontu
(`ter-v16n`), saat dilimi `Europe/Istanbul`, paketler `tilos-secureboot`, `tilos-gpu`, `tilos-cpu`, `tilos-shell`, `yay-bin`, `base-devel`, `git`. Disk,
kullanıcı ve parola önayarda **yoktur**; hepsi menüde seçilir.

archinstall menüsünde diski elle bölümlendiriyorsanız FAT32 `/boot` bölümünde hem `boot` hem `esp` bayrağı olmalıdır;
yoksa archinstall "Could not detect ESP" hatasıyla başarısız olur.

Kurulum sonunda `tilos-post-install` hedef sistemde (genfstab'dan önce) çalışır:

- canlı ortamın `[tilos]` deposunu hedef `pacman.conf`'tan çıkarır,
- `tilos-sb-sync` ile ESP'yi makine anahtarıyla eşitler,
- zsh'i kurar; kullanıcılara tek satırlık `~/.zshrc` yazar,
- konsol fontunu ayarlar, `/etc/issue` ve konsol paletini kurar.

Önyükleyici systemd-boot değilse kurulum başarısız olmaz; Secure Boot çalışmayacağı uyarısı verilir.

## Kurulu sistemde

- `tilos-sb-sync [--esp YOL] [--no-nvram]`: ESP'yi eşitler, bu makineye ait çekirdek ve UKI'leri imzalar
  (`ESP/EFI/Linux/arch-*.efi`, `ESP/vmlinuz-linux*`, kernel-install düzeninde `ESP/<machine-id>/...`). Başka
  satıcıların dosyalarına dokunmaz. Ayrı bir XBOOTLDR (`/boot` ESP'den ayrı) düzeni desteklenmez ve açıkça reddedilir.
- `/usr/lib/initcpio/post/99-tilos-sign`: mkinitcpio bir çekirdek veya UKI ürettiğinde onu imzalar. İmza atomik yazılır.
  Anahtar yoksa bir şey yapmaz.
- Pacman kancası `zz-tilos-sb.hook`, mkinitcpio'nun `90-mkinitcpio-install.hook`'undan sonra çalışır. Kurulum ve
  güncelleme sonrası `tilos-sb-sync --if-configured` çalıştırır.
- `95-tilos-sign.install`: kernel-install ile çekirdek kopyalanınca imzalar.

Kurulu sistemde canlı ISO anahtarını kaldırmak için (isteğe bağlı) `iso-MOK.cer` dosyasıyla:

```sh
sudo mokutil --delete /yol/iso-MOK.cer
```

Komut bir parola ister ve yeniden başlatmada MokManager'da onay gerektirir. Makinenin kendi anahtarı kalır.

### tilos-gpu

`tilos-gpu` ekran kartlarını `lspci -nn` ile algılar ve sürücü önerir:

- Intel: `mesa vulkan-intel intel-media-driver`. AMD: `mesa vulkan-radeon`.
- NVIDIA, PCI cihaz kimliğine göre: Turing ve sonrası (`>= 0x1e00`) `nvidia-open-dkms` (resmî depo);
  Maxwell/Pascal/Volta (`0x1340`–`0x1dff`) AUR paket tabanı `nvidia-580xx-utils` ya da `nouveau`; Kepler (72 kimlik ve
  `0x137D`) AUR paket tabanı `nvidia-470xx-utils` ya da `nouveau`; diğer ve bilinmeyenler `nouveau`. Varsayılan `nouveau`'dur.
- Hibrit (iGPU + NVIDIA): `nvidia-prime` eklenir.

AUR paket tabanları `-utils` ve `-dkms` paketlerini birlikte üretir; ikisi tek bir pacman işleminde kurulur:
`nvidia-580xx-utils` tabanı `nvidia-580xx-utils` ve `nvidia-580xx-dkms`, `nvidia-470xx-utils` tabanı
`nvidia-470xx-utils` ve `nvidia-470xx-dkms` kurar. DKMS modülü derlenmeden önce kernel başlıkları kurulur.

Kullanım: `tilos-gpu --list` (yalnızca algıla), `tilos-gpu --dry-run` (ne kurulacağını göster), `tilos-gpu` (kur).
AUR paketleri kullanıcılar tarafından gönderilir: PKGBUILD ve `.install` dosyası gösterilir ve tek bir açık onay istenir;
derleme normal kullanıcıyla yapılır, root ile yapılmaz. Yeni sürücü kurulmadan mevcut sürücü kaldırılmaz.

Test derleme makinesinde `nvidia-580xx-dkms` 580.196.11 sürümü, `7.3.9-arch1-1` çekirdeği için chroot içinde derlendi ve
kuruldu. Gerçek donanımda denenmedi.

### tilos-cpu

`tilos-cpu` işlemciyi `/proc/cpuinfo` üzerinden algılar, mikrokod ve güç yönetimi paketlerini önerir:

- Intel (fiziksel makine): `intel-ucode` (mikrokod: işlemci hatalarına ve güvenlik düzeltmelerine yönelik yamalar) ve
  `thermald` (aşırı ısınmayı ve gereksiz kısılmayı azaltır; `thermald.service` etkinleştirilir).
- AMD (fiziksel makine): `amd-ucode`. amd-pstate sürücüsü çekirdekte yerleşiktir; ek paket gerekmez.
- Dizüstü (fiziksel makine ve pil): `power-profiles-daemon` (denge, güç tasarrufu ve performans profilleri;
  `power-profiles-daemon.service` etkinleştirilir). `tlp` ya da `auto-cpufreq` zaten kuruluysa önerilmez, çünkü iki güç
  yöneticisi çakışır.
- Fiziksel makine: `lm_sensors` (`sensors` komutuyla sıcaklık ve fan okumaları; hizmet yoktur).
- Sanal makine (cpuinfo içinde `hypervisor` bayrağı): mikrokod, thermald ve güç profili önerilmez; mikrokodu ana makine
  uygular. Sanal makinedeki sanal pil dizüstü sayılmaz.

Paketler yalnızca resmî depodan gelir (AUR yoktur). Kurulacak paketler tek bir `pacman -S --needed` işleminde kurulur;
zaten kurulu olanlar atlanır ve yalnızca bu listedeki paketlerin servisleri etkinleştirilir. Hiçbir paket kaldırılmaz.
Kök olarak ya da `sudo` ile çalışır.

Kullanım: `tilos-cpu --list` (yalnızca algıla), `tilos-cpu --dry-run` (komutu göster), `tilos-cpu` (kur; kurulumdan önce
onay istenir).

Mikrokod kurulduğunda initramfs/UKI, mkinitcpio'nun pacman kancasıyla yeniden üretilir (`usr/lib/firmware/*` izlenir).
TILOS'un Secure Boot kancası yeni UKI'yi otomatik imzalar. Mikrokodun etkin olması için yeniden başlatın.

### AUR (yay)

yay, AUR yardımcısıdır ve TILOS'ta önceden kuruludur (EndeavourOS'taki gibi). Paket `yay-bin` olarak yerel `[tilos]`
deposundan gelir; sürümü `upstream.lock` içinde sabittir (`YAY_VERSION`). Derleme sırasında AUR deposu bu sabit commit'e
çekilir; kaynak adresleri ve sha256 değerleri makepkg tarafından doğrulanır. `base-devel` ve `git` de kuruludur; AUR
paketlerinin derlenmesi için gerekir.

Kullanım (normal kullanıcı olarak; yay'ı `sudo` ile çalıştırmayın):

```sh
yay -S paket     # AUR veya resmî depodaki bir paketi kurar
yay -Syu         # resmî depoları ve AUR paketlerini günceller; yay'ın kendisi de AUR'dan güncellenir
```

Uyarı: AUR paketlerini kullanıcılar yazar; Arch ekibi ve TILOS bunları incelemez. Kurmadan önce yay'ın gösterdiği
PKGBUILD'i ve değişiklik farkını (diff) okuyun. Beklenmeyen bir indirme, şüpheli bir komut ya da tanımadığınız bir kaynak
görürseniz kurmayın; kurulum adımı root yetkisiyle yapıldığı için kötü amaçlı bir paket sistemi ele geçirebilir.

AUR'dan gelen çekirdek modülleri (DKMS) TILOS anahtarıyla imzalanmaz. Arch çekirdeği modül imzasını zorunlu tutmadığı için
bu modüller yüklenir; ayrıntı için [Bilinen sınırlar](#bilinen-sınırlar) bölümündeki NVIDIA maddesine bakın. NVIDIA
sürücüleri için `tilos-gpu` kendi AUR akışını kullanır; bunları yay ile elle kurmanız gerekmez.

### tilos-shell

zsh, zsh-autosuggestions, zsh-syntax-highlighting, starship, fzf, eza, bat, fastfetch, JetBrains Mono Nerd Font,
Terminus konsol fontu. Ayarlar `/usr/share/tilos-shell/` altındadır; kullanıcının `~/.zshrc` dosyası yalnızca
`/usr/share/tilos-shell/zshrc` dosyasını çağırır, geri kalanını serbestçe düzenleyebilir. Konsolda (TERM=linux)
Nerd Font simgesi içermeyen istem kullanılır. Karşılama (fastfetch) yalnızca etkileşimli giriş kabuğunda, oturum başına
bir kez çalışır. `rm`, `cp` ve `mv` takma adlarla değiştirilmez.

## Doğrulama

- `scripts/verify-iso.sh ISO`: Shim'in iki Microsoft CA ile imzalı olduğunu, `grubx64.efi`'nin ISO anahtarıyla imzalı ve
  `.sbat` içerdiğini, çekirdeklerin imzalı olduğunu, `shellx64.efi` ve imzasız memtest dosyalarının bulunmadığını,
  özel anahtarın ISO ağacında ve `airootfs.sfs` içinde olmadığını, yerel `[tilos]` deposunun ISO içinde bulunduğunu denetler.
- `tests/gpu/run-tests.sh`: `tilos-gpu` için sahte `lspci` çıktılarıyla öneri denetimi (kartlar: Intel, AMD, NVIDIA
  Turing/Maxwell/Kepler/Fermi, hibrit ve bilinmeyen).
- `tests/cpu/run-tests.sh`: `tilos-cpu` için sahte `cpuinfo` ve pil dizinleriyle öneri denetimi (Intel ve AMD dizüstü,
  Intel masaüstü, Intel sanal makine, tlp'li dizüstü, zaten kurulu mikrokod, bilinmeyen üretici, `--dry-run` ve onaysız iptal).

## Bilinen sınırlar

- Yalnızca **systemd-boot** desteklenir. Kurulum menüsünde başka bir önyükleyici seçilebilir, ama o durumda Secure Boot
  çalışmaz ve kurulum uyarır.
- MokManager'da kurulu sistemin ESP'sinin birim etiketi yoktur; bu yüzden cihaz uzun bir yol olarak görünür (ör.
  "PciRoot(...)/..."). Bu girişi seçin, ardından `EFI/ENROLL-KEY.cer` dosyasını seçin.
- Makinenin anahtarı kurulum sırasında üretilir; sertifika adı kurulumda seçilen makine adını (hostname) içerir.
- NVIDIA sürücüleri (DKMS ve AUR) TILOS anahtarıyla imzalanmaz. Arch çekirdeğinde `CONFIG_MODULE_SIG_FORCE`
  kapalıdır ve `CONFIG_LOCK_DOWN_IN_EFI_SECURE_BOOT` yoktur; Secure Boot açılınca otomatik kilitleme (lockdown)
  etkinleşmez. Bu nedenle imzasız NVIDIA modülünün yüklenmesi beklenir. Gerçek donanımda denenmedi.
- Bazı yeni bilgisayarlar, özellikle Lenovo modelleri, "Allow Microsoft 3rd Party UEFI CA" gibi bir BIOS ayarı içerir.
  Bu ayar AÇIK olmalıdır; kapalıysa Microsoft'un imzaladığı shim yüklenmez.
- Makinenin anahtarı kurulu diskte durur ve yalnızca root tarafından okunabilir. Bu, root yetkisi zaten ele geçirmiş
  kötü amaçlı yazılıma karşı koruma sağlamaz.
- Debian eski `.deb` dosyalarını kaldırır. Derleme shim paketini bulamazsa aynı dosyayı snapshot.debian.org'dan alın
  veya `packages/tilos-secureboot/PKGBUILD` içindeki URL ve SHA256 değerlerini güncelleyin.
- Yalnızca **x86_64**. UEFI bellek testi (memtest86+ EFI) ve edk2 kabuğu kaldırıldı: imzasız oldukları için Secure Boot
  altında açılamazlar. BIOS memtest korunur.
- archiso ve Arch paketleri değiştiğinde yamalar uyum sağlamayabilir; `upstream.lock` yalnızca belirtilen commit'i tanımlar.
