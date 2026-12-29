# Grafik ve kaza çalışması (V3 üstüne) — ilerleme

Branch: `gfx/broadcast-look` (main'e birleştirilmeyecek; kullanıcı yapacak). Sıra: aşağıdaki gibi.
Her adım: önce/sonra ekran görüntüsü (aynı açı), ilgili testler, ayrı commit. Bozulursa geri al + rapora yaz.
ADIM 1 dışında sürüş fiziği ve çok oyunculu mantığı değişmez. Rapor (MORNING_REPORT_GFX.md) en sonda.
Referans yalnızca hava (LibreCorsa T-cam): kod/model/doku/logo kopyalanmaz. Yeni program: yalnızca Blender.
Taşınabilir Godot: %LOCALAPPDATA%\Programs\Godot\4.3-stable\Godot_v4.3-stable_win64_console.exe (SHA-512 doğrulandı).

- [x] 0. Blender 5.2.6 LTS: %LOCALAPPDATA%\Programs\Blender\blender-5.2.6-windows-x64\blender.exe (SHA-256 doğrulandı, .glb Godot'ta açıldı)
- [x] 1. Gerçekçi kazalar
- [x] 2. Kamera (T-cam varsayılan)
- [x] 3. Araç modeli
- [x] 4. HUD
- [x] 5. Işık, gökyüzü, renk
- [x] 6. Asfalt ve zemin
- [x] 7. Ağaçlar ve pist kenarı
- [x] 8. Yağmur atmosferi, ıslak yol
- [x] 9. Kırmızı arka ışık, bloom, sprey
- [x] 10. Performans, son kontrol, rapor

## Notlar

### ADIM 1 notları (rapora aktarılacak)
- Yeni: `scripts/race/contact_solver.gd` (parça bazlı temas, momentum koruyan impuls, deterministik).
  `INTERLOCK_SWIPE` kalktı. `VERSION` 0.4.0 (kayan araç ağda işaretleniyor).
- 10 yarış (24 araç, 120 sn) ortalaması, önce → sonra: havalanma 0,6 → 0,4; takla 0,4 → 0; spin 0 → 1,9;
  hasarlı biten araç 0 → 1,2; kopan parça 0,8 → 2,3; DNF 0 → 0. Araç: `tools/crash_stats.tscn`.
- Kalkış: ilk 20 sn'de start başına 0,6 hasarlı, 0 havalanan araç.
- Spin artışı yeni davranıştan: eskiden araç teması spin attıramıyordu. Yapay zekâya karşı direksiyon
  eklemek denendi, güvenilir kazanç vermedi, geri alındı.
- Sert kanat süpürmesi (32 km/h yanal) rakibi spin attırıyor; orta şiddette yalnız kanat hasarı.
- Görüntü dizileri: `tools/crash_shots.tscn` (önce/sonra scratchpad'de).

### ADIM 2 notları
- T-cam varsayılan ve kalıcı (`Settings.camera_mode`). Konum (0, 1,22, 0,60), 14° aşağı, dikey FOV 58,5 (+5 hızla).
  Kadraj `tools/camera_test.tscn` ile ölçülüyor: ufuk %28, halo tepesi ortada, ön lastikler %34 / %66.
- Lastik merkezleri %30/%75 yerine %34/%66: kamera hava girişinde kalırken aracın iz genişliği bunu veriyor.
- Kask ve direksiyon hafifçe yeniden konumlandı; geriye bakışta kamera yükseliyor.
- MSAA: Yüksek 2x, Ultra 4x (kayıtlı ayarı olan oyuncuda ön ayar yeniden seçilince gelir).
- Halo/ayna/lastik köşeliliği ADIM 3'teki yeni modelle giderilecek. HUD yerleşimi ADIM 4'te.

### ADIM 3 notları
- Model Blender'da kodla üretiliyor (`tools/generate_f1_car.py`), `assets/models/car/car_0..3.glb` + `car_maps.png`
  (panel çizgisi normali + AO) depoda. Oynamak ve derlemek için Blender gerekmez.
- Üçgen: oyuncu 146k, yakın 25k (24.712), orta 7k (7.419), uzak 3k. Test: `tools/model_test.tscn`.
- Parça adları, kopma noktaları, desen/renk/numara seçenekleri aynı.
- 24 araç, yoğun yağmur, 1600x900 (RTX 3070 Laptop): Orta 183 FPS, Yüksek 149 FPS.
- Kontrol: garajda 8 açı, 4 tur; eski/yeni yan yana; 9'lu desen sayfası; yarışta T-cam ve grid.

### ADIM 4 notları
- HUD parçalara ayrıldı: `hud.gd` yerleşim ve öncelik, `hud_card.gd` (0,2 sn kayarak gelme), `hud_position.gd`,
  `standings.gd`, `speed_cluster.gd`, `hud_alert.gd`, `hud_timing.gd`; hasar, lastik ve pit kartları yeniden yazıldı.
- Yazı tipi indirilmedi: motorun tipi kalınlaştırılıp eğildi, rakamlar sabit genişlikli (`UiKit.font()`).
- Vurgu rengi oyuncunun araç rengi. Ayarlar > Genel: Tam / Sade (varsayılan) / Kapalı, boyut %80-130, sarsılma.
- "Kapalı" modda yalnızca start ışıkları kalır.
- Test: `tools/hud_test.tscn`. Ekran görüntüsü: `tools/screenshot.tscn -- <klasör> hud 0 sunny 3` (HUD_SIZE=1920x1080).

### ADIM 5 notları
- Güneşli: güneş 24° ve sıcak; gölge ortam ışığı maviye çekildi; uzak pus (aerial perspective) ve güneşe doğru parıltı.
- Ton eşleme: güneşli görünümde Filmic (ACES ile yan yana karşılaştırıldı: siyahlar daha az kapanıyor, parlaklar
  daha yumuşak). Yağmur/gece/bulutlu/gün batımı ACES'te kaldı. AgX Godot 4.3'te yok.
- Yol kenarındaki ağaçlar Yüksek ayarda da gölge veriyor (arkadaki orman yalnız Ultra). Gölge kenarı yumuşatıldı.
- Bulutlar: gri alt, aydınlık üst, ince yerde parlak kenar. Kuru asfaltta alçak güneşte geniş parlama.
- Güneşli, 24 araç, 1600x900: Orta 196, Yüksek 164, Ultra 139 FPS.
- Test: `tools/light_test.tscn`. Sabit açılı çekim: `tools/screenshot.tscn -- <klasör> light 0 sunny 3`.

### ADIM 6 notları
- Asfalt: ince taş dokusu, yavaş ton farkları, dikdörtgen yamalar (derz çizgili), yarış çizgisinde koyulaşma,
  frenleme bölgelerinde lastik izleri, çizgi dışında lastik kırıntısı, kenarda toz. Hepsi dünya konumundan
  hesaplandığı için tekrar eden desen yok; normal haritaları artık dikişsiz.
- Zemin (`shaders/ground.gdshader`): çim, kum ve çakılda renk yamaları, kuruyan bölgeler, kabartı; yeşiller soluk.
- Yol kenarında kısa instanced çim (`scripts/track/verge_grass.gd`); yeşil pistlerde, yalnız yakında (70 m),
  pit yolunda ve çakılda yok. Düşük ve Düşük-Orta ayarlarda kapalı/seyrek.
- Yarış çizgisi: yola yatık, aralıklı, yarı saydam bloklar (yeşil/sarı/kırmızı). Pit rehberi ok olarak kaldı.
  Ayarlardan kapatma zaten vardı.
- Hazır CC0 doku gerekmedi.
- Güneşli, 24 araç: Orta 174, Yüksek 139, Ultra 121 FPS.

### ADIM 7 notları
- Ağaçlar Blender betiğiyle üretildi (`tools/generate_scenery.py`): 3 çam, 3 geniş yapraklı, servi, çalı;
  alpha scissor yapraklar, renk farkı. Yakın model (330-430 üçgen), orta model (68-96) ve en uzakta billboard.
- Ormanlar kümeler halinde; yol, kaçış alanı ve pit yolu boş. Palmiye, kaya ve sivri kayalar eski basit şekil.
- Pist kenarı: uydurma markalı panolar, virajlarda kırmızı-beyaz bariyer, reklam köprüsü, saman balyaları ve
  beyaz çadırlar (yeşil bölgelerdeki pistlerde). Hepsi bariyer çizgisinde veya arkasında; sürüş değişmedi.
- Seyirciler insan silueti; uzakta billboard.
- 24 araç, güneşli: Orta 133, Yüksek 118, Ultra 103 FPS.

### ADIM 8 notları
- Yağmur görünümü: süt grisi gökyüzü (bulut kontrastı korunuyor), 60 m'ye kadar net, 320 m'de ufuk renginde kaybolan
  derinlik sisi (Godot'nun FOG_MODE_DEPTH'i). Dinamik havada sis kademeli kapanır; kuru görünümler aynı kaldı.
- Islak asfalt: suyun altında ayna payı (METALLIC), daha geniş birikintiler, bakış yönünde ince dalgalanma.
- Kök neden: yansımalar neredeyse görünmüyordu çünkü `ssr_max_steps` 64 ışını birkaç on pikselde bitiriyordu.
  Islakta 256 (SDFGI açıksa 384) adım ve daha geç sönme ile ağaç, bariyer, köprü ve araç yansımaları dikey uzuyor.
  Ekran dışı için gökyüzü yansıması kullanılıyor (ReflectionProbe gerekmedi).
- SSR kapalı ayarlarda yol yeni gri gökyüzü rengiyle parlıyor.
- 24 araç, yağmur: Orta 199, Yüksek 168, Ultra 133 FPS.

### ADIM 9 notları
- Arka ışık: ortası sıcak beyaz-kırmızı, çevresi doygun kırmızı; yanıp söner ama tam sönmez. Kanat yan plakalarında
  yalnız yağmurda yanan dikey LED şeritler (hasarda kanatla birlikte kopar).
- Oyuncu ve en yakın 4 araçta gölgesiz, kısa menzilli kırmızı ışık; her birinin yolda bakana doğru uzayan yansıması.
- Glow: ADDITIVE uzakta spreyi ve beyazları patlattı; SCREEN seçildi. Yalnız yağmur ve gecede uygulanıyor, kuru
  gündüz görünümü değişmesin diye orada SOFTLIGHT kaldı.
- Sprey: yumuşak, rastgele dönen duman dokulu bulut; araç hızının yarısıyla çıkıp geride şişiyor, 80 km/h altında az,
  200 km/h üstünde yoğun; lambaya yakın kısmı kızarıyor. Parçacık sayısı grafik ayarından geliyor.
- Yağmur çizgileri hıza göre eğiliyor; mercek damlaları Ayarlar'dan kapatılabiliyor.
- 24 araç, yağmur: Çok Düşük 229, Düşük 205, Orta 185, Yüksek 150, Ultra 129 FPS.
- Yeni test: tools/spray_test. Yeni ekran görüntüsü kipi: `screenshot.tscn -- <klasör> follow`.

### ADIM 10 notları
- SDFGI Ultra'da açık/kapalı karşılaştırıldı: görünür kazanç yok, serin gölge tonu kayboluyor, %1 en düşük FPS
  52 → 14, bellek +210 MB. Kapalı kaldı.
- Araç altı temas gölgesi araç biçiminde: gövde, taban ve dört lastik (`TextureFactory.contact_shadow()`).
- Kaporta: daha parlak vernik ve sıyırma açısında gökyüzü yansıması.
- 24 araç, yoğun yağmur: 199 / 190 / 170 / 149 / 123 FPS; güneş: 182 / 165 / 145 / 124 / 109 (Çok Düşük → Ultra).
- Önce/sonra görüntüleri `docs/gfx/` içinde (`docs/.gdignore` ile oyuna girmez).
- 21 test 0 hata, `validate_project.py` 0 hata. Rapor: `MORNING_REPORT_GFX.md`.

