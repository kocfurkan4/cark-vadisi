# Çark Vadisi

Dikey ekranlı, dokunmatik bir fabrika kurma oyunu. Kaynak kazıyorsun, bant çekiyorsun, makineleri birbirine bağlıyorsun ve siparişleri Merkeze teslim ediyorsun. Godot 4.8 ile yapıldı.

- 3B harita: dağlar, göller, ormanlar, bulut gölgeleri; sis açıldıkça yeni madenler
- Çark parası: Kuleye teslim edilen her ürün para kazandırır, binalar parayla alınır
- Yapı dükkânı: 9 bina (Bant, Matkap, Ayırıcı, Tünel, Fırın, Atölye, Montaj, Fabrika, Aktarma Kulesi)
- 27 ürün, 37 düğümlü teknoloji ağacı, bina kademeleri
- Seviye (1-100), günlük ve haftalık görevler, 7 günlük takvim, aylık sezonlar, 40 başarım
- Süs dükkânı, bina kaplamaları ve arazi düzenleme
- Şablonlar, üretim istatistikleri, duran makineler listesi; oyun kapalıyken de üretim

**Oyna:** https://kocfurkan4.github.io/cark-vadisi/

## iPhone'a kurulum (PWA, önerilen)

1. iPhone'da **Safari**'yi aç ve yukarıdaki adrese git. Chrome'da "Ana Ekrana Ekle" çalışmaz, Safari kullan.
2. Oyunun yüklenmesini bekle. İlk açılış yaklaşık 40 MB indirir, Wi-Fi'de yapman iyi olur.
3. Alttaki **Paylaş** düğmesine bas (yukarı ok çıkan kare).
4. Listeyi kaydır, **Ana Ekrana Ekle**'yi seç, sonra **Ekle**'ye bas.
5. Ana ekrandaki **Çark Vadisi** simgesinden aç. Oyun tam ekran açılır, bir kez yüklendikten sonra internetsiz de çalışır.

İlerleme telefonda otomatik kaydedilir. Ana ekrandan açılan uygulamanın kaydı Safari sekmesindekinden ayrıdır; hep simgeden aç. Safari'nin "Geçmişi ve Web Sitesi Verilerini Sil" seçeneği kaydı da siler.

## İsteğe bağlı: gerçek uygulama (IPA)

`iOS IPA (imzasız)` akışı GitHub'ın macOS sunucusunda Xcode ile imzasız bir `CarkVadisi.ipa` üretir. Dosya Releases sayfasına konur.

1. GitHub'da **Actions > iOS IPA (imzasız) > Run workflow**'a bas. Yaklaşık 10 dakika sürer.
2. **Releases**'tan `CarkVadisi.ipa`'yı Windows'a indir.
3. Windows'a [Sideloadly](https://sideloadly.io) ve Apple'ın sitesinden iTunes'u kur.
4. iPhone'u USB ile bağla. IPA'yı Sideloadly'ye sürükle, Apple kimliğini gir, **Start**'a bas.
5. iPhone'da **Ayarlar > Genel > VPN ve Aygıt Yönetimi**'nden geliştiriciye güven. iOS 16 ve sonrasında **Ayarlar > Gizlilik ve Güvenlik > Geliştirici Modu**'nu da aç.

Ücretsiz Apple hesabıyla yüklenen uygulamanın süresi 7 günde dolar. Sideloadly ile yeniden yüklersen kayıt korunur.

## Geliştirme

- Penceresiz testler: `godot --headless --path . -s tests/sim_test.gd` ve `-s tests/ui_test.gd`
- Web derlemesi: `godot --headless --path . --export-release "Web" build/web/index.html`
- `main` dalına her gönderimde site GitHub Pages'te otomatik güncellenir.

## Emeği geçenler

- Müzik: "Dreamer", Kevin MacLeod (incompetech.com). Creative Commons: By Attribution 4.0 (http://creativecommons.org/licenses/by/4.0/)
- Ortam sesi: "Factory ambiance", yd (OpenGameArt.org), CC0
- Efektler: Interface Sounds, Kenney (www.kenney.nl), CC0
