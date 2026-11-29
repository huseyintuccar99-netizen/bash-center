# BASH CONTROL CENTER (v4.3.0)

**Bash Control Center**, harici kütüphanelere (`ncurses`, `dialog`, `whiptail` vb.) ihtiyaç duymadan tamamen saf (pure) Bash ile geliştirilmiş, etkileşimli bir Terminal Kullanıcı Arayüzü (TUI) ve kabuk yönetim aracıdır. Karmaşık Bash komutlarını güvenli bir ortamda test etmenize, kabuk bayraklarını dinamik olarak yapılandırmanıza, yer imleri oluşturmanıza ve çıktıları detaylı şekilde izlemenize olanak tanır.

---

## ✨ Özellikler

* **Sıfır Bağımlılık (Standalone):** Sadece Bash 4.3+ ve standart POSIX/GNU araçları ile çalışır.
* **Dinamik Kabuk Yapılandırması:** `-e` (errexit), `-u` (nounset), `pipefail`, `-x` (xtrace), `--posix`, `-l` (login) ve `-i` (interactive) gibi ayarları menü üzerinden tek tuşla açıp kapatma.
* **Hazır Profiller:** *Default*, *Strict*, *Login* ve *Interactive* modları arasında tek tıkla geçiş.
* **Sözdizimi Doğrulama (Syntax Validation):** Komutları çalıştırmadan önce `bash -n` ile sözdizimi hatalarını denetleme.
* **Ortam ve Argüman Yönetimi:** Çalışma dizinini değiştirme, özel ortam değişkenleri ekleme/silme ve konumsal argümanlar tanımlama.
* **Zaman Aşımı (Timeout) Koruması:** Sonsuz döngüye giren komutları belirlenen saniye sonunda otomatik olarak sonlandırma.
* **Gelişmiş Geçmiş (Enhanced History):** Çalıştırılan komutlar zaman damgası, çıkış kodu ve süre bilgisiyle birlikte saklanır (son 50 kayıt).
* **Komut Yer İmleri (Bookmarks):** Sık kullanılan komutları kaydetme, listeleme ve tek tıkla yükleme.
* **Dizin Yer İmleri:** Sık çalışılan dizinler arasında hızlı geçiş.
* **Harici Editör Desteği:** `$EDITOR` (veya `nano`/`vim`) ile çok satırlı komut düzenleme.
* **Kalıcı Ayarlar (Persistent Config):** Tüm ayarlar `~/.bash_center.conf` dosyasına kaydedilir ve program açılışında otomatik yüklenir.
* **İstatistikler:** Toplam çalıştırma sayısı, başarı/başarısızlık oranı, toplam ve ortalama süre.
* **Log Görüntüleyici:** `~/.bash_center.log` dosyasının son kayıtlarını uygulama içinden görüntüleme.
* **Hızlı Yeniden Çalıştırma:** Son komutu tek tuşla tekrar çalıştırma.
* **Dosya Entegrasyonu:** Komutları dosyaya kaydetme / dosyadan yükleme.
* **Tema Desteği:** *Default Blue*, *Emerald Green* ve *Cyberpunk* renk temaları arasında geçiş.
* **Yardım Ekranı:** Tüm tuşlar ve özellikler için yerleşik yardım (`H` tuşu).

---

## 📋 Gereksinimler

* **Bash:** Sürüm `4.3` veya üzeri
* **İşletim Sistemi:** Linux, macOS (Homebrew Bash ile) veya WSL
* **Standart Araçlar:** `stty`, `awk`, `mktemp`, `timeout` (GNU coreutils)

---

## 🚀 Kurulum

Projeyi bilgisayarınıza klonlayın ve kurulum betiğini çalıştırın:

```bash
git clone https://github.com/KULLANICI_ADINIZ/bash-control-center.git
cd bash-control-center
chmod +x install.sh bash-center.sh
./install.sh
```

Kurulum betiği size iki seçenek sunar:

1. **Sistem geneli kurulum** (`/usr/local/bin`) → `sudo` gerektirir  
2. **Kullanıcı dizini** (`~/.local/bin`) → Önerilen, root gerektirmez

> **Not:** Kullanıcı dizinine kurulum yaptıysanız `~/.local/bin` dizinini PATH’inize eklemeniz gerekebilir.

### Kaldırma

```bash
./install.sh uninstall
```

---

## 💻 Kullanım

Kurulum tamamlandıktan sonra:

```bash
bash-center
```

*(Sistem geneline kurulum yapmadıysanız `./bash-center.sh` ile de başlatabilirsiniz.)*

### ⌨️ Klavye Kısayolları

| Tuş              | İşlev                                      |
|------------------|--------------------------------------------|
| `↑` / `↓` veya `J` / `K` | Menüde yukarı / aşağı gezinme             |
| `Enter`          | Seçili öğeyi çalıştır / ayarı değiştir    |
| `Home` / `End`   | Menünün en başına / en sonuna git         |
| `H`              | Yardım ekranını aç                         |
| `Q`              | Uygulamadan güvenli çıkış                  |
| `Ctrl + C`       | Çalışan komutu durdur veya uygulamadan çık |

---

## 🛠️ Menü Seçenekleri Özeti

| Menü Öğesi                    | Açıklama |
|-------------------------------|----------|
| **Command editor**            | Komutu düzenle |
| **Edit with external editor** | `$EDITOR` ile çok satırlı düzenleme |
| **Syntax validation**         | `bash -n` ile sözdizimi kontrolü |
| **Positional arguments**      | `$1`, `$2`... argümanlarını yönet |
| **Environment variables**     | Ortam değişkeni ekle / sil / listele |
| **Working directory**         | Çalışma dizinini değiştir |
| **Directory bookmarks**       | Dizin yer imleri |
| **Command bookmarks**         | Komut yer imleri |
| **Save / Load command**       | Komutu dosyaya kaydet / yükle |
| **Toggle color theme**        | Renk temasını değiştir |
| **Profiles**                  | Default / Strict / Login / Interactive |
| **Shell flags**               | Login, Interactive, Errexit, Nounset, Pipefail, Xtrace, POSIX, Capture |
| **Execute command**           | Komutu çalıştır |
| **Re-run last command**       | Son komutu tekrar çalıştır |
| **View execution output**     | STDOUT / STDERR görüntüle |
| **Command history**           | Gelişmiş geçmiş (zaman + exit + süre) |
| **Clear history**             | Geçmişi temizle |
| **Statistics**                | Çalıştırma istatistikleri |
| **View log**                  | Log dosyasını görüntüle |
| **Save / Load configuration** | Ayarları kaydet / yükle |
| **Help / Keybindings**        | Yardım ekranı |
| **Clear output**              | Çıktı tamponlarını temizle |
| **Exit**                      | Çıkış |

---

## 📁 Oluşturulan Dosyalar

| Dosya                        | Açıklama |
|------------------------------|----------|
| `~/.bash_center.conf`        | Kalıcı ayarlar |
| `~/.bash_center.log`         | İşlem logları |

---

## 📄 Lisans

Bu proje açık kaynaklıdır ve **MIT Lisansı** altında dağıtılmaktadır.
