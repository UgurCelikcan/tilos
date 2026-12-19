**[English](#english)** · **[Türkçe](#türkçe)**
<a id="türkçe"></a>
# TILOS (Secure Boot)

TILOS, Arch Linux'un archiso profili üzerine kurulmuş kişisel bir canlı ISO ve kurulum sistemidir.
Hedef: canlı ISO ve kurulu sistem UEFI Secure Boot **açıkken** açılsın; kullanıcının BIOS'ta Secure Boot'u kapatması gerekmesin.

TILOS resmî bir proje değildir. Arch Linux ile veya Arch Linux ekibiyle bir bağlantısı yoktur. Arch Linux'un
archiso profili (`releng`) ve paketleri üzerine yapılmış bir katmandır.

**Durum (2026-12-19):**

- Canlı ISO, Secure Boot **açıkken** test edildi:
  - QEMU (OVMF) ve Windows Hyper-V'de (Generation 2, Secure Boot şablonu "Microsoft UEFI Certificate Authority"): anahtar
    kaydedilmeden shim reddeder ("Verification failed: (0x1A) Security Violation"). `EFI/ENROLL-KEY.cer` kaydedildikten
    sonra canlı sistem açılır ve `mokutil --sb-state` "SecureBoot enabled" yazar.
- Kurulum Hyper-V'de archinstall ile TILOS önayarıyla test edildi (test yapılandırması etkileşimsiz):
  - Kurulum tamamlandı. Kurulu disk, makinenin kendi anahtarı kaydedildikten sonra Secure Boot açıkken açıldı.
  - UKI, vmlinuz ve systemd-boot makinenin anahtarıyla imzalandı. `linux` paketi yeniden kurulunca yeni UKI otomatik
    imzalandı ve açıldı.
- btrfs (Hyper-V, 2026-12-19): sıfırdan kurulum, otomatik anlık görüntüler, `tilos-btrfs --geri-al` ve çekirdek sürümü farklı bir
  anlık görüntüye dönünce UKI'nin kendiliğinden onarılıp imzalanması Secure Boot açıkken test edildi.
- Test edilmedi: gerçek donanım; NVIDIA tescilli sürücüsünün yüklenmesi; Windows yanında çift önyükleme; etkileşimli
  `kur` menüsünün kendisi (test aynı önayarı kullandı).

Ekran görüntüleri Hyper-V test sanal makinesinde (Generation 2, Secure Boot açık) alındı. Gerçek donanımda ekranlar aynı görünür, ancak renkler ve çözünürlük farklı olabilir.

![TILOS canlı sistemi: açılış banner'ı, fastfetch, renk paleti ve "Kurulum için: kur" satırı](assets/screenshots/canli-sistem.png)
*Canlı sistem: Secure Boot açıkken Hyper-V sanal makinesinde çalışıyor.*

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

![Anahtar kaydedilmeden shim açılışı reddediyor: "Verification failed: (0x1A) Security Violation"](assets/screenshots/secure-boot-reddi.png)
*Anahtar kaydedilmeden ilk açılış: shim "Security Violation" hatasıyla reddediyor.*

MokManager (shim'in mavi/gri ekranı) açıldığında:

1. **Enroll key from disk** seçin (`Enroll MOK` değil).

   ![MokManager menüsü: Continue boot, Enroll key from disk, Enroll hash from disk](assets/screenshots/mokmanager-menu.png)
   *MokManager menüsü: "Enroll key from disk" seçilir.*

2. `EFI/ENROLL-KEY.cer` dosyasına gidin ve seçin. Canlı ISO için bu ISO'nun anahtarıdır; kurulu sistemde ise o makinenin
   kendi anahtarıdır. Kaydetmeden önce adın **TILOS ISO Secure Boot MOK** olduğunu kontrol edin; kurulu sistemde ad **TILOS MOK** ile başlar.

   ![Dosya seçici: EFI/ dizininde BOOT/ ve ENROLL-KEY.cer](assets/screenshots/mokmanager-dosya.png)
   *EFI/ dizininde BOOT/ ve ENROLL-KEY.cer dosyaları.*

   ![Anahtar ayrıntıları: CN=TILOS ISO Secure Boot MOK ve parmak izi](assets/screenshots/mokmanager-anahtar.png)
   *Anahtar ayrıntıları: CN=TILOS ISO Secure Boot MOK ve parmak izi.*

3. **Enroll the key(s)?** sorusuna **Yes** deyin.

   ![Anahtar kaydı onayı: Enroll the key(s)? No / Yes](assets/screenshots/mokmanager-onay.png)
   *Enroll the key(s)? sorusunda Yes seçilir.*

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
(`ter-v16n`), saat dilimi `Europe/Istanbul`, paketler `tilos-secureboot`, `tilos-gpu`, `tilos-cpu`, `tilos-btrfs`, `tilos-shell`, `tilos-desktop`, `yay-bin`, `base-devel`, `git`. Ağ yöneticisi NetworkManager (`nm`) seçilidir. Disk,
kullanıcı ve parola önayarda **yoktur**; hepsi menüde seçilir.

archinstall menüsünde diski elle bölümlendiriyorsanız FAT32 `/boot` bölümünde hem `boot` hem `esp` bayrağı olmalıdır;
yoksa archinstall "Could not detect ESP" hatasıyla başarısız olur.

Kurulum sonunda `tilos-post-install` hedef sistemde (genfstab'dan önce) çalışır:

- canlı ortamın `[tilos]` deposunu hedef `pacman.conf`'tan çıkarır,
- `tilos-sb-sync` ile ESP'yi makine anahtarıyla eşitler,
- zsh'i kurar; kullanıcılara tek satırlık `~/.zshrc` yazar,
- konsol fontunu ayarlar, `/etc/issue` ve konsol paletini kurar.
- kök btrfs ise `snapper` ve `snap-pac` paketlerini kurar (ayrıntı: `tilos-btrfs`; hata kurulumu durdurmaz).

![archinstall sonu: UKI oluşturuldu, 99-tilos-sign çalıştı, "Installation completed without any errors"](assets/screenshots/kurulum-tamam.png)
*archinstall sonu: UKI oluşturuldu, `99-tilos-sign` kancası çalıştı, kurulum hatasız tamamlandı.*

![Kurulu sistem diskten Secure Boot açıkken açıldı: "tilos login:"](assets/screenshots/kurulu-giris.png)
*Makinenin anahtarı kaydedildikten sonra kurulu sistem diskten, Secure Boot açıkken açıldı.*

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

![sbverify çıktısı: UKI, vmlinuz-linux ve grubx64.efi makinenin anahtarıyla imzalı](assets/screenshots/imza-dogrulama.png)
*Önyükleme dosyaları (UKI, vmlinuz-linux, grubx64.efi) makinenin kendi anahtarıyla imzalı.*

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

### tilos-btrfs

Kök dosya sistemi olarak **btrfs** seçmeniz önerilir: archinstall'ın disk menüsünde btrfs'i seçin. Seçerseniz kurulum sırasında
`tilos-post-install` `snapper` ve `snap-pac` paketlerini kurar; ilk açılışta `tilos-btrfs` şunları ayarlar:

- Kök alt birimi `@` için snapper yapılandırması. Anlık görüntüler üst düzey `@snapshots` alt biriminde tutulur ve `/.snapshots`
  olarak bağlanır. archinstall `/.snapshots` dizinini `@` içinde iç içe oluşturduysa ve dizin boşsa otomatik taşınır; doluysa
  silinmez, bir uyarı verilir.
- Zamanlayıcılar: `snapper-timeline` (saatlik 5, günlük 7 anlık görüntü), `snapper-cleanup` ve btrfs scrub
  (`btrfs-scrub@-.timer`). Ayrı bir `/home` varsa snapper home yapılandırmasına da aynı sınırlar uygulanır.
- `TILOS ilk kurulum` adlı ilk anlık görüntü.
- `snap-pac`: her pacman işleminden önce ve sonra bir anlık görüntü.

btrfs-assistant (grafik arayüz) yalnızca masaüstü oturumu algılanırsa kurulur. Masaüstünü sonradan eklediyseniz
`sudo tilos-btrfs --gui` çalıştırın.

Kullanım:

- `tilos-btrfs --list`: durumu gösterir; hiçbir şeyi değiştirmez.
- `tilos-btrfs --dry-run`: uygulanacak komutları gösterir; hiçbir şeyi değiştirmez.
- `sudo tilos-btrfs`: planı gösterir, onay ister, uygular. Kök btrfs değilse hiçbir şey yapmaz; kök alt birimi `@` değilse reddeder.
- `sudo tilos-btrfs --geri-al N`: kök sistemi N numaralı anlık görüntüye döndürür (numaralar: `snapper -c root list`). Her zaman
  onay ister. Mevcut kök `@.yedek-TARİH-SAAT` adıyla saklanır ve yeniden başlatmadan sonra da durur; silmek için üst düzeyi
  bağlayıp `btrfs subvolume delete` kullanılır. Yalnızca `@snapshots` düzeninde çalışır. İşlemden sonra yeniden başlatın.

Anlık görüntüler `/boot` (ESP) bölümünü kapsamaz. Geri alınan kökteki çekirdek, ESP'deki UKI'den eski olabilir. Bu durumda
açılıştan önce çalışan `tilos-btrfs-cekirdek.service` kök sistemin çekirdeğini `/boot`'a kopyalar, UKI'yi `mkinitcpio -P` ile
yeniden üretir (`99-tilos-sign` imzalar), `tilos-sb-sync` ile ESP'yi eşitler ve sistemi bir kez kendiliğinden yeniden başlatır.
Bunun mümkün olması için kurulumda `/etc/mkinitcpio.conf.d/tilos-btrfs.conf` ile ESP'nin vfat ve NLS modülleri UKI'ye gömülür.
Aynı çekirdek için otomatik onarım ikinci kez denenmez (`/var/lib/tilos-btrfs/cekirdek-denendi` işareti); bu durumda el ile
onarım gerekir.

Önyükleme menüsünden bir anlık görüntüye doğrudan açılış desteklenmez: systemd-boot ve imzalı UKI kullanılır, grub-btrfs
uygulanamaz. Geri alma için yukarıdaki komutu kullanın.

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

### tilos-desktop

![TILOS masaüstü: yan yana terminaller ve dosya yöneticisi, üstte düğmeli çubuk](assets/screenshots/masaustu.png)
*Pencereler kendiliğinden yan yana dizilir (Hyper-V, Secure Boot açık).*

| TILOS menüsü (`Super+Boşluk`) | İlk açılış turu |
|---|---|
| ![TILOS menüsü: sık yapılan işlerin listesi](assets/screenshots/masaustu-menu.png) | ![Tanıtım turunun ilk sayfası](assets/screenshots/masaustu-tur.png) |

Sway (Wayland kutucuk yöneticisi) üzerine kurulu bir masaüstü. Konsoldan başlar ve Linux bilmeden de kullanılabilecek
şekilde tasarlanmıştır: tur, menü ve kısayol listesi her şeyi açıklar. Konsolda çalışmaya devam edebilirsiniz; tarayıcı,
dosya yöneticisi ya da ayarlar gibi grafik uygulamalar kendi pencerelerinde açılır.

Görünüm [madic-creates/Sway-DE](https://github.com/madic-creates/Sway-DE) deposundan esinlenmiştir (MIT lisansı):
kutulu ince çubuk, simgeli ekran numaraları, duvar kâğıdı ve kategorili kısayol listesi oradan geliyor. O depodan hiçbir
dosya ya da görsel kopyalanmamıştır; TILOS'un dosyaları bu depoda yazılmıştır.

Paketler: sway, swaybg, swaylock, swayidle, foot, waybar, fuzzel, mako, libnotify, autotiling, Firefox, Thunar,
pavucontrol, PipeWire ve WirePlumber, grim, slurp, wl-clipboard, brightnessctl, xdg-desktop-portal-wlr ve -gtk,
polkit-gnome, xorg-xwayland, Noto yazı tipleri, dbus, less. Paketler resmî depodandır ve kurulum sırasında indirilir;
canlı ISO'nun paket listesinde değildir.

#### İlk girişte ne görürsünüz

- **Karşılama turu**: ilk oturumda altı sayfalık bir tur açılır. `~/.config/tilos/hosgeldin-goruldu` dosyası oluşunca
  bir daha açılmaz.
- **Üst çubuk**: solda **TILOS** düğmesi (menüyü açar) ve ekranlar; ortada açık pencerenin adı; sağda Yardım ve İpucu
  düğmeleri, ses, ağ, pil, saat, aktif pencereyi kapatma ve oturum menüsü (güç) düğmeleri.
- **TILOS menüsü** (`Super+Boşluk`): uygulama açma, internet, dosyalar, terminal, Wi-Fi, ses, ekran görüntüsü, program
  arama ve kurma, sistem güncelleme, yedekler, tur ve oturum işlemleri tek listededir. Yüklü olmayan programların
  seçenekleri gösterilmez.
- **Yardım** (`Super+F1`): kısayol listesi. Yazarak arayın; Enter ile seçtiğiniz işi yapar, Esc ile kapatırsınız.
- **İpuçları**: oturum açılışında ve `Super+I` ile bildirim olarak gelir.

#### En çok kullanılan kısayollar

Super, klavyedeki Windows tuşudur.

| Tuş | İşlev |
|---|---|
| `Super+Boşluk` | TILOS menüsü: sık yapılan işler tek listede |
| `Super+Enter` | terminal |
| `Super+D` | uygulama aç: adını yazın, Enter ile açın |
| `Super+B` / `Super+E` | internet tarayıcısı / dosyalar |
| `Super+F1` | kısayol listesi (yazarak arayın) |
| `Super+I` | rastgele bir ipucu |
| `Super+Q` | aktif pencereyi kapat |
| `Super+F` | tam ekran aç / kapat |
| `Super+Shift+Boşluk` | pencereyi yüzer yap / geri al |
| `Super+Ok tuşları` ya da `Super+H J K L` | odağı değiştir; `Shift` ile pencereyi taşı |
| `Super+1` … `Super+9` | ekrana geç; `Shift` ile pencereyi o ekrana taşı |
| `Super+R` | pencere boyutunu ok tuşlarıyla değiştir; Esc ile çık |
| `Super+Escape` | ekranı kilitle |
| `Super+Shift+E` | oturum menüsü: kilitle, oturumu kapat, yeniden başlat, bilgisayarı kapat |
| `Print` / `Shift+Print` | tüm ekran (Resimler / Pictures klasörü) / bölge seç ve panoya kopyala |
| ses ve parlaklık tuşları | ses, sessiz, mikrofon ve parlaklık |

Klavye düzeni `/etc/vconsole.conf` dosyasından okunur (`XKBLAYOUT`; yoksa `KEYMAP` değeri `tr` ile başlıyorsa Türkçe
düzen). Sayı tuşları Türkçe Q düzeninde de çalışır.

#### Karşılama turu ve ipuçları

- Turu yeniden açmak: `Super+Boşluk`, ardından "Tanıtım turu"; ya da terminalde `tilos-hosgeldin`.
- Turu metin olarak okumak: `tilos-hosgeldin --metin`.
- İpuçlarını kapatmak: `tilos-ipucu --kapat`. Kapalıyken oturum açılışında ipucu gösterilmez. Yeniden açmak için
  `tilos-ipucu --ac`.

#### Özelleştirme

- `~/.config/tilos/sway.d/*.conf` dosyaları Sway yapılandırmasının sonunda okunur. Örneğin `bindsym $mod+t exec foot`
  satırı ile yeni bir kısayol eklersiniz. Bu kısayollar Super+F1 listesinde görünmez; listeye yalnızca paketteki
  kısayollar girer.
- `~/.config/sway/config` dosyası varsa paketteki yapılandırma hiç kullanılmaz; tüm ayarı kendiniz yazabilirsiniz.
- Duvar kâğıdı, çubuk, foot, fuzzel ve mako ayarları `/usr/share/tilos-desktop/` altındadır ve Sway tarafından komut
  satırında açıkça verilir; `~/.config/waybar` gibi kendi dosyalarınız bunları değiştirmez.

#### Başlatma, çıkış ve günlük

- `tilos-masaustu`: Sway'i başlatır. Grafik oturumu içinde ya da root olarak çalıştırılmaz.
- `tilos-masaustu --dry-run`: klavye düzenini, render modunu, yapılandırma dosyasını ve çalıştırılacak komutu gösterir;
  hiçbir şey başlatmaz.
- Konsola dönmek için `Super+Shift+E`, ardından "Oturumu kapat". Sway açıkken `Ctrl+Alt+F2` ile tty2'ye geçilebilir;
  tty2-6 düz konsol olarak kalır.
- Günlük: `~/.local/state/tilos/sway.log`. Sway hata ile kapanırsa konsolda bu yol gösterilir.
- Otomatik başlatmayı kapatmak için: `mkdir -p ~/.config/tilos && touch ~/.config/tilos/konsol`.

NVIDIA: tescilli NVIDIA sürücüsü yüklüyse `tilos-masaustu` Sway'i `--unsupported-gpu` ile açar ve bunu bir satırla
bildirir. Sway bu sürücüyü resmî olarak desteklemez; siyah ekran ya da kararsızlık görülebilir. Gerçek donanımda denenmedi.
Render düğümü yoksa (sanal makine) yazılım çizimi (pixman) kullanılır.

Giriş ekranı: archinstall menüsünde başka bir masaüstü seçerseniz o masaüstünün giriş ekranı kurulur. Bu durumda
`tilos-masaustu` tty1 girişinde otomatik başlatılmaz; Sway oturumunu o giriş ekranından seçebilirsiniz.

Ağ: önayarda NetworkManager (`nm`) seçilidir; çubuk ağ durumunu gösterir. Konsolda bağlantı için `nmtui` kullanılabilir.
btrfs seçtiyseniz `tilos-btrfs` btrfs-assistant'ı da kurar; bu uygulama `pkexec` ile açılır ve parola istemini polkit-gnome
sağlar.

**Test durumu:** Hyper-V'de Secure Boot açıkken, sıfırdan kurulan sistemde yazılım çizimiyle denendi: tur, menü, kısayol
araması, ipuçları, menüden program kurma, ekran görüntüsü ve oturum menüsü. Gerçek ekran kartlarında, NVIDIA ile, Wi-Fi,
ses ve parlaklık tuşlarıyla denenmedi.

## Doğrulama

- `scripts/verify-iso.sh ISO`: Shim'in iki Microsoft CA ile imzalı olduğunu, `grubx64.efi`'nin ISO anahtarıyla imzalı ve
  `.sbat` içerdiğini, çekirdeklerin imzalı olduğunu, `shellx64.efi` ve imzasız memtest dosyalarının bulunmadığını,
  özel anahtarın ISO ağacında ve `airootfs.sfs` içinde olmadığını, yerel `[tilos]` deposunun ve içindeki `tilos-desktop` paketinin ISO içinde bulunduğunu denetler.
- `tests/gpu/run-tests.sh`: `tilos-gpu` için sahte `lspci` çıktılarıyla öneri denetimi (kartlar: Intel, AMD, NVIDIA
  Turing/Maxwell/Kepler/Fermi, hibrit ve bilinmeyen).
- `tests/cpu/run-tests.sh`: `tilos-cpu` için sahte `cpuinfo` ve pil dizinleriyle öneri denetimi (Intel ve AMD dizüstü,
  Intel masaüstü, Intel sanal makine, tlp'li dizüstü, zaten kurulu mikrokod, bilinmeyen üretici, `--dry-run` ve onaysız iptal).
- `tests/btrfs/run-tests.sh`: `tilos-btrfs` için sahte bağlantı tablosu, oturum ve çekirdek dizinleriyle denetim (btrfs değil,
  masaüstü var/yok, zaten kurulu paketler, kök `@` değil, `--dry-run`, onaysız iptal, geri alma koşulları, çekirdek uyumu).
- `tests/desktop/run-tests.sh`: `tilos-masaustu` için klavye düzeni (vconsole ve `tr` yedeği), NVIDIA bayrağı, pixman yedeği,
  kullanıcı yapılandırmasının tercihi, oturum içinde ve root olarak reddetme, `--dry-run`; yeni betikler var, çalıştırılabilir ve
  `bash -n` geçer; PKGBUILD her kaynağı kurar ve SKIP sayısı kaynak sayısına eşittir; kısayol listesi (`kisayollar.tsv`) ile
  `sway-config` iki yönde tutarlıdır; ipucu dosyasında en az 25 tekil ipucu vardır; karşılama turu (`--metin`, işaretli `--ilk`);
  ipuçlarının açılıp kapatılması; iptal edilen menüler hiçbir şey başlatmaz; program kurma enjekte edilen metni çalıştırmaz;
  her waybar modülünün ipucu vardır ve JSON geçerlidir; duvar kâğıdı 1920x1080 ve 1.5 MB altındadır; kullanılan her program bir
  `depends` paketine eşlenir. Testler geçici bir HOME ve sahte programlarla çalışır; gerçek kullanıcı dizinine dokunmaz.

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
- Anlık görüntüler `/boot` (ESP) bölümünü kapsamaz; geri alma yalnızca kök alt birimini (`@`) döndürür.

---

<a id="english"></a>

# TILOS (Secure Boot)

TILOS is a personal live ISO and installer built on top of the Arch Linux archiso profile.
Goal: the live ISO and the installed system boot with UEFI Secure Boot **enabled**; the user should not have to turn Secure Boot off in the BIOS.

TILOS is an unofficial project. It is not affiliated with Arch Linux or the Arch Linux team. It is a layer built on top of the Arch Linux archiso profile (`releng`) and its packages.

**Status (2026-12-19):**

- The live ISO was tested with Secure Boot **enabled**:
  - In QEMU (OVMF) and in Windows Hyper-V (Generation 2, Secure Boot template "Microsoft UEFI Certificate Authority"): without the key enrolled, shim rejects the image ("Verification failed: (0x1A) Security Violation"). After `EFI/ENROLL-KEY.cer` is enrolled, the live system boots and `mokutil --sb-state` prints "SecureBoot enabled".
- Installation was tested in Hyper-V with archinstall using the TILOS preset (the test configuration was non-interactive):
  - The installation completed. The installed disk booted with Secure Boot enabled after the machine's own key was enrolled.
  - The UKI, vmlinuz and systemd-boot were signed with the machine's key. When the `linux` package was reinstalled, the new UKI was signed automatically and booted.
- btrfs (Hyper-V, 2026-12-19): a clean installation, automatic snapshots, `tilos-btrfs --geri-al`, and the automatic repair and signing of the UKI after restoring a snapshot with a different kernel version were tested with Secure Boot on.
- Not tested: real hardware; installing the proprietary NVIDIA driver; dual boot alongside Windows; the interactive `kur` menu itself (the test used the same preset).

Screenshots were taken in a Hyper-V test VM (Generation 2, Secure Boot on). On real hardware the screens look the same, but colours and resolution may differ.

![TILOS live system: boot banner, fastfetch, colour palette and the "Kurulum için: kur" line](assets/screenshots/canli-sistem.png)
*Live system: running in a Hyper-V virtual machine with Secure Boot on.*

## Quick start (USB)

Short path for end users:

1. Back up the USB drive; all data on it will be erased. Write the ISO with Rufus in **DD Image** mode (use `dd` on Linux).
2. If Windows uses BitLocker, keep the BitLocker recovery key at hand; firmware changes may cause BitLocker to switch to the recovery screen.
3. Boot from the USB drive. Keep Secure Boot **ON** (e.g. F12 on Lenovo).
4. On first boot, "Security Violation" is shown: press Enter, then press a key within a few seconds to open MokManager. Follow the steps in [One-time key enrolment](#en-one-time-key-enrolment).
5. After the restart, the live system logs in as root. Check the Secure Boot state with `mokutil --sb-state`, the graphics cards with `tilos-gpu --list`, and the processor with `tilos-cpu --list`.
6. Run `kur` for installation only after backing up your data. Installing alongside Windows has not been tested.

## Boot chain

The live ISO and the installed system use the same chain:

1. The firmware opens `EFI/BOOT/BOOTx64.EFI`. This is Debian's Microsoft-signed **shim**.
2. shim loads `grubx64.efi`. This is **systemd-boot**, signed with the TILOS key. shim looks for this file name.
3. `mmx64.efi` (MokManager) sits next to shim. If the key is not enrolled, shim opens it.
4. systemd-boot opens the kernel or UKI signed with the TILOS key.

On the installed system the chain is under `ESP/EFI/tilos/`. Each machine generates its own key, so the key is enrolled separately on each machine.

### What is signed and what is protected

- **If a UKI is used** (the default in the installer): the kernel, initramfs and kernel command line are in a single signed file. If it is modified, Secure Boot rejects the boot. The initramfs and the command line are therefore protected too.
- **If no UKI is used** (plain `vmlinuz` and a separate initramfs): only the kernel is signed. **The initramfs and the command line are not protected**; anyone with physical access can modify the initramfs.

<a id="en-one-time-key-enrolment"></a>
## One-time key enrolment

Key enrolment is done twice: once for the live ISO and once for the installed system.

![Without the key enrolled, shim rejects the image: "Verification failed: (0x1A) Security Violation"](assets/screenshots/secure-boot-reddi.png)
*First boot without the key enrolled: shim rejects the image with "Security Violation".*

When MokManager (the blue or grey shim screen) opens:

1. Select **Enroll key from disk** (not `Enroll MOK`).

   ![MokManager menu: Continue boot, Enroll key from disk, Enroll hash from disk](assets/screenshots/mokmanager-menu.png)
   *MokManager menu: select "Enroll key from disk".*

2. Go to and select `EFI/ENROLL-KEY.cer`. On the live ISO this is the ISO's key; on the installed system it is that machine's own key. Before enrolling, check that the name is **TILOS ISO Secure Boot MOK**; on the installed system the name starts with **TILOS MOK**.

   ![File picker in EFI/: BOOT/ and ENROLL-KEY.cer](assets/screenshots/mokmanager-dosya.png)
   *File picker in EFI/: BOOT/ and ENROLL-KEY.cer.*

   ![Key details: CN=TILOS ISO Secure Boot MOK and fingerprint](assets/screenshots/mokmanager-anahtar.png)
   *Key details: CN=TILOS ISO Secure Boot MOK and its fingerprint.*

3. Answer **Yes** to the **Enroll the key(s)?** question.

   ![Key enrolment confirmation: Enroll the key(s)? No / Yes](assets/screenshots/mokmanager-onay.png)
   *Enroll the key(s)? prompt: choose Yes.*

4. Restart with **Reboot**.

## Build

Requirements (Arch-based system, normal user, passwordless `sudo`):

- `git`, `base-devel` (`makepkg`), `bsdtar` (libarchive), `sbsigntools`, `openssl`, `binutils` (`objdump`)
- The `mkarchiso` from the `archiso` package is **not used**; the build uses its own copy of `mkarchiso`, taken from the v92 commit.
- `arch-install-scripts` (`pacstrap`, `arch-chroot`), `dosfstools`, `mtools`, `libisoburn` (`xorrisofs`), `squashfs-tools`
- Not `pacman-contrib`; `pacman-conf` and `repo-add` (these come with `pacman`)
- `util-linux` (`findmnt`, `sfdisk`), `wget`
- For virtual machine testing: `qemu-base`, `edk2-ovmf`, `virt-firmware`
- Internet: `aur.archlinux.org` (yay-bin repository) and `github.com` (yay version file) must be reachable

Command:

```sh
./build.sh
```

`build.sh` runs the following steps in order: generates the MOK key if none exists (`scripts/make-keys.sh`); runs the preparation (`scripts/prepare.sh`: fetches archiso at a fixed commit, applies the patches and the `overlay/` directory, builds the TILOS packages and sets up the local `[tilos]` repository); calls `mkarchiso`; and writes the ISO to `out/`. At the end it verifies the ISO with `scripts/verify-iso.sh`. Because `mkarchiso` requires root, it runs with `sudo`; the signing variables are passed through with `sudo env`.

Fixed external sources are in `upstream.lock`: the archiso repository and its commit, the yay-bin AUR repository and its commit, and the version (`YAY_VERSION`). If the version changes, `upstream.lock` is updated and the ISO is rebuilt. The URLs and SHA256 values of the Debian shim packages are in `packages/tilos-secureboot/PKGBUILD`.

## Keys

- `keys/iso-MOK.key`: **private key.** It must stay on this machine only. It does not go into the ISO, a package or git (`keys/` is in `.gitignore`). If you lose it, new ISOs cannot be signed with the old ISO key, and the key enrolled in old ISOs will no longer work.
- `keys/iso-MOK.crt` and `keys/iso-MOK.cer`: public certificate. The `.cer` (DER) file goes into the ISO as `EFI/ENROLL-KEY.cer`.

Store the private key on an offline backup disk and restrict the permissions of the backup. The key generation script does not overwrite existing files.

## Testing in a virtual machine

Try it in a virtual machine before real hardware. There are separate instructions for QEMU (Linux) and Hyper-V (Windows).

### QEMU

```sh
scripts/test-vm.sh out/<iso-dosyası>.iso            # yalnızca Microsoft anahtarları: shim reddetmeli
scripts/test-vm.sh --mok out/<iso-dosyası>.iso      # ISO sertifikası MokList'te: canlı sisteme gelmeli
```

The first command (Microsoft keys only) should be rejected by shim; the second (ISO certificate in MokList) should boot the live system. The `<iso-dosyası>` placeholder stands for the ISO file name.

The script does not touch disks: it creates an OVMF variable file and a 40 GB qcow2 disk under `build/vm/`. Without KVM it runs with TCG and is slow. A screenshot can be taken with `--headless --monitor SOKET`, where `SOKET` is the monitor socket path.

### Hyper-V (Windows)

Requirement: Windows Pro or Enterprise with Hyper-V enabled.

- Create a Generation 2 virtual machine.
- Turn on Secure Boot and set the template to **"Microsoft UEFI Certificate Authority"**. The default "Microsoft Windows" template makes shim reject the image.
- Memory: 4 GB. Attach the ISO to the DVD drive and an empty virtual hard disk as the disk. Network: "Default Switch".
- In Hyper-V the disk appears as `/dev/sda` (in QEMU the virtio disk is `/dev/vda`). For this reason the `device` field in `tests/install/test-only-install.json`, used in the installation test, must be edited to `/dev/sda`.

Check on the live system (in both environments): `mokutil --sb-state` (should print "SecureBoot enabled") and `bootctl status`.

## Installation (live ISO)

In the live environment the session opens as root; `sudo` is not needed:

```sh
kur
```

`kur` checks UEFI and the internet connection (`iwctl` is used for wireless), then opens archinstall's normal interactive menu. The preset (`/usr/share/tilos/install-preset.json`) sets: systemd-boot and UKI, Turkish keyboard layout (`trq`), console font (`ter-v16n`), time zone `Europe/Istanbul`, and the packages `tilos-secureboot`, `tilos-gpu`, `tilos-cpu`, `tilos-btrfs`, `tilos-shell`, `tilos-desktop`, `yay-bin`, `base-devel`, `git`. The network manager is NetworkManager (`nm`). The disk, user and password are **not** in the preset; all of them are selected in the menu.

If you partition the disk manually in the archinstall menu, the FAT32 `/boot` partition must have both the `boot` and `esp` flags; otherwise archinstall fails with "Could not detect ESP".

At the end of the installation, `tilos-post-install` runs on the target system (before genfstab):

- It removes the live environment's `[tilos]` repository from the target `pacman.conf`.
- It syncs the ESP with the machine key using `tilos-sb-sync`.
- It installs zsh and writes a one-line `~/.zshrc` for each user.
- It sets the console font and installs `/etc/issue` and the console palette.
- If the root filesystem is btrfs, it installs `snapper` and `snap-pac` (details: `tilos-btrfs`; a failure does not stop the installation).

![End of archinstall: UKI built, 99-tilos-sign hook ran, "Installation completed without any errors"](assets/screenshots/kurulum-tamam.png)
*End of archinstall: the UKI was built, the `99-tilos-sign` hook ran, and the installation completed without errors.*

![Installed system booted from disk with Secure Boot: "tilos login:"](assets/screenshots/kurulu-giris.png)
*After the machine's key was enrolled, the installed system booted from disk with Secure Boot on.*

If the bootloader is not systemd-boot, the installation does not fail; a warning is shown that Secure Boot will not work.

## On the installed system

- `tilos-sb-sync [--esp YOL] [--no-nvram]`: syncs the ESP and signs the kernels and UKIs that belong to this machine (`ESP/EFI/Linux/arch-*.efi`, `ESP/vmlinuz-linux*`, and `ESP/<machine-id>/...` in the kernel-install layout). In the command above, `YOL` is the path argument for `--esp`. It does not touch files from other vendors. A separate XBOOTLDR layout (`/boot` separate from the ESP) is not supported and is explicitly rejected.
- `/usr/lib/initcpio/post/99-tilos-sign`: when mkinitcpio produces a kernel or UKI, this hook signs it. The signature is written atomically. If there is no key, it does nothing.
- The pacman hook `zz-tilos-sb.hook` runs after mkinitcpio's `90-mkinitcpio-install.hook`. After installation and updates it runs `tilos-sb-sync --if-configured`.
- `95-tilos-sign.install`: signs the kernel when kernel-install copies it.

![sbverify output: UKI, vmlinuz-linux and grubx64.efi signed with the machine's key](assets/screenshots/imza-dogrulama.png)
*The boot files (UKI, vmlinuz-linux, grubx64.efi) are signed with the machine's own key.*

To remove the live ISO key from the installed system (optional), using the `iso-MOK.cer` file:

```sh
sudo mokutil --delete /yol/iso-MOK.cer
```

The command asks for a password and, at the next restart, requires confirmation in MokManager. The machine's own key remains.

### tilos-gpu

`tilos-gpu` detects graphics cards with `lspci -nn` and suggests a driver:

- Intel: `mesa vulkan-intel intel-media-driver`. AMD: `mesa vulkan-radeon`.
- NVIDIA, by PCI device ID: Turing and newer (`>= 0x1e00`) `nvidia-open-dkms` (official repository); Maxwell/Pascal/Volta (`0x1340`–`0x1dff`) the AUR package base `nvidia-580xx-utils` or `nouveau`; Kepler (72 IDs and `0x137D`) the AUR package base `nvidia-470xx-utils` or `nouveau`; others and unknown IDs `nouveau`. The default is `nouveau`.
- Hybrid (iGPU + NVIDIA): `nvidia-prime` is added.

AUR package bases produce `-utils` and `-dkms` packages together, and both are installed in a single pacman transaction: the `nvidia-580xx-utils` base installs `nvidia-580xx-utils` and `nvidia-580xx-dkms`; the `nvidia-470xx-utils` base installs `nvidia-470xx-utils` and `nvidia-470xx-dkms`. Kernel headers are installed before the DKMS module is built.

Usage: `tilos-gpu --list` (detect only), `tilos-gpu --dry-run` (show what would be installed), `tilos-gpu` (install). AUR packages are submitted by users: the PKGBUILD and the `.install` file are shown and a single explicit confirmation is requested. The build runs as a normal user, not as root. An existing driver is not removed before the new driver is installed.

On the test build machine, `nvidia-580xx-dkms` version 580.196.11 was built and installed inside a chroot for the `7.3.9-arch1-1` kernel. Not tried on real hardware.

### tilos-cpu

`tilos-cpu` detects the processor via `/proc/cpuinfo` and suggests microcode and power management packages:

- Intel (physical machine): `intel-ucode` (microcode: patches for processor errors and security fixes) and `thermald` (reduces overheating and unnecessary throttling; `thermald.service` is enabled).
- AMD (physical machine): `amd-ucode`. The amd-pstate driver is built into the kernel; no extra package is needed.
- Laptop (physical machine and battery): `power-profiles-daemon` (balanced, power saver and performance profiles; `power-profiles-daemon.service` is enabled). It is not suggested if `tlp` or `auto-cpufreq` is already installed, because two power managers would conflict.
- Physical machine: `lm_sensors` (temperature and fan readings with the `sensors` command; no service).
- Virtual machine (`hypervisor` flag in cpuinfo): microcode, thermald and the power profile are not suggested; the host applies the microcode. A virtual battery in a virtual machine does not count as a laptop.

Packages come only from the official repository (there is no AUR). The packages to install are installed in a single `pacman -S --needed` transaction; already installed packages are skipped, and only the services of the packages in this list are enabled. No package is removed. It runs as root or with `sudo`.

Usage: `tilos-cpu --list` (detect only), `tilos-cpu --dry-run` (show the command), `tilos-cpu` (install; confirmation is requested before installation).

When microcode is installed, the initramfs/UKI is regenerated by mkinitcpio's pacman hook (`usr/lib/firmware/*` is watched). TILOS's Secure Boot hook signs the new UKI automatically. Restart the machine for the microcode to take effect.

### tilos-btrfs

Choosing **btrfs** as the root filesystem is recommended: select btrfs in archinstall's disk menu. If you do, `tilos-post-install`
installs `snapper` and `snap-pac` during installation, and on first boot `tilos-btrfs` sets up:

- A snapper configuration for the root subvolume `@`. Snapshots are kept in a top-level `@snapshots` subvolume and mounted at
  `/.snapshots`. If archinstall created `/.snapshots` nested inside `@` and it is empty, it is moved automatically; if it holds
  snapshots, it is not deleted and a warning is shown.
- Timers: `snapper-timeline` (5 hourly and 7 daily snapshots), `snapper-cleanup`, and the btrfs scrub
  (`btrfs-scrub@-.timer`). If a separate `/home` exists, the same limits apply to the snapper home configuration.
- A first snapshot named `TILOS ilk kurulum` (TILOS first install).
- `snap-pac`: one snapshot before and one after every pacman transaction.

btrfs-assistant (graphical interface) is installed only when a desktop session is detected. If you add a desktop later, run
`sudo tilos-btrfs --gui`.

Usage:

- `tilos-btrfs --list`: shows the status; changes nothing.
- `tilos-btrfs --dry-run`: shows the commands that would run; changes nothing.
- `sudo tilos-btrfs`: shows the plan, asks for confirmation, and applies it. If the root is not btrfs it does nothing; if the root
  subvolume is not `@` it refuses.
- `sudo tilos-btrfs --geri-al N`: restores the root to snapshot N (numbers: `snapper -c root list`). It always asks for
  confirmation. The current root is kept as `@.yedek-DATE-TIME`, which remains after the restore; to delete it, mount the top level
  and run `btrfs subvolume delete`. It works only with the `@snapshots` layout. Reboot after the operation.

Snapshots do not cover the `/boot` (ESP) partition. The kernel in a restored root can be older than the UKI on the ESP. In that case
`tilos-btrfs-cekirdek.service`, which runs before login, copies the root's kernel to `/boot`, rebuilds the UKI with `mkinitcpio -P`
(`99-tilos-sign` signs it), syncs the ESP with `tilos-sb-sync`, and reboots the system once by itself. So that this works, the
installation writes `/etc/mkinitcpio.conf.d/tilos-btrfs.conf`, which embeds the ESP's vfat and NLS modules in the UKI. The automatic
repair is not retried for the same kernel (marker `/var/lib/tilos-btrfs/cekirdek-denendi`); in that case a manual repair is needed.

Booting a snapshot directly from the boot menu is not supported: systemd-boot and a signed UKI are used, and grub-btrfs does not
apply. Use the command above to roll back.

### AUR (yay)

yay is the AUR helper and is pre-installed on TILOS (as on EndeavourOS). The package comes from the local `[tilos]` repository as `yay-bin`; its version is fixed in `upstream.lock` (`YAY_VERSION`). During the build, the AUR repository is pulled at this fixed commit; source addresses and sha256 values are verified by makepkg. `base-devel` and `git` are also installed, because they are needed to build AUR packages.

Usage (as a normal user; do not run yay with `sudo`):

```sh
yay -S paket     # installs a package from AUR or the official repository
yay -Syu         # updates official repositories and AUR packages; yay itself is also updated from AUR
```

In the commands above, `paket` is a placeholder for the package name. The first command installs a package from AUR or the official repository; the second updates the official repositories and AUR packages, and yay itself is updated from AUR too.

Warning: AUR packages are written by users; the Arch team and TILOS do not review them. Before installing, read the PKGBUILD that yay shows and the change diff. If you see an unexpected download, a suspicious command or a source you do not recognise, do not install. The install step runs with root privileges, so a malicious package can compromise the system.

Kernel modules from AUR (DKMS) are not signed with the TILOS key. These modules load because the Arch kernel does not require module signatures; see the NVIDIA item under [Known limitations](#en-known-limitations). For NVIDIA drivers, `tilos-gpu` uses its own AUR flow; you do not need to install them manually with yay.

### tilos-shell

zsh, zsh-autosuggestions, zsh-syntax-highlighting, starship, fzf, eza, bat, fastfetch, JetBrains Mono Nerd Font, Terminus console font. Settings are under `/usr/share/tilos-shell/`. The user's `~/.zshrc` only calls `/usr/share/tilos-shell/zshrc`; the rest can be edited freely. In the console (TERM=linux) a prompt without Nerd Font icons is used. The greeting (fastfetch) runs only in an interactive login shell, once per session. `rm`, `cp` and `mv` are not replaced with aliases.

### tilos-desktop

![TILOS desktop: terminals and the file manager side by side, bar with buttons on top](assets/screenshots/masaustu.png)
*Windows arrange themselves side by side (Hyper-V, Secure Boot on).*

| TILOS menu (`Super+Space`) | First-login tour |
|---|---|
| ![TILOS menu: a list of everyday tasks](assets/screenshots/masaustu-menu.png) | ![First page of the welcome tour](assets/screenshots/masaustu-tur.png) |

A desktop built on Sway (a Wayland tiling window manager) that starts from the console. It is designed so that someone
who knows nothing about Linux can use it: the tour, the menu and the shortcut list explain everything. You keep working
in the console; graphical applications such as the browser, file manager or settings open in their own windows.

The look is inspired by [madic-creates/Sway-DE](https://github.com/madic-creates/Sway-DE) (MIT licence): the boxed thin
bar, the numbered screens with icons, the wallpaper and the categorised shortcut list come from that idea. No file or
image was copied from that repository; all TILOS files were written in this repository.

Packages: sway, swaybg, swaylock, swayidle, foot, waybar, fuzzel, mako, libnotify, autotiling, Firefox, Thunar,
pavucontrol, PipeWire and WirePlumber, grim, slurp, wl-clipboard, brightnessctl, xdg-desktop-portal-wlr and -gtk,
polkit-gnome, xorg-xwayland, Noto fonts, dbus, less. The packages come from the official repositories and are downloaded
during installation; they are not in the live ISO's package list.

#### What you see at first login

- **Welcome tour**: the first session opens a six-page tour. It does not open again once the file
  `~/.config/tilos/hosgeldin-goruldu` exists.
- **Top bar**: on the left the **TILOS** button (opens the menu) and the screens; in the middle the title of the open
  window; on the right the Help and Tips buttons, volume, network, battery and clock, plus buttons to close the active
  window and to open the session menu (power).
- **TILOS menu** (`Super+Space`): opening applications, the internet, files, a terminal, Wi-Fi, sound, screenshots,
  searching for and installing programs, system updates, backups, the tour and session actions, all in one list.
  Options for programs that are not installed are not shown.
- **Help** (`Super+F1`): the shortcut list. Type to search; Enter performs the action you selected, Esc closes it.
- **Tips**: they arrive as notifications when the session starts and with `Super+I`.

#### The most useful shortcuts

Super is the Windows key on your keyboard.

| Key | Action |
|---|---|
| `Super+Space` | TILOS menu: everyday tasks in one list |
| `Super+Enter` | terminal |
| `Super+D` | open an application: type its name and press Enter |
| `Super+B` / `Super+E` | web browser / files |
| `Super+F1` | shortcut list (type to search) |
| `Super+I` | a random tip |
| `Super+Q` | close the active window |
| `Super+F` | toggle fullscreen |
| `Super+Shift+Space` | make the window floating / undo |
| `Super+arrow keys` or `Super+H J K L` | change focus; add `Shift` to move the window |
| `Super+1` … `Super+9` | switch to a screen; add `Shift` to move the window to that screen |
| `Super+R` | resize the window with the arrow keys; Esc leaves |
| `Super+Escape` | lock the screen |
| `Super+Shift+E` | session menu: lock, log out, restart, shut down |
| `Print` / `Shift+Print` | whole screen (Pictures folder) / select an area and copy it to the clipboard |
| volume and brightness keys | volume, mute, microphone and brightness |

The keyboard layout is read from `/etc/vconsole.conf` (`XKBLAYOUT`; if it is missing and `KEYMAP` starts with `tr`, the
Turkish layout is used). The number keys also work on the Turkish Q layout.

#### Welcome tour and tips

- To open the tour again: `Super+Space`, then "Tanıtım turu" (welcome tour); or run `tilos-hosgeldin` in a terminal.
- To read the tour as text: `tilos-hosgeldin --metin`.
- To turn off tips: `tilos-ipucu --kapat`. While they are off, no tip appears when the session starts. To turn them back
  on: `tilos-ipucu --ac`.

#### Customisation

- Files `~/.config/tilos/sway.d/*.conf` are read at the end of the Sway configuration. For example, the line
  `bindsym $mod+t exec foot` adds a new shortcut. Such shortcuts do not appear in the Super+F1 list, which only shows the
  shortcuts shipped with the package.
- If `~/.config/sway/config` exists, the packaged configuration is not used at all; you can write the whole configuration
  yourself.
- The wallpaper, bar, foot, fuzzel and mako settings are under `/usr/share/tilos-desktop/` and are passed explicitly by
  Sway on the command line; your own files such as `~/.config/waybar` do not change them.

#### Starting, leaving and logs

- `tilos-masaustu`: starts Sway. It refuses to run inside a graphical session or as root.
- `tilos-masaustu --dry-run`: shows the keyboard layout, the renderer, the configuration file and the command it would
  run; it starts nothing.
- To return to the console, press `Super+Shift+E` and choose "Oturumu kapat" (log out). While Sway runs, `Ctrl+Alt+F2`
  switches to tty2; tty2-6 remain plain consoles.
- Log: `~/.local/state/tilos/sway.log`. If Sway exits with an error, the console shows this path.
- To turn off the automatic start: `mkdir -p ~/.config/tilos && touch ~/.config/tilos/konsol`.

NVIDIA: if the proprietary NVIDIA driver is loaded, `tilos-masaustu` starts Sway with `--unsupported-gpu` and prints one
line saying so. Sway does not officially support this driver, so a black screen or instability is possible. Not tested on
real hardware. Without a render node (virtual machines) software rendering (pixman) is used.

Login screen: if you choose another desktop in the archinstall menu, that desktop's login screen (display manager) is
installed. In that case `tilos-masaustu` does not start automatically on tty1; you can select the Sway session from that
login screen.

Network: the preset selects NetworkManager (`nm`); the bar shows the network status. To connect from the console, use
`nmtui`. If you chose btrfs, `tilos-btrfs` also installs btrfs-assistant; it is started with `pkexec`, and polkit-gnome
provides its password prompt.

**Testing status:** tried in Hyper-V with Secure Boot on, on a freshly installed system with software rendering: the tour,
menu, shortcut search, tips, installing a program from the menu, screenshots and the session menu. Not tested on real
graphics cards, with NVIDIA, Wi-Fi, sound or the brightness keys.

## Verification

- `scripts/verify-iso.sh ISO`: checks that shim is signed by both Microsoft CAs; that `grubx64.efi` is signed with the ISO key and contains `.sbat`; that the kernels are signed; that `shellx64.efi` and unsigned memtest files are absent; that the private key is absent from the ISO tree and from `airootfs.sfs`; and that the local `[tilos]` repository, including the `tilos-desktop` package, is inside the ISO.
- `tests/gpu/run-tests.sh`: suggestion checks for `tilos-gpu` with fake `lspci` output (cards: Intel, AMD, NVIDIA Turing/Maxwell/Kepler/Fermi, hybrid and unknown).
- `tests/cpu/run-tests.sh`: suggestion checks for `tilos-cpu` with fake `cpuinfo` and battery directories (Intel and AMD laptops, Intel desktop, Intel virtual machine, laptop with tlp, microcode already installed, unknown vendor, `--dry-run`, and cancellation without confirmation).
- `tests/btrfs/run-tests.sh`: checks for `tilos-btrfs` with a fake mount table, session and kernel directories (not btrfs, desktop present or absent, packages already installed, root not `@`, `--dry-run`, cancellation without confirmation, rollback preconditions, kernel match).
- `tests/desktop/run-tests.sh`: `tilos-masaustu` keyboard layout (vconsole and the `tr` fallback), NVIDIA flag, pixman fallback,
  preference for the user's configuration, refusal inside a session and as root, `--dry-run`; the new scripts exist, are executable and pass `bash -n`;
  every PKGBUILD source is installed and the SKIP count matches; the shortcut list and `sway-config` agree in both directions; at least 25 unique tips;
  the tour (`--metin`, `--ilk` with a marker); tips on and off; cancelled menus start nothing; program installation does not run injected text;
  every waybar module has a tooltip and the JSON parses; the wallpaper is 1920x1080 under 1.5 MB; every program used maps to a `depends` package.
  The tests use a temporary HOME and stub programs and do not touch the real home directory.

<a id="en-known-limitations"></a>
## Known limitations

- Only **systemd-boot** is supported. Another bootloader can be selected in the installer menu, but in that case Secure Boot does not work and the installer warns about it.
- In MokManager the installed system's ESP has no volume label, so the device appears as a long path (e.g. "PciRoot(...)/..."). Select this entry, then select `EFI/ENROLL-KEY.cer`.
- The machine's key is generated during installation; the certificate name includes the machine name (hostname) chosen during installation.
- NVIDIA drivers (DKMS and AUR) are not signed with the TILOS key. On the Arch kernel, `CONFIG_MODULE_SIG_FORCE` is off and `CONFIG_LOCK_DOWN_IN_EFI_SECURE_BOOT` is absent, so automatic lockdown does not activate when Secure Boot is on. Loading an unsigned NVIDIA module is therefore expected. Not tested on real hardware.
- Some new computers, especially Lenovo models, have a BIOS setting such as "Allow Microsoft 3rd Party UEFI CA". This setting must be ON; if it is OFF, the Microsoft-signed shim is not loaded.
- The machine's key is stored on the installed disk and is readable only by root. This does not protect against malware that has already obtained root privileges.
- Debian removes old `.deb` files. If the build cannot find the shim package, fetch the same file from snapshot.debian.org or update the URL and SHA256 values in `packages/tilos-secureboot/PKGBUILD`.
- x86_64 only. The UEFI memory test (memtest86+ EFI) and the edk2 shell were removed: they are unsigned and cannot run under Secure Boot. The BIOS memtest is kept.
- When archiso or Arch packages change, the patches may stop matching; `upstream.lock` only pins the specified commit.
- Snapshots do not cover the `/boot` (ESP) partition; rollback restores only the root subvolume (`@`).
