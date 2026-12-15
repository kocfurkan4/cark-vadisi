# Çark Vadisi 4.0: Gerçek 3B plan

Bu plan kodlamaya başlamadan önce üzerinde anlaşmak için. Her aşamanın sonunda ne göreceğini ve "bitti" sayılma ölçütünü yazdım. Derleme ve yayın, aşamalar onaylandıkça yapılır.

## 1. Hedef

- Oyun "3B gibi çizilmiş 2B" değil, gerçek 3B olacak: ışık, gölge, derinlik, yükseklik.
- Kamera yukarıdan eğik bakar. Oyun ızgara üzerinde oynanır, böylece kontroller basit kalır.
- iPhone'da dikey tutuşta akıcı çalışmalı. Hedef saniyede 60 kare, en kötü durumda 30.
- Görünüş özgün olacak. Builderment'in modelleri, merkez binası, arayüzü ve renkleri kullanılmayacak.
- **Tarz (14 Aralık 2026'da onaylandı):** Minimal ve gerçekçi renk paleti: beton, çelik, tuğla, kauçuk, pirinç, doğal yeşil. Mor, pembe ve neon renkler yok. Kalın siyah kontur yok; her parçanın kendi renginin koyusu olan ince bir kenarı var. Arayüz de bu palete çekilecek.

## 2. Ne korunur, ne değişir

Şu anki kod iki katmana ayrılıyor. Bu ayrım işimizi kolaylaştırıyor:

| Katman | Dosya | 4.0'da |
|---|---|---|
| Simülasyon: bantlar, makineler, para, ağaç, şablon, kayıt | `sim.gd`, `data.gd` | **Korunur.** Yalnızca harita üretimi değişir (bölüm 5). |
| Çizim: 2B tuval | `world_view.gd`, `art.gd`, `ghost_layer.gd` | **Baştan yazılır:** 3B sahne. |
| Dokunmatik kontrol | `main.gd` (girdi kısmı) | Mantık aynı kalır. Ekrandan ızgaraya çeviri 3B kameraya göre yeniden yazılır. |
| Arayüz: üst çubuk, dükkân, ağaç, paneller | `main.gd` (arayüz kısmı) | **Korunur.** 2B katman olarak 3B sahnenin üstünde durur. |
| Testler | `tests/*.gd` | Simülasyon testleri aynen kalır. Arayüz testleri 3B kameraya uyarlanır. |

Simülasyon testleri (55 kontrol) değişmeden geçmeye devam etmeli. Bu, 3B'ye geçerken oyun mantığını bozmadığımızın güvencesi.

## 3. Teknik yaklaşım

- **Motor:** Godot 4.8 3B, Compatibility (WebGL2) görüntüleyicisi. iPhone Safari'de ve IPA'da çalışan tek seçenek bu.
- **Işık:**
  - Tek bir güneş (DirectionalLight3D) ve ondan düşen gölgeler. Gölge kalitesi orta, sadece kameranın gördüğü alana.
  - Gökyüzü rengi ve ortam ışığı için WorldEnvironment.
  - Ağır efektler (SSAO, SSR, bulanıklık) yok. Bunlar telefonda çalışmaz ya da pili bitirir.
- **Malzemeler:** Düz renkli, mat malzemeler. Kenarlar için ince ve parçanın kendi renginin koyusu olan bir hat kullanılır; ayar menüsünden kapatılabilir.
- **Çok sayıda nesne:** Bantlar, bant üstü ürünler, cevher yığınları ve ağaçlar MultiMeshInstance3D ile çizilir. Böylece binlerce nesne tek seferde çizilir. Makineler az sayıda olduğu için tek tek sahne nesnesidir.
- **Bant üstü ürün hareketi:** Simülasyon bugünkü gibi saniyede 30 adım çalışır. 3B tarafı ürünlerin konumunu her karede MultiMesh'e yazar. Bant kıvrımları için bugünkü `belt_point` hesabı aynen kullanılır.
- **Görünmeyen yer çizilmez:** 192x192 harita 16x16 karelik 144 parçaya bölünür. Kamera dışındaki parçaların MultiMesh'leri gizlenir.

## 4. Kamera ve kontrol

- **Kamera açısı:**
  - Dik (ortografik) kamera, yaklaşık 55 derece aşağı bakar.
  - İsteğe bağlı: 4 yöne 90 derece döndürme düğmesi. Ortografik görünüm ızgarayı düz tutar, uzaktaki bina küçülmez, dokunduğun kare kolay bulunur.
- **Hareket:**
  - Tek parmak: kaydırma (Gez modunda).
  - İki parmak: kıstırma ile yakınlaştırma.
  - Yakınlaştırma sınırı: en yakında 6 kare genişlik, en uzakta 40 kare.
- **Dokunduğun kare:** Parmaktan zemin düzlemine bir ışın atılır; ışının zemine çarptığı nokta kareye çevrilir. Bugünkü hayalet önizleme, L şeklinde bant çizme, sürükleyerek yerleştirme, silme, şablon seçme ve geri al aynen çalışır.
- **Yerleştirme önizlemesi:** Hayalet, yarı saydam 3B model olarak gösterilir: yeşil uygun, kırmızı uygun değil. Altında kare vurgusu olur.

## 5. Harita ve kaynak dağılımı (asıl sorun)

**Şimdiki durum (ölçüldü):** 80x80 haritanın %12'si kaynak, yani 774 kare. Merkezin 14 kare yakınında 103 kaynak karesi var, dört kaynağın hepsi 10 kare içinde. Bant çekmeye gerek kalmadan her şey dibinde. Bu bir fabrika oyunu için yanlış.

**Yeni kurallar:**

| Ölçü | Şimdi | Yeni |
|---|---|---|
| Harita | 80x80 | **192x192** (sis ve Keşif ile açılır) |
| Kaynak oranı | %12 | %3,3 (1.201 kare, 53 damar) |
| Açık alan yarıçapı (başlangıç > Keşif IV) | 13 > 37 | 22 > 34 > 46 > 64 > 96 |
| Demir (ilk damar) | 4 kare | 8-10 kare, başlangıçta |
| Bakır | 6 kare | 16-18 kare, başlangıçta |
| Kömür, kum, kireçtaşı | 8-9 kare | 27-31 kare, Keşif I |
| Kalay, kuvars | yok | 40-44 kare, Keşif II |
| Boksit, petrol, kükürt | yok | 55-61 kare, Keşif III |
| Altın, lityum | yok | 70-82 kare, Keşif IV |
| Aynı türden iki damar arası | 3-5 kare | en az 22 kare (kenardan kenara) |
| Farklı türden iki damar arası | 1-2 kare | en az 10 kare |
| Damar boyu | 15-40 kare | Yakında 15-20 kare, uzakta 30-45 kare |
| Zengin damar | yok | Kuleye 40 kareden uzak: matkap %50 daha hızlı |
| Engeller | göller | Göller %8, kayalık tepeler %6 (kurulamaz, tünelle geçilir); kuleye 14 kare içinde engel yok |

- **Uzak damarlar daha değerli:** Uzaktaki damarların kareleri "zengin" olur. Matkap orada %50 hızlı kazar ve kare parıltılı görünür. Bu, uzun bantları ve tünelleri anlamlı kılar.
- **Engeller:** Göller ve kayalık tepeler yol keser; tüneller burada işe yarar. Tepeler yürünemez yükseltilerdir ve 3B'de gerçekten yüksek görünür.
- **İki yeni kaynak (bu sürümde):**
  - **Kuvars Cevheri:** Fırında **Silikon** olur. Devre tarifi değişir: 1 Silikon + 3 Tel (Montaj). Böylece ileri ürünler uzağa gitmeyi gerektirir.
  - **Petrol:** Matkapla çıkarılır, Atölyede **Plastik** olur. Pil tarifi değişir: 1 Bakır Külçe + 1 Plastik (Montaj). Drone tarifine 1 Plastik eklenir.
  - Teknoloji ağacına 2 düğüm eklenir (Silikon, Plastik). Siparişler bu ürünleri sırasıyla ister.
- **Haritayı kontrol eden test:** "Her türden en yakın damar şu aralıkta", "iki damar en az şu kadar uzak" ve "başlangıç bölgesinden her kaynağa kara yolu var" gibi kurallar otomatik denetlenir.

## 6. 3B modeller

Modeller ya kodla üretilir (kutu, silindir, koni, prizma birleşimi) ya da dışarıdan ücretsiz (CC0) bir paket alınır. Karar bölüm 10'da.

| Nesne | Boyut | Görünüş fikri (özgün) |
|---|---|---|
| Çark Kulesi | 3x3 | Pembe taş kaide, krem kule, tepede dikine dönen dev sarı çark, köşelerde bayraklar |
| Bant | 1x1 | Koyu mor bant, sarı akan oklar (doku kaydırma), kıvrımlarda yumuşak dönüş, yan raylar |
| Matkap | 1x1 | Sarı-siyah çerçeve, aşağı inip kalkan dönen burgu, kırıntı parçacıkları |
| Ayırıcı | 1x1 | Pembe alçak kutu, üç yöne açılan ağızlar |
| Tünel | 1x1 | Taş kemer ağzı; eşine giden yerin altına gölge iz |
| Fırın | 2x2 | Tuğla gövde, kubbe ocak, baca ve duman, parlayan kor ağzı |
| Atölye | 2x2 | Testere dişi çatı, yanda dönen büyük dişli, tezgah |
| Montaj | 2x2 | Cam tavanlı salon, içeride sallanan robot kol |
| Fabrika | 2x2 | Sarı-siyah şeritli büyük hangar, iki baca, sürgülü kapı |
| Ürünler | küçük | Her ürünün kendi 3B şekli: külçe, dişli, bobin, ampul, pil, çip, robot yıldızı, drone |
| Doğa | 1x1 | Katmanlı ağaçlar, çalı, çiçek, kaya, tepe, su (dalgalanan) |

Her binanın çalışırken ve boşta farklı görünmesi gerekir: duman, dönme, kıvılcım, ışık. Hangi binanın neden durduğu bir bakışta anlaşılmalı. Örneğin girdi eksikse üstünde ünlem çıkar.

### Yeni yapılar (onaylandı)

Onay için çizilen taslak: `models_sheet.png` ve `new_models.png` (şu an yalnızca geçici klasörde).

| Yapı | Boyut | İşi |
|---|---|---|
| Petrol Pompası | 2x2 | Petrol damarına kurulur, petrol çıkarır. Matkap petrole kurulamaz. |
| Rafineri | 2x2 | Petrol > Plastik (Atölye yerine). |
| Kırıcı | 2x2 | Kuvars Cevheri > Kuvars Kumu; Fırın kuvars kumunu Silikona çevirir. |
| Depo | 2x2 | Gelen ürünleri biriktirir (türü başına 200), çıkışa sırayla verir. Üretim dalgalanmasını dengeler. |
| Birleştirici | 1x1 | Üç yandan gelen bantları tek çıkışa toplar. |
| Laboratuvar | 2x2 | Teknoloji ağacının bedelleri artık burada ödenir: ürünler banda verilir, laboratuvar harcayarak düğümü açar. Kuleye teslim edilen ürünler yalnızca Çark ve sipariş için sayılır. |

Rüzgâr Türbini ve Su Pompası (enerji ve su mekaniği) şimdilik eklenmeyecek; sonraki bir sürümün konusu.

### Madenler, ürünler ve ağaç (14 Aralık 2026'da onaylandı)

- **12 maden:**
  - Mevcut: Demir, Bakır, Kömür, Kum, Kuvars, Petrol.
  - Yeni: Kireçtaşı, Kalay, Boksit, Kükürt, Altın, Lityum.
  - Madenler Keşif seviyelerine göre uzaklaşır: I kömür/kum/kireçtaşı, II kalay/kuvars, III boksit/petrol/kükürt, IV altın/lityum.
- **Görünüş:** Gerçek kayaç rengi ve dokusu: hematit kırmızı-kahve, kalkopirit yeşil-bakır, kristal kuvars, petrol gölcüğü.
- **21 ürün,** gerçek malzeme görünüşünde: külçeler, çelik kiriş, dişli, tel, cam, beton, plastik, silikon gofret, çip, kablo, devre kartı, pil, motor, robot kol, bilgisayar, drone, uydu.
- **Teknoloji ağacı:** 6 çağ (Başlangıç, Sanayi, Elektrik, Kimya, Elektronik, Otomasyon ve Uzay) ve yaklaşık 52 düğüm. Son ürün Uydu.
- **Taslak resimler:** `ores_sheet.png`, `items_sheet.png`, `tree_sheet.png` (geçici klasörde).

- **Çıkarılanlar:** Vida (dişliyle aynı işi görüyordu) ve Bant Köprüsü (tünelle aynı işi görüyordu).
- **Kalanlara iş:** Kalay, Kükürt ve Kireçtaşı kalıyor. Beton blok ve çelik kiriş, Çark Kulesinin büyümesi için gerekiyor, böylece boşa kalmıyorlar.

### Yeni oynanış eklemeleri (onaylandı)

1. **Büyüyen Çark Kulesi:** Her çağ açıldığında kule bir aşama büyür (6 görünüm): iskele, yeni katlar, en sonda uydu anteni. Büyüme için Kuleye beton blok, çelik kiriş ve o çağın ürünleri teslim edilir.
2. **Filtreli ayırıcı:** Binaya dokunup bir ürün seçilir. O ürün sağa gider, diğerleri düz devam eder. Ayırıcının ağaçta bir alt düğümü olur.
3. **Duran makine uyarısı:** Makinenin üstünde küçük bir tabela çıkar: eksik malzemenin simgesi ya da "çıkış dolu" işareti. İstatistik ekranında "duran makineler" listesi olur, dokununca kamera o makineye gider.
4. **Gece-gündüz:** Yaklaşık 8 dakikalık döngü. Gece ışık azalır; makine pencereleri, fırın ağızları ve kule ışıkları yanar. Oynanışı etkilemez. Ayarlardan kapatılabilir (pil tasarrufu).
5. **İhale siparişleri:** Uydu teslim edildikten sonra 3 dönen sipariş açılır: yüksek Çark ödülü ve 24 saatlik süre. Biri bitince yenisi gelir.

### 15 Aralık 2026 eklemeleri (onay bekliyor)

**1. Dağlar**
- Bugünkü alçak tepelerden ayrı olarak gerçek dağlar eklenir: 3-6 birim yüksek, katmanlı gri kaya; yüksek zirvelerde ince kar.
- Haritanın dış bölgelerinde sıradağlar oluşur ve bölgeleri birbirinden ayırır. Aralarında her zaman yürünebilir geçitler bırakılır. Dağlar haritanın yaklaşık %5'ini kaplar.
- Üzerlerine bina kurulmaz. Kısa tünel dağı aşamaz. Ağaçta yeni bir **Dağ Tüneli** düğümü olur: 12 kareye kadar, ince sırtları deler.
- Bazı zengin damarlar (altın, kuvars, lityum) dağ eteklerinde çıkar; dağlar böylece hem engel hem hedef olur.
- Kuleye 30 kareden yakın dağ olmaz; başlangıç alanı açık kalır.

**2. Ek merkezler (Aktarma Kulesi)**
- Ana kuleden uzaklaştıkça bantları geri taşımak zorlaşır. Bu yüzden oyuncu seviyesiyle ek merkez hakkı açılır: seviye 10, 25, 45 ve 70'te birer tane (en fazla 4).
- **Boyut ve kurulum:** 2x2, açılmış alanda her yere kurulur. Fiyatı Çark ve o çağın malzemeleridir.
- **Ne yapar:** Her yönden ürün kabul eder. Teslim edilen ürün ana kuleye verilmiş sayılır: siparişe, Çark gelirine, laboratuvara ve görevlere işler.
- **Kurulduğu yer:** Etrafındaki 22 karelik alanı da keşfeder.
- **Görünüm:** Ana kulenin küçük bir kardeşi (beton gövde, tepede küçük pirinç çark). Kendi seviyesi vardır; geliştirdikçe kabul hızı ve keşif yarıçapı artar.
- **Arayüz:** Haritada "Merkeze git" düğmesine uzun basınca ek merkezler arasında geçiş yapılır.

**3. Bina geliştirme ve toplu geliştirme menüsü** (yerine aşağıdaki "Bina paneli ve kademeler" taslağı önerildi)
- **Seviyeler:** Her bina türünün seviyesi 1-20 arasıdır. Her seviye o türün bütün binalarını hızlandırır (+%8). Fiyat Çark ile ödenir. 10. seviyeden sonra o çağın bir malzemesi de istenir.
- **Geliştirme ekranı:** Alt menüde **Geliştir** düğmesi açılır. Tam ekran bir listede her bina türü şunlarla görünür:
  - simge
  - seviye
  - şimdiki ve sonraki hız
  - fiyat
  - tek dokunuşla "+1" düğmesi
- **Toplu geliştirme:**
  - Listenin altında "Seçilileri yükselt" ve "Çark yettiği kadar yükselt" düğmeleri bulunur.
  - Oyuncu türlerin yanındaki kutuları işaretler. Oyun toplam fiyatı gösterir ve tek onayla hepsini yükseltir.
  - "Yettiği kadar" seçeneği en ucuzdan başlar ve Çark bitene kadar sırayla yükseltir.
- **Ek seçenekler:**
  - Seviyeye göre "+1 / +5 / En çok" anahtarı.
  - Binanın bilgi panelinde de "Bu türü geliştir" kısayolu.
- **Ne zaman açılır:** Geliştirme 8. oyuncu seviyesinde açılır. Bu, yukarıdaki "Bina geliştirme 1-10" maddesinin yerini alır.

### Minimal arayüz (15 Aralık 2026'da onaylandı)
- **Alt menü çubuğu kaldırıldı.** Ana ekranda yalnızca şunlar kalır:
  - Sol üstte küçük bir kapsül: seviye, Çark ve dakikalık gelir.
  - Altında ince bir sipariş şeridi.
  - Sağ üstte üç yuvarlak düğme: görevler, laboratuvar, menü.
  - Altta ortada tek bir pirinç renkli **+** düğmesi.
  - Sağ altta kamera döndürme düğmesi.
- **+ düğmesi:** Alttan bir çekmece açar. Çekmecede yan kaydırılan yapı kartları ve Sil / Şablon / Geliştir kısayolları bulunur.
- **Kurma modu:** Ekranda yalnızca ipucu, geri al, döndür, Bitti ve iptal düğmeleri görünür.

### Bina paneli ve kademeler (15 Aralık 2026'da onaylandı)
- **Binaya dokununca:** Alttan bir panel açılır. Panelde şunlar görünür:
  - tarif (girdi → çıktı, dakikalık giriş ve çıkış, ilerleme çubuğu)
  - "Değiştir" düğmesi
  - kademe kartları
  - "Bütün [tür]ları bu kademeye yap" düğmesi
  - "Yapıyı kaldır" düğmesi
- **Tarif seçimi:** Her tarif bir kart olarak görünür: ürün, Çark değeri, süre, girdiler. Kilitli tarif soluk gösterilir ve hangi çağda açılacağı yazar.
- **Kademeler:** Her bina tek tek yükseltilir.
  - Hızlar: Kademe 1-5 için %100 / %150 / %200 / %250 / %300.
  - Model her kademede değişir: çelik kaide, ikinci baca, bakır boru, kapak.
  - Kademe 4 ve 5 oyuncu seviyesiyle açılır.
- **Geliştir menüsü (toplu):** Tür listesinde her türün adedi, kademe geçişi ve toplam fiyatı görünür. İşaret kutuları, "+1 / +5 / En çok" anahtarı, "Çark yettiği kadar" ve "Seçilileri yükselt" düğmeleri bulunur. Bu menü, 1-20 tür seviyesi önerisinin yerini alır.

### Pratik kurma ve kopyalama (15 Aralık 2026, yapıldı)
- **Kopyala düğmesi:** Bina panelinde pirinç renkli düğme. Binanın türünü, yönünü ve tarifini alır, kurma moduna geçer. Kurulan her kopya aynı tarifle başlar.
- **Uzun basınca kopya:** Gezinirken bir binaya yarım saniye basılı tutunca kopya moduna geçilir. Parmak sürüklenip bırakılınca kopya kurulur.
- **Sürükleyip sıra kurma:** Uygun bir kareye basıp sürükleyince aynı eksende yan yana binalar kurulur, ör. damar boyunca matkaplar. Hepsi tek "geri al" ile kalkar. Uygun olmayan yerden başlanırsa hayalet parmağı izler; böylece yer ayarlanabilir.
- **Matkap kendi döner:** Yanında bant varsa matkap kendiliğinden banda bakar.
- **Son yapılar şeridi:** Kurma modunda son kullanılan 5 yapı tek dokunuşla değiştirilir. Yanındaki + düğmesi çekmeceyi açar.
- Bina hiç bitmeden kurulmaya devam eder; Bitti'ye basınca gezinmeye dönülür.

### İlerleme ve ödül sistemleri (14 Aralık 2026'da onaylandı)

Amaç: Oyunun ortasından sonra biriken Çark'ı harcayacak anlamlı yerler ve her gün geri dönme sebebi. Gerçek parayla satış yok, her şey oynayarak kazanılır.

Ödüller karışık olacak: Çark, hızlandırıcı ve süs birlikte. "Yeni Vadi" (prestij) şimdilik yok, temel oyun oturduktan sonra karar verilecek.

**1. Oyuncu seviyesi (1-100)**
- **Tecrübe puanı (TP) kaynakları:**
  - Kuleye teslim edilen ürün: değerinin %10'u.
  - Sipariş: 50-500 TP.
  - Teknoloji düğümü: 100 TP.
  - Görevler ve günlük ödül.
- **Seviye eğrisi:** İlk 10 seviye hızlı (dakikalar), sonra yavaşlar (100. seviye haftalar sürer).
- **Her seviye ödülü:** Çark, ara sıra hızlandırıcı. Her 5 seviyede bir süs ya da kaplama.
- **Bazı içerikler seviyeyle açılır:** günlük görevler 3. seviye, sezon yolu 5, bina geliştirme 8, ilk ek merkez 10, arazi düzenleme 12, ihaleler Uydu sonrası.

**2. Günlük ödül takvimi**
- 7 günlük döngü, giriş yapınca alınır: 1-6. günler artan Çark ve hızlandırıcı, 7. gün büyük ödül (süs + çok Çark).
- Bir gün kaçarsa seri sıfırlanmaz, bir gün geri gider. Telefonda cezalandırıcı olmasın.

**3. Görevler**
- **Günlük 3 görev**, her gün gece yarısı yenilenir:
  - Örnekler: "500 Demir külçe teslim et", "3 yeni bina kur", "Fırınlarla 10 dk kesintisiz üret".
  - Ödül: TP + Çark + sezon puanı.
- **Haftalık 3 büyük görev:** Örnek: "Bir Montaj hattını saatte 200 Motora çıkar".
- Görevler oyuncunun bulunduğu çağa göre seçilir. Açılmamış ürün istenmez.
- Günde 1 görev ücretsiz olarak değiştirilebilir.

**4. Sezon yolu (ücretsiz battle pass)**
- 28 günlük sezon, 40 kademe. Sezon puanı görevlerden ve siparişlerden gelir.
- Her kademede ödül: Çark, hızlandırıcı, süs, bina ve bant kaplamaları, kule bayrağı.
- 40. kademede sezona özel bir kule süsü.
- Sezon bitince ilerleme sıfırlanır, kazanılanlar kalır. Her sezonun bir teması olur (ör. "Demir Kış", "Bakır Yaz").

**5. Çark harcama yerleri (oyun ortası ve sonu)**
- **Bina geliştirme:** Her bina türü için 1-20 seviye, toplu geliştirme menüsüyle (15 Aralık eklemesi). Fiyat seviyeyle katlanır. Ana harcama yeri.
- **Arazi düzenleme:** Ağaç ve kaya temizleme, göl kurutma, tepe düzleme. Büyüdükçe pahalanır.
- **Süs dükkânı:** Heykel, çeşme, bahçe, sokak lambası, bayrak, kule eklentileri. Bina ve bant kaplamaları: paslı, boyalı, bakır, karbon. Hepsi gerçekçi paletle.
- **Hızlandırıcılar:** 15 dakika x2 üretim ya da x2 Çark. Dükkândan alınabilir ya da ödül olarak kazanılır.
- **Kule büyütme:** Çağ başına Çark ve malzeme ister.

**6. Başarımlar**
- 40 başarım. Örnekler: "İlk 1.000 külçe", "100 bina", "Tüm madenler keşfedildi", "Uydu fırlatıldı".
- Her biri TP verir. Bazıları unvan verir ("Bant Ustası"); unvan profilde ve kulenin tabelasında görünür.

**7. Arayüz**
- Üst çubukta seviye rozeti ve TP çubuğu.
- Alt menüde **Görevler** düğmesi: günlük görevler, haftalık görevler, sezon yolu ve takvim sekmeleri. Alınmayı bekleyen ödül varsa kırmızı nokta.
- Ödül alınca kısa kutlama animasyonu ve ses.

**Hile ve saat:** Günlük ödüller cihaz saatine bağlıdır. Saat ileri alınırsa oyun bunu fark edip o günün ödülünü vermez. Çevrimdışı oynanış çalışmaya devam eder.

### Müzik ve ses (14 Aralık 2026)

- **Kural:** Kodla üretilmiş müzik ve ses kullanılmaz. Yalnızca gerçek kayıtlar, lisansı uygun kaynaklardan.
- **Müzik: "Dreamer", Kevin MacLeod (incompetech.com), lisans CC-BY 4.0.**
  - Oyunda tek parça olarak döngüde çalar.
  - Web için 128 kbps OGG'ye sıkıştırılır (yaklaşık 3 MB).
  - Ayarlar > Hakkında bölümüne şu satır yazılır: "Dreamer - Kevin MacLeod (incompetech.com), CC BY 4.0".
- **Ses efektleri (onaylandı):** Kenney Interface Sounds (CC0): tık, seçim, yerleştirme (kısa ve dolgun), silme, hata, döndürme, araştırma, ödül, sipariş tamam.
- **Ortam sesi:** OpenGameArt "factory ambiance" (CC0). Çok kısık başlar, ayarlardan kapatılabilir.
- **Ayarlar > Ses:**
  - Müzik, Efektler ve Ortam sesi için ayrı ses kaydırıcıları.
  - Her birinin yanında açma-kapama düğmesi (kapatınca kaydırıcının değeri unutulmaz).
  - Üstte tek dokunuşla hepsini susturan "Tüm sesler" düğmesi.
  - Ayarlar kayıtta saklanır.
  - Telefon sessiz moddayken iPhone tarayıcısının kuralı geçerli: web sürümünde ses yine çalabilir. Bu yüzden ilk açılışta ses kısık başlar.

## 7. Performans bütçesi (iPhone)

- Ekranda en fazla yaklaşık 150 ayrı çizim çağrısı.
- 1500 bina ve 3000 bant üstü ürünle saniyede 30 karenin altına düşmemeli.
- İlk yükleme 15 MB'tan az ek indirme olmalı (motor zaten yaklaşık 10 MB).
- Kodla model ve ses üretimi açılışta 1 saniyeyi geçmemeli.
- Ölçüm: penceresiz Chrome'da ve gerçek iPhone'da kare süresi sayacı (ayarlardan açılır).

## 8. Aşamalar

Her aşamanın sonunda sana ekran görüntüsü gösteririm. Yayına geçmeden önce onayını alırım.

1. **Harita ve kaynak dağılımı (yapıldı, 14 Aralık 2026):** Yeni harita üretici ve kurallar, otomatik harita testi (`tests/map_test.gd`), harita resmi (`tests/map_image.gd`). *Bitti ölçütü:* Kurallar testten geçer. 2B görünümde haritanın tamamının bir resmini görürsün.
2. **3B iskelet (yapıldı, 15 Aralık 2026):** Zemin, su, tepeler, ışık, gölge, kamera, dokunmatik kaydırma ve yakınlaştırma, karelere dokunma. *Bitti ölçütü:* iPhone boyutunda akıcı döner; dokunulan kare doğru bulunur (test).
3. **Bant ve ürünler 3B (yapıldı, 15 Aralık 2026; Kenney düz ve köşe bant modeli, akan oklar, her ürüne ayrı 3B şekil):** Bantlar ve kıvrımlar, akan ürünler, hayalet ve L şeklinde bant çizimi. *Bitti ölçütü:* Matkap > bant > kule 3B'de çalışır, ilk sipariş tamamlanır.
4. **Binalar 3B (yapıldı, 15 Aralık 2026: 7 bina modeli, kademe 2-5 eklentileri, simgeler 3B modelden, Çark Kulesi, dönen matkap başı ve atölye dişlisi, fırın dumanı, 4 sn duran makinede kırmızı "!" işareti):** 8 bina ve Çark Kulesi, animasyonlar, durum işaretleri. *Bitti ölçütü:* Tüm binalar kurulup çalışır; binaya dokununca panel açılır.
5. **Doğa ve cila (yapıldı, 15 Aralık 2026: karlı dağ kütleleri %4,8, dağ eteğinde kayalar, seyrek orman, bulut gölgeleri, dalgalı ve pırıltılı su; kontur hattı istenmediği için yok; dağ eteğinde zengin damar ve Dağ Tüneli henüz yok):** Ağaçlar, kayalar, su dalgası, sis, bulut gölgeleri, kontur hattı. *Bitti ölçütü:* Ekran görüntüsü onayı.
6. **İlerleme sistemleri (büyük kısmı yapıldı, 15 Aralık 2026: seviye 1-100 ve TP, günlük takvim, 3 günlük ve 3 haftalık görev, günde bir değiştirme, 28 günlük sezon yolu 40 kademe, Üretim x2 ve Çark x2 hızlandırıcıları, 40 başarım ve unvanlar, kademe 4/5 seviye 15/30 ile açılır, saat geri alma koruması; Aktarma Kulesi yapıldı: seviye 10/25/45/70, Çark + malzeme, 22 kare keşif (kademeyle +4), menüden merkezler arası gezinme; sezonlar: ilki 15 Aralık 2026 - 15 Mart 2027, sonra her ayın 15'inden 15'ine; süs dükkânı (bank, lamba, bahçe, bayrak, heykel, çeşme; seviyeyle açılır), kaplamalar (paslı, boyalı, bakır, karbon; bina ve bant için ayrı), arazi düzenleme (seviye 12, ağaç, kaya, göl, tepe; geri alınmaz; her 100 düzenlemede fiyat bir kat artar), ödül kutlaması (halka ve kıvılcım, gerçekçi renkli konfeti) yapıldı; 6. aşama bitti):** Seviye, takvim, görevler, sezon yolu, bina geliştirme, süs dükkânı, başarımlar. *Bitti ölçütü:* Görev ve takvim testleri geçer, ödüller kayıtta kalır.
7. **Arayüz uyumu ve testler (15 Aralık 2026: teknoloji ağacı pirinç/gri çizgilerle, istatistikte özet kartları ve duran makineler listesi, ayarlarda ses/oyun/nasıl oynanır/hakkında bölümleri, şablon ve çevrimdışı pencereleri sadeleşti; ses sınıfı yalnız gerçek kayıt çalar; ölçüm: 2.838 binada simülasyon adımı 4 ms, 3B kare 3 ms (masaüstü işlemci), ekran dışı ürün ve animasyon atlanır; sesler eklendi: Dreamer (Kevin MacLeod, CC BY 4.0), Factory ambiance (yd, CC0), Kenney Interface Sounds (CC0), künye assets/audio/CREDITS.txt; kalan: iPhone'da gerçek kare hızı):** Dükkân, ağaç, şablon ve istatistik 3B ile çalışır, arayüz testleri güncellenir, performans ölçülür. *Bitti ölçütü:* Tüm testler geçer, hedef kare hızı tutar.
8. **Yayın:** Web/PWA ve IPA, ardından iPhone'da deneme.

Kayıt: Simülasyon aynı kaldığı için bina ve ilerleme kayıtları korunabilir. Ancak yeni harita farklı olacağı için eski kayıt bir kez sıfırlanır.

## 9. Riskler

- **Gölgeler iPhone'da yavaşlarsa:** Gölge sadece binalara uygulanır, ağaçlara sahte daire gölge verilir.
- **Kontur hattı çizim sayısını ikiye katlarsa:** Konturu yalnızca binalarda tutar, bantlarda kaldırırız.
- **Godot web 3B'nin ilk açılışı uzun sürerse** (gölgelendirici derleme takılması): Açılış ekranında gölgelendiriciler önceden ısıtılır.
- **Kodla yapılan modeller fazla basit görünürse:** CC0 paket seçeneğine geçilir.

## 10. Kararlar (14 Aralık 2026)

1. **Modeller: karışım (güncellendi).**
   - **Kenney Factory Kit 3.0** kullanılacak: CC0 lisanslı, 143 model, 4,5 MB; OpenGameArt'tan indirildi.
     - Renkleri, tek renk tablosu (`colormap.png`) gerçekçi palete çevrilerek kullanılacak. Mor ve mavi tonlar çelik grisi olacak; turuncu ve sarılar soluk pas ve iş makinesi sarısı.
     - Pakette alınacak parçalar: bantlar ve kıvrımlar, borular ve vanalar, robot kollar, huniler, iskele ve platformlar, vinç, kasalar, uyarı lambaları.
   - **Kodla yapılan özgün modeller:** Ana binalar (Fırın, Atölye, Montaj, Fabrika, Rafineri, Kırıcı, Petrol Pompası, Depo, Laboratuvar), Çark Kulesi, 12 maden ve 21 ürün. Bunların üstüne gerektiğinde Kenney parçaları (boru, robot kol, huni) eklenir.
   - **Doğa (ağaç, kaya):** Kodla yapılacak. Gerekirse sonra Quaternius CC0 doğa paketi değerlendirilir; o da indirilmeden önce sorulur.
   - **Kaynak gösterme:** Lisans zorunlu tutmasa da Ayarlar > Hakkında bölümüne "Kenney (kenney.nl)" yazılır.

2. **Kamera: döndürülebilir.** Eğik, dik (ortografik) açı; bir düğmeyle 90 derece döner. Bant ve bina yönleri ekrana değil haritaya göre kalır, "Döndür" düğmesi kameraya göre çevirir.
3. **Harita: 192x192.** Bölüm 5'teki sayılar buna göre ayarlandı. Performans için parça parça çizim (bölüm 3) şart.
4. **Yeni kaynaklar: bu sürümde.** Kuvars ve Petrol, bölüm 5'teki zincirlerle eklenir.

Sıradaki adım: 1. aşama (harita ve kaynak dağılımı). Bu aşama yalnızca simülasyonu ve testleri değiştirir, yayın yapılmaz.
