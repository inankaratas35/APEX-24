# Büyük güncelleme (0.5.0) — ilerleme

Dal: `big-world` (v0.4.0 üstünden). main'e birleştirme ve yayınlama YOK; kullanıcı isteyecek.
Her aşama sonunda: testler, ekran görüntüsü kontrolü, ayrı commit, sormadan devam. Bozulursa geri al + rapora yaz.
Tek oyuncu, çok oyuncu ve yapay zekâ üçü de çalışmalı; kurallar host'ta hesaplanır.
EA F1'den model/doku/ses/arayüz/logo alınmaz; pist, takım, marka adları uydurma kalır.

Godot: %LOCALAPPDATA%\Programs\Godot\4.3-stable\Godot_v4.3-stable_win64_console.exe
Blender: %LOCALAPPDATA%\Programs\Blender\blender-5.2.6-windows-x64\blender.exe

## Aşamalar

- [x] 1A. Gamepad yön tuşları, basılı tutarak sıfırlama, yarış menüsü (reset_test, pad_test)
- [x] 1B. Ayrı pit yolu, yanlışlıkla pite girme yok (pit_entry_test: 10 pist, 50 geniş çıkış + 20 bilerek giriş)
- [x] 1C. Radmin VPN adresi öne (address_test; lobide her adres ayrı kopyala düğmesi)
- [x] 1D. Tam Hayalet modu (full_ghost_test 24 araç 5 tur 0 temas; net full 1+2 temas 0)
- [x] 2.  Gerçek boyutta pistler (f1-circuits, MIT), tur sayıları ve süreleri (track, laptime 30/30, race_length, full_race, load ≤11 sn)
- [x] 3.  Gerçekçi araç modeli (tools/f1car/, model_test, 4 inceleme turu; ~280k/30k/9k/3k üçgen)
- [x] 4.  Yarış kontrolü (race_control_test, net_test ağda SC, net_full)
- [x] 5.  Monte Azur çevresi ve diğer 9 pist
  - [x] Monte Azur: scripts/track/riviera.gd (liman, yatlar, yamaç şehri, kumarhane, havuz, tünel, yankı, göz alışması), riviera_test
  - Düzeltildi: firkete virajındaki normal yavaşlık sarı bayrak çıkarıyordu (3 turda 23 kez)
  - [x] Diğer 9 pist: scripts/track/landscape.gd (ufuk halkası + bölgeye özgü yapılar), surroundings_test
  - Not: bu makinede bench aynı kodda 60-120 FPS oynuyor; FPS tablosu birkaç ölçümle yazılacak
- [x] 6.  Son kontrol, docs/big, VERSION 0.5.0, MORNING_REPORT_BIG.md; FPS tablosu kullanıcı isteğiyle atlandı

## Notlar

- 1A: D-pad artık menu_up/down/left/right; reset_car = R veya D-pad yukarı BASILI (1,5 sn, race.gd). Sıfırlama host'ta doğrulanır, yol açılınca yapılır, 3 sn hayalet (devrilme ve YZ sıkışması da aynı yoldan).
- 1A: L3 (hız sınırlayıcı) artık yalnız pit çevresinde açılır. Duraklatma menüsü odağı: hata yoktu (Godot bırakıyor), pad_test'e koruma eklendi.
- 1B: pit yolu son virajın İÇ tarafında; 80 m ağız, 3 m çim + bariyer, otomatik pit yalnız bariyer başlangıcından sonra (offset >= PIT_GAP). Sabitler track_generator.gd; Aşama 2'de yeni pistlerde pit_entry_test tekrar koşulmalı. PIT_MOUTH_BEND: ağız dışa kıvrımda olmasın diye giriş kaydırılıyor.
- 1B: yapay zekâ pite kendisi sürüyor (pit assist artık girişte direksiyona dokunmuyor).
- 1D: Rule.FULL = 3 (sona eklendi). race.no_contact(): temas yok, döküntü araca çarpmaz, YZ frenlemez (kendi çizgisine yayılır), yakın araçlar saydam. AŞAMA 4'te: bu modda temas cezası/SC/VSC yok, yalnız sarı bayrak + yolda kalan araç kısa süre sonra kaldırılır.
- Ağ testi Tam Hayalet: %LOCALAPPDATA%/Temp/apex24-gfx/net_full.sh (host'a "full" argümanı).
- 2: veri data/circuits.gd (tools/import_circuits.py; kaynak depo yeniden indirilmeli). Singapur ters çevrildi; Monaco start=2420, Silverstone start=3180. Yükseklik elle. Monaco 9,4 m'ye daralan bölümler (TrackGenerator.half(i)).
- 2: tur süresi = plan_corner 0.94 / plan_brake 0.88 (yapay zekâ profili aracın fiziğinden), en-az-bükülme yarış çizgisi, COTA ve Silverstone için grip/wing. Testler zemini açarken width_half'ı da büyütmeli.
- 2: pit 360 m; 12 takım garajı (her biri 2 araçlık, ikinci araç arkada bekler). Ayrıca yapılmadı: 24 ayrı garaj.
- 2: AŞAMA 4 için: pist sınırı ihlali = dört teker dışarıda (araç merkezi half + 1,0 m ötesi). `car.off_track` merkezden 0,2 m'de tetiklenir (zemin fiziği için); yapay zekâ Interlagos/Monaco'da 0,5 m'ye kadar taşıyor, ihlal sayılmamalı.

- 3: parça adları "<grup>_<malzeme>[_v<n>]"; takım şekli CarMeshBuilder.shape(team). Doku pişirme GPU'da ~10 dk (CPU ~18 dk). --no-bake yalnız ağ biçimlendirme içindir.
- 4: scripts/race/race_control.gd (host). Basit modda ceza yok, yalnız bayrak + pist sınırı uyarısı. "Hatalı çıkış": 5 ışık yanıkken gaza yeni basmak (araçlar ışıklar sönene dek yerinde durduğu için böyle tanımlandı). Yeniden başlamada lider çizgiyi geçince herkes için geçiş serbest (gerçekte her araç kendi geçişinden sonra).
- 4: yolda kalan sürülebilir araç yol kenarına alınır, hurda araç kaldırılır. YZ bayrak için yumuşak fren yapar (sert fren startta zincirleme çarpma yapıyordu).

- 6: mavi bayrak hatası düzeltildi (Aşama 4'ten): yol veren araç bir karede 7 m yana sıçrıyordu; tam yarışta araç başı 2,8-4,1 pit (bir araç 8). Şimdi düz yolda tarafını seçip bekliyor; 4 tam yarışta 1,6-1,8 pit (1-3). race_control_test "blue_flag": 40 noktada temas 3, geçiş 23 (eski: 22 temas).
- 6: full_race_test fiziği her adımda bir kez ilerletiyor (parçalar gerçek oyundaki gibi uçuyor); tam yarış yaklaşık 35 dk sürer.

- 6: yarış artık kazanandan sonra bir buçuk tur açık (eski 45 sn). v0.5.0 kullanıcı isteğiyle yayınlandı (big-world dalından, main birleştirilmedi).

### Tur süreleri (kuru, yapay zekânın en iyi uçan turu; 2026-12-30)

| Pist | Hedef | Zor | Orta (hedef +%3) | Kolay (hedef +%7) |
|---|---|---|---|---|
| monte_azur | 1:14 | 1:15.92 (+2,6%) | 1:16.73 (+0,7%) | 1:20.02 (+1,1%) |
| schwarzwald | 1:16 | 1:17.95 (+2,6%) | 1:18.88 (+0,8%) | 1:21.83 (+0,6%) |
| al_sahra | 1:33 | 1:33.95 (+1,0%) | 1:34.82 (-1,0%) | 1:37.87 (-1,7%) |
| kyoto | 1:32 | 1:34.13 (+2,3%) | 1:35.30 (+0,6%) | 1:39.03 (+0,6%) |
| alps | 1:07 | 1:08.45 (+2,2%) | 1:09.10 (+0,1%) | 1:11.15 (-0,8%) |
| strada | 1:22 | 1:23.00 (+1,2%) | 1:23.68 (-0,9%) | 1:26.35 (-1,6%) |
| neo_tokyo | 1:35 | 1:35.62 (+0,6%) | 1:36.77 (-1,1%) | 1:40.42 (-1,2%) |
| canyon | 1:37 | 1:38.93 (+2,0%) | 1:40.13 (+0,2%) | 1:43.90 (+0,1%) |
| moorland | 1:29 | 1:30.97 (+2,2%) | 1:32.02 (+0,4%) | 1:35.33 (+0,1%) |
| serra | 1:12 | 1:13.52 (+2,1%) | 1:14.25 (+0,1%) | 1:17.10 (+0,1%) |

Zor sütunu hedefe göre; Orta/Kolay sütunları kendi beklenen süresine (hedef ×1,03 / ×1,07) göre sapma. Duvar teması: 0. 0-100: 2,63 sn, üst hız 346 km/h.
Alps tam yarış (71 tur, 24 araç): sonuna kadar hatasız, bellek 49 MB sabit, kare süresi artmadı, araç başı 1,7 pit.
