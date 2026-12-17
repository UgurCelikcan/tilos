# GuvenOS (Secure Boot)

GuvenOS, EndeavourOS tabanlı kişisel bir canlı ISO ve kurulum sistemi için derleme projesidir.
Hedef: canlı ISO ve kurulu sistem UEFI Secure Boot **açıkken** açılsın; kullanıcının BIOS'ta Secure Boot'u kapatması gerekmesin.

Bu proje resmî değildir ve EndeavourOS ekibiyle bir bağlantısı yoktur. EndeavourOS'un ISO profili ve paketleri üzerine yapılmış bir katmandır.

**Durum: HENÜZ DERLENMEDİ VE DENENMEDİ.** Bu depo yalnızca yapı ve betikleri içerir. Gerçek bir ISO üretilip sanal makinede ve gerçek donanımda denenmeden kullanılmamalıdır.

## Önyükleme zinciri

Canlı ISO ve kurulu sistem aynı zinciri kullanır:

1. Firmware, `EFI/BOOT/BOOTx64.EFI` dosyasını açar. Bu, Debian'ın Microsoft imzalı **shim** dosyasıdır.
2. shim, `grubx64.efi` dosyasını yükler. Bu, **systemd-boot**'un GuvenOS anahtarıyla imzalanmış hâlidir. shim bu dosya adını arar.
3. `mmx64.efi` (MokManager) shim'in yanında durur. Anahtar kayıtlı değilse shim onu kendiliğinden açar.
4. systemd-boot, GuvenOS anahtarıyla imzalanmış çekirdeği (`vmlinuz-*`) açar.

Kurulu sistemde aynı zincir `EFI/guvenos/` altında bulunur ve her makine kendi anahtarını üretir. Bu yüzden her makinede anahtar ayrıca kaydedilmelidir.

## Tek seferlik anahtar kayıtları

Anahtar kaydı iki kez yapılır: bir kez USB/ISO için, bir kez kurulu sistem için.

MokManager (mavi/gri Shim ekranı) açıldığında İngilizce menü adlarıyla şu adımlar izlenir:

1. **Enroll key from disk** seçin (`Enroll MOK` değil).
2. Dosya listesinde `EFI/ENROLL-KEY.cer` dosyasına gidin ve seçin. Kurulum USB'si için bu ISO'nun anahtarıdır; kurulu sistemde ise o makinenin kendi anahtarıdır.
3. **Enroll the key(s)?** sorusuna **Yes** deyin.
4. **Reboot** ile yeniden başlatın.

## Derleme

Gereksinimler (Arch tabanlı, normal kullanıcı, `endeavouros` deposu etkin):

- `git`, `base-devel` (`makepkg`), `bsdtar` (libarchive), `sbsigntools`, `openssl`, `binutils` (`objdump`)
- `arch-install-scripts` (`pacstrap`, `arch-chroot`), `dosfstools`, `mtools`, `libisoburn` (`xorrisofs`), `squashfs-tools`
- `imagemagick`, `wget`, `sudo`, `util-linux` (`sfdisk`)
- Sanal makine testi için: `qemu-desktop`, `edk2-ovmf`, `virt-firmware`

Komutlar:

```sh
./build.sh
```

`build.sh` sırasıyla şunları yapar: MOK anahtarı yoksa üretir (`scripts/make-keys.sh`), hazırlığı çalıştırır (`scripts/prepare.sh`), `mkarchiso`'yu çağırır ve ISO'yu doğrular (`scripts/verify-iso.sh`). `mkarchiso`, upstream `run_before_squashfs.sh` içindeki `arch-chroot` çağrısı yüzünden root gerektirir; bu yüzden `sudo` ile çalışır ve imzalama değişkenlerini `sudo env` ile geçirir.

Sabit dış kaynaklar `upstream.lock` içindedir: EndeavourOS-ISO ve PKGBUILDS depoları ile Debian shim paketleri.

## Anahtarlar

- `keys/iso-MOK.key`: **özel anahtar.** Yalnızca bu makinede kalmalıdır. ISO'ya, pakete veya git'e girmez (`keys/` `.gitignore` içindedir). Kaybederseniz yeni ISO'lar eski ISO anahtarıyla imzalanamaz.
- `keys/iso-MOK.crt` ve `keys/iso-MOK.cer`: genel sertifika. `.cer` (DER) ISO içine `EFI/ENROLL-KEY.cer` olarak girer.

Özel anahtarı çevrimdışı bir yedek diskte saklayın ve yedeğin izinlerini kısıtlayın.

Anahtar üretme betiği `keys/iso-MOK.key`, `keys/iso-MOK.crt` veya `keys/iso-MOK.cer` dosyalarından biri zaten varsa hiçbir şey üretmeden çıkar; üzerine yazmaz.

## Sanal makinede test

Gerçek donanımdan önce mutlaka sanal makinede deneyin:

```sh
scripts/test-vm.sh build/eos-iso/out/<iso-dosyası>.iso
```

Betik, Microsoft anahtarları kayıtlı ve Secure Boot açık bir OVMF değişken dosyası üretir (`build/vm/`), 40 GB'lık bir qcow2 disk oluşturur ve QEMU'yu açar. Değişken dosyası kalıcıdır; MOK kaydı yeniden başlatmalarda kalır.

Açılış sonrası canlı sistemde kontrol: `mokutil --sb-state` (SecureBoot enabled olmalı) ve `bootctl status`.

## Kurulu sistemde

Kurulum sırasında `guvenos-installer-hook` hedef sisteme `guvenos-secureboot` paketini kurar ve `guvenos-sb-sync` ile ESP'yi eşitler. Bu betik:

- `/etc/guvenos-secureboot/` altında makineye özel anahtar üretir (dizin 0700, anahtar 0600),
- shim, imzalı systemd-boot ve MokManager'ı `ESP/EFI/guvenos/` ile `ESP/EFI/BOOT/` altına yazar,
- çekirdekleri imzalar (`ESP/<token>/<sürüm>/` altındaki `linux` ve `vmlinuz*`),
- NVRAM'de `GuvenOS` girişini ekler ve öne alır; yalnızca bu ESP'ye ait imzasız systemd-boot girişini kaldırır.

Pacman kancası (`zz-guvenos-sb.hook`) ve kernel-install eklentisi (`95-guvenos-sign.install`) sonraki güncellemelerde aynı işi yapar.

Kurulu sistemde ISO anahtarını kaldırmak için (isteğe bağlı) yedeklediğiniz `iso-MOK.cer` dosyasıyla:

```sh
sudo mokutil --delete /yol/iso-MOK.cer
```

Komut bir parola ister ve yeniden başlatmada MokManager'da onay gerektirir. Makinenin kendi anahtarı kalır.

## Bilinen sınırlar

- Yalnızca **systemd-boot** desteklenir. Kurulum sihirbazının bootloader sayfasında yalnızca systemd-boot görünür (GRUB ve "bootloader yok" seçenekleri gizlenir; `patches/calamares/0001-bootloader-only-systemd-boot.patch`). Kurulum kancası yine de GRUB hedeflerini açık bir hatayla reddeder. BIOS kurulumunda kanca Secure Boot adımını atlar ve GRUB kullanılır.
- Bazı yeni bilgisayarlar, özellikle Lenovo modelleri, "Allow Microsoft 3rd Party UEFI CA" gibi bir BIOS ayarı içerir. Bu ayar AÇIK olmalıdır; kapalıysa Microsoft'un imzaladığı shim yüklenmez. Secure Boot'un kendisi yine açık kalır.
- Makinenin anahtarı kurulu diskte durur ve yalnızca root tarafından okunabilir. Bu, root yetkisi zaten ele geçirmiş kötü amaçlı yazılıma karşı koruma sağlamaz.
- Debian eski `.deb` dosyalarını kaldırır. Derleme shim paketini bulamazsa aynı dosyayı snapshot.debian.org'dan alın veya `packages/guvenos-secureboot/PKGBUILD` içindeki URL ve SHA256 değerlerini yeni sürümle güncelleyin.
- Yalnızca **x86_64**.
- **NVIDIA** ve diğer DKMS modülleri Secure Boot altında doğrulanmamıştır; imzasız modüller yüklenmeyebilir.
- **initramfs imzalanmaz.** Fiziksel erişimi olan biri initramfs'i değiştirebilir. Bu düzen, çekirdek ve önyükleyici bütünlüğünü korur, initramfs'i korumaz.
- UEFI bellek testi (memtest86+ EFI) ve edk2 kabuğu kaldırıldı; imzasız olduklarından Secure Boot altında açılamazlar. BIOS memtest korunur.
- Upstream EndeavourOS ISO ve calamares değişirse patch'ler uyum sağlamayabilir; `upstream.lock` ve calamares yaması (`patches/calamares/`) yalnızca belirtilen sürümleri tanımlar.
