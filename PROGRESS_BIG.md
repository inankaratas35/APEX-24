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
- [ ] 2.  Gerçek boyutta pistler (f1-circuits, MIT), tur sayıları ve süreleri
- [ ] 3.  Gerçekçi araç modeli (parça parça generate_f1_car)
- [ ] 4.  Yarış kontrolü: bayraklar, VSC, Safety Car, cezalar
- [ ] 5.  Monte Azur çevresi (sonra diğer 9 pist)
- [ ] 6.  Son kontrol, docs/big, FPS tablosu, VERSION 0.5.0, MORNING_REPORT_BIG.md (en son)

## Notlar

- 1A: D-pad artık menu_up/down/left/right; reset_car = R veya D-pad yukarı BASILI (1,5 sn, race.gd). Sıfırlama host'ta doğrulanır, yol açılınca yapılır, 3 sn hayalet (devrilme ve YZ sıkışması da aynı yoldan).
- 1A: L3 (hız sınırlayıcı) artık yalnız pit çevresinde açılır. Duraklatma menüsü odağı: hata yoktu (Godot bırakıyor), pad_test'e koruma eklendi.
- 1B: pit yolu son virajın İÇ tarafında; 80 m ağız, 3 m çim + bariyer, otomatik pit yalnız bariyer başlangıcından sonra (offset >= PIT_GAP). Sabitler track_generator.gd; Aşama 2'de yeni pistlerde pit_entry_test tekrar koşulmalı. PIT_MOUTH_BEND: ağız dışa kıvrımda olmasın diye giriş kaydırılıyor.
- 1B: yapay zekâ pite kendisi sürüyor (pit assist artık girişte direksiyona dokunmuyor).
- 1D: Rule.FULL = 3 (sona eklendi). race.no_contact(): temas yok, döküntü araca çarpmaz, YZ frenlemez (kendi çizgisine yayılır), yakın araçlar saydam. AŞAMA 4'te: bu modda temas cezası/SC/VSC yok, yalnız sarı bayrak + yolda kalan araç kısa süre sonra kaldırılır.
- Ağ testi Tam Hayalet: %LOCALAPPDATA%/Temp/apex24-gfx/net_full.sh (host'a "full" argümanı).
