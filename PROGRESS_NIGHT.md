# Gece çalışması (0.6.0) — ilerleme

Dal: `night` (`big-world` üstünden). Birleştirme, etiket, yayın YOK.
Başlangıç: 2026-12-31 01:22. Bitiriş en geç 09:00'da başlar.

## Kaldığın yer
Gece bitti. Sabah raporu: MORNING_REPORT_NIGHT.md. Windows sürümü: build/night/windows/APEX24.exe.

## Temel FPS (bölüm 1'den önce)
`tools/bench.tscn -- 2,3 1 sunny` (Monte Azur, 24 araç, 1600x900, RTX 3070 Laptop), 3 koşu:
- Orta: 142.9 / 120.4 / 121.2 → ortanca 121
- Yüksek: 100.9 / 103.2 / 96.9 → ortanca 101

## Bölümler
- [x] 1. Çitler yola taşıyor (clearance_test 10 pist 0 ihlal; 10 pistte YZ turu 0 bariyer teması)
- [x] 2. Dikiz aynası (viraj uyarısı kalktı; hud_test; FPS Orta ~118 / Yüksek ~99)
- [x] 3. Hız göstergesi
- [x] 4. Uydurma pilot ve takım adları
- [x] 5. Gerçekçi pilot
- [x] 6. Monte Azur binaları (riviera_test, clearance_test 1. pist 0 ihlal; gündüz/gece tur görüntüsü)
- [x] 7. Kendi zekânla geliştir (stüdyo, podyum, tur rekorları, start ışıkları)
- [x] Bitiriş (33 başsız test, clearance 10 pist, tam yarış, ağ testi: 0 hata; VERSION 0.6.0)

## Kararlar
- 1: Çit artık bariyer duvarının kendi örneklerini izleyen kesintisiz şerit (panel yerleştirmek yerine); duvarın 14 cm dışında.
- 1: Duvar en az kerb + 15 cm uzakta; kerb üstünde duvar olmasın.
- 1: Duvar metre başına en çok 20 cm (pit çevresinde 35 cm) içeri/dışarı kayar; ani çıkıntı yok.
- 1: Daralmalar 30 m yerine 110 m'de, en dar yer 10 m (eski 9,4) — iki araç yan yana rahat sığsın.
- 1: Çarpışma duvarı artık örnekler arasında da çizilen duvarla aynı yerde; pit duvarında aracın yanı duvarın yüzünde durur.
- 1: Test (tools/clearance_test) pencereli çalışır: başsız motor MultiMesh konumlarını saklamıyor. Yalnız çit değil; DRS/fren tabelaları, pit burnu, kontrol direkleri, ışık direği, sponsor köprüsü, çim tutamları ve pit güvertesi de taşıyormuş, düzeltildi.
- 2: Ayna kamerası arka kanadın hemen arkasında: kendi araç görüntüye hiç girmiyor. 30 Hz, FXAA, glow/SSR/SSAO/SDFGI kapalı, 260 m görüş.
- 2: "Pit menüsü açık" = düğmeyle açılmış ya da az önce değiştirilmiş; yalnız pit isteği verilmişken (kart köşede dururken) ayna kalır.
- 3: Ortada yuvarlak kadran (vites, 3 sabit hane hız, devir yayı), dışında fren/gaz yayları, solda ERS, sağda DRS ve pit sınırlayıcı. Küçük ekranda büyük HUD ölçeğinde kadran biraz küçülür ki yolu kapatmasın.
- 4: 24 pilot, 12 takım, sponsorlar, numara ve renkler baştan uyduruldu; iç kimlikler aynı kaldı. PETRONIX (gerçek marka parodisi) reklam panosu da değişti. custom_test'teki sabit 44 numarası artık roster'dan okunuyor.
- 5: Gövde+kollar tek yüzey (voksel birleştirme), kırışıklar yüksek poligondan normal/AO pişirildi; kol için Skeleton3D + iki kemikli IK; eldivenler direksiyonun parçası (el hiç ayrılmaz); kemer/HANS/yaka tulum yüzeyine oturtuldu. Kask yeniden modellendi, desen takım vurgu renginde. Testler model_test'te.
- 5: FPS uyarısı: pilotlu/pilotsuz aynı (GPU ısınınca ikisi de ~%15 düşük); sonda big-world ile dönüşümlü ölçülecek.
- 5: Pit ekibi insan figürü değil, senin V2.2'de istediğin özgün robot ikilisi; lego görünümlü insan olmadığı için değiştirmedim.
- 6: Yola 60 m'den yakın binalar caddeye dönük ve ayrıntılı (girintili pencere, pervaz, panjur, balkon korkuluğu, kapı, dükkân cephesi, tente, 4 çatı tipi); 85 m'den uzakta sade kutuya geçer. Cam ayrı bir gölgelendirici: gündüz ayna gibi, gece pencerelerin üçte biri yanar.
- 6: Ölçümde asıl yükün binalar değil hız göstergesi (her karede 1,3 ms) ve ayna olduğu çıktı: gösterge şekilleri tek gölgelendiriciye alındı, yazılar yalnız değişince çiziliyor; aynada seçilemeyen küçük şeyler (çim, seyirci, çit teli, pilot kolları) aynaya çizilmiyor, ayna 130 m görüyor.
- 6: FPS: gece sürümü bir ara başlangıcın %73'üne düşmüştü; iyileştirmelerden sonra sıcak GPU ile tam turda Orta %88-92, High ~%90. Bu dizüstüde aynı kod 106-122 FPS arasında oynuyor (ısınma); 90 dakika dolduğu için bıraktım, gece sonunda yine ölçülecek.
- 6: tools/bench.gd artık tohumlu ve BENCH_SECONDS=85 ile tam tur ölçebiliyor (14 sn'lik örnek, yapay zekâ çizgisi değişince pistin başka yerine denk geliyordu).

- Son FPS: ayna gölgeleri (görüş 75 m) ve yazı mesafesi (30 m) düzeltildi; yine de Orta %89, Yüksek %85 (hedef %90 tutmadı). Süre aşıldığı için bırakıldı.

## 7. bölüm: en göze batan 10 eksik (etki / risk, 1-5)
1. Menü, garaj ve sonuç ekranının yarısı simsiyah boşluk — 4 / 1
2. Podyum zayıf: boşlukta üç kutu, 2. ve 3. ters tarafta — 4 / 1
3. Yarış çizgisi iri, düz kare bloklar — 5 / 2
4. En iyi tur kaydedilmiyor; oyuncu kendini geçtiğini göremiyor — 4 / 2
5. Start ışıkları küçük beş yuvarlak; yayın hissi yok — 3 / 1
6. Gece gökyüzündeki yıldızlar kare piksel — 2 / 1
7. Gece Monte Azur'da asfalt çok karanlık — 3 / 2
8. Hayalet (çarpışmasız) araçlar kendi aracın dahil tamamen hologram; kokpitte göz yoruyor — 3 / 3
9. Bitiş anı sönük: yalnız tek satır yazı — 3 / 1
10. Yapay zekâ savunması ve geçiş çeşitliliği sınırlı — 4 / 4

- 7: Önce 1 ve 2 (risk 1) yapıldı: stüdyo duvarı (shaders/studio_wall), numaralı basamaklar, 2-1-3 sırası, pist adı, konfeti. Test: tools/showroom_test.
- 7: 3 (ince çizgi) denendi ve geri alındı: daha önce saydam blok istenmişti, ground_test de bunu denetliyor.
- 7: 4 yapıldı: rekor yalnız oyuncunun kendi sürdüğü, iptal edilmemiş turdan; pist başına kuru/yağmur ayrı. Test: tools/records_test.
- 7: 5 yapıldı: beş çift lambalı panel, yolun üstüne taşmayacak boyda. 6-10 yapılmadı (bitiriş saati).
