# Gece çalışması (0.6.0) — ilerleme

Dal: `night` (`big-world` üstünden). Birleştirme, etiket, yayın YOK.
Başlangıç: 2026-12-31 01:22. Bitiriş en geç 09:00'da başlar.

## Kaldığın yer
Bölüm 1-4 bitti, bölüm 5: pilot yapıldı, pit ekibi üzerinde.

## Temel FPS (bölüm 1'den önce)
`tools/bench.tscn -- 2,3 1 sunny` (Monte Azur, 24 araç, 1600x900, RTX 3070 Laptop), 3 koşu:
- Orta: 142.9 / 120.4 / 121.2 → ortanca 121
- Yüksek: 100.9 / 103.2 / 96.9 → ortanca 101

## Bölümler
- [x] 1. Çitler yola taşıyor (clearance_test 10 pist 0 ihlal; 10 pistte YZ turu 0 bariyer teması)
- [x] 2. Dikiz aynası (viraj uyarısı kalktı; hud_test; FPS Orta ~118 / Yüksek ~99)
- [x] 3. Hız göstergesi
- [x] 4. Uydurma pilot ve takım adları
- [ ] 5. Gerçekçi pilot
- [ ] 6. Monte Azur binaları
- [ ] 7. Kendi zekânla geliştir
- [ ] Bitiriş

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
