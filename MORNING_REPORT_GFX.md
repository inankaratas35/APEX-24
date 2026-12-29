# APEX 24 — grafik ve kaza çalışması raporu

10 adımın hepsi bitti; hiçbir adım geri alınmadı. Branch: `gfx/broadcast-look`. **main'e birleştirilmedi, push edilmedi.**

## Ne değişti

| Adım | Sonuç |
|---|---|
| 1. Kazalar | Parça bazlı temas, momentum korunuyor; rakibe vurunca spin ve kopan parça |
| 2. Kamera | T-cam varsayılan ve kalıcı |
| 3. Araç | Blender'da kodla üretilen yeni model, 4 detay seviyesi |
| 4. HUD | Sade yayın düzeni; Tam / Sade / Kapalı, boyut ayarı |
| 5. Işık | Alçak sıcak güneş, mavi gölge, uzak pus, yeni bulutlar |
| 6. Zemin | Dokulu asfalt, yamalar, lastik izi, kısa çim |
| 7. Pist kenarı | Gerçek ağaçlar, uydurma markalı panolar, bariyer, köprü, seyirci |
| 8. Yağmur | Süt grisi gökyüzü, uzakta sis, ayna gibi ıslak yol |
| 9. Sprey ve ışık | Parlayan arka lamba, kırmızı yansıma, su bulutu, hıza göre eğilen yağmur, mercek damlaları |
| 10. Son kontrol | Araç altı gölgesi, kaporta yansıması, ölçüm |

Önce (main) ve sonra, T-cam ve takip kamerası (solda önce, sağda sonra):
[güneş](docs/gfx/sunny.jpg) · [yağmur](docs/gfx/rain.jpg) · [gece](docs/gfx/night.jpg)

## Performans (24 araç, 1600x900, 1. pist, RTX 3070 Laptop, ortalama FPS)

| Ayar | Yoğun yağmur | Güneş | Hedef |
|---|---|---|---|
| Çok Düşük | 199 | 182 | — |
| Düşük | 190 | 165 | — |
| Orta | 170 | 145 | 90 |
| Yüksek | 149 | 124 | 60 |
| Ultra | 123 | 109 | 45 |

Hedefler tuttuğu için sprey, SSR adımı ve ağaç LOD'u azaltılmadı. Daha zayıf ekran kartında ölçülmedi.

**SDFGI kapalı kaldı:** Ultra'da açınca görünür kazanç yok, gölgelerin serin mavi tonu kayboluyor, %1 en düşük FPS
52'den 14'e iniyor ve 210 MB fazla bellek kullanıyor.

## Testler

21 testin hepsi 0 hata (ağ testi: 1 sunucu + 2 istemci), `validate_project.py` 0 hata. Islak yolda titreme ölçüldü:
SSR açık/kapalı arasında fark yok; saf beyaz piksel %0.

## Bilmen gerekenler

- **Sürüm 0.4.0 oldu.** 0.3.0 kullanan biri odaya katılamaz; herkes güncellemeli.
- **Kazalar daha sert:** yarış başına spin 0 → 1,9, hasarlı biten araç 0 → 1,2 (10 yarış ortalaması).
- **T-cam kadrajı:** ön lastikler %30/%75 yerine %34/%66'da; aracın iz genişliği bunu veriyor.
- **Kayıtlı ayarın varsa** yeni MSAA değeri için grafik ön ayarını bir kez yeniden seç.
- **HUD "Kapalı"** modunda yalnız start ışıkları görünür.
- **Glow (SCREEN)** yalnız yağmur ve gecede; kuru gündüz değişmesin diye orada SOFTLIGHT kaldı.
- Ekran dışı yansımalar için gökyüzü yansıması kullanılıyor (ReflectionProbe eklenmedi). AgX Godot 4.3'te yok.
- Palmiye, kaya ve sivri kayalar eski basit şekilde.
- Yazı tipi ve hazır doku indirilmedi; her şey projede üretildi.
- **Kurulanlar:** Blender 5.2.6 LTS. Ayrıca çalışma klasörü kaybolunca taşınabilir Godot 4.3'ü yeniden indirdim
  (`%LOCALAPPDATA%\Programs\Godot`, sağlaması doğrulandı).
- HUD adımında depoya ikinci bir arka plan oturumu da yazdı; değişikliğini koruyup üzerine devam ettim.

## Sıradaki komutlar

Denemek için (PowerShell, proje klasöründe):

```
& "$env:LOCALAPPDATA\Programs\Godot\4.3-stable\Godot_v4.3-stable_win64_console.exe" --path .
```

Beğenirsen birleştirmek için:

```
git switch main
git merge gfx/broadcast-look
```

Ayrıntılı notlar: [PROGRESS_GFX.md](PROGRESS_GFX.md).
