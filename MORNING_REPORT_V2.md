# APEX 24 — V2 Sabah Raporu

Günaydın. Yedi aşamanın hepsi tamamlandı ve `main` dalına gönderildi. **Release etiketi oluşturmadım**;
onayın olduğunda en alttaki komutu çalıştırman yeterli.

## Önce bunlar

- **Sesleri kulakla dinleyemedim.** Testler dosyaların bozuk olmadığını ve oyunda çaldığını doğruluyor,
  "güzel duyuluyor mu" sorusuna cevap veremiyor. İlk bakman gereken şey bu.
- **Sürüş hissini ben süremedim.** Klavye ve gamepad olaylarıyla otomatik testler geçiyor; hissi sen onayla.
- **Multiplayer yalnızca aynı bilgisayarda** (1 host + 2 istemci) denendi, internet üzerinden değil.
- **GitHub release iş akışı hiç çalıştırılmadı** (etiket yok). İlk çalışmasını Actions sekmesinden izle.
- **Grafik ayarın "Orta" yapıldı.** Son benchmark bellek yetersizliğinden yarıda kesildi ve ayar dosyanda
  test ön ayarı kaldı. Önceki grafik seçimin kayıtlı olmadığı için varsayılana (Orta) getirdim.
  Başka bir ayar kullanıyorsan tekrar seç. Ses, dil ve yardım ayarların değişmedi.

## FPS: önce / sonra

Ölçüm: 24 araç, şiddetli yağmur, 1600x900, pist 1, otopilot. Değerler "ortalama / en kötü %1".
"Önce" = V1 kodunun aynı benchmark ile yeniden ölçümü. "Sonra" = iki koşunun aralığı.

### RTX 3070 Laptop

| Ön ayar | V1 (önce) | V2 (sonra) | Hedef | Durum |
|---|---|---|---|---|
| Çok Düşük | yoktu | 176–220 / 68–84 | dahili GPU'da 60+ | aşağıdaki tabloya bak |
| Düşük | 132 / 69 | 148–171 / 60–68 | orta sınıfta 120+ | RTX'te geçiyor, orta sınıf kartta ölçülmedi |
| Orta (varsayılan) | 88 / 45 | 101–111 / 51–65 | 60–100+ | geçti |
| Yüksek | 63 / 33 | 74–77 / 45–47 | 65–90+ | geçti |
| Ultra | 30 / 18 | 52–55 / 27–38 | 50–60+ | geçti |

### Intel UHD (dahili GPU, `--gpu-index 1`)

| Ön ayar | Ortalama / %1 |
|---|---|
| Çok Düşük | 63–65 / 17–29 |
| Düşük | 41–47 / 19–27 |

- Dahili GPU'lu arkadaşların **"Çok Düşük"** seçmeli. "Düşük" bu kartta 60'a ulaşmıyor.
- UHD'de en kötü %1 değeri düşük; ara sıra takılma hissedebilirler. İris Xe / Vega'da ölçüm yapamadım
  (UHD onlardan zayıf, onlarda daha iyi olmasını bekliyorum ama doğrulamadım).
- **Ultra'da SDFGI varsayılan olarak kapalı** (yaklaşık 10 FPS tutuyordu). Ayarlar > Grafik'ten açılabilir.

Yapılanlar: 5 ön ayar, çözünürlük ölçeği (%50–100) + FSR 1.0, V-Sync ve FPS sınırı, ağaç yoğunluğu ve
görüş mesafesi, uzaktaki araçlar için basit model, kameranın arkasındaki/uzaktaki sprey kapatma, ucuz
boyalı gökyüzü, SSR kapalıyken sahte ıslak yol parlaması, AI karar sıklığını düşürme, yükleme ekranında
shader ön ısıtma.

## Sürüş: klavye ve gamepad

Sorunun ölçülen hali (V1 → V2):

| Ölçüm | V1 | V2 |
|---|---|---|
| Viraj çıkışında arka lastik kayma açısı | 1.24 rad (spin) | 0.044 rad |
| 300 km/s'de tek tuş dokunuşunda dönme hızı | 1.34 rad/s | 0.12 rad/s |

V2'de 0–100 km/s: kuru 2.50 sn, yağmurda 3.43 sn.

Nasıl düzeltildi:
- Lastik modeli yenilendi (birleşik kayma; arka tutuş ön tutuştan biraz yüksek).
- Direksiyon açısı hıza göre sınırlanıyor.
- Klavyede kısa dokunuş yüksek hızda yalnızca kısmi direksiyon veriyor, basılı tutunca tama yaklaşıyor.
- Gamepad çubuğunda eğri (1.55) ve ölü bölge (0.08), tetiklerde ölü bölge (0.04).

**Varsayılan yardımlar** (Ayarlar > Sürüş Yardımları): Çekiş Kontrolü tam, Denge Kontrolü +
Karşı Direksiyon açık, ABS açık, Otomatik Pit Hız Sınırlayıcı açık, Pit Yolu Direksiyon Yardımı açık,
titreşim açık. Daha "ham" bir his için önce Çekiş Kontrolü'nü orta yap, sonra Denge Kontrolü'nü kapat.

Kodda ayar yapmak istersen:
- `scripts/input/driver_input.gd`: `key_authority` (tuş dokunuşunun gücü), `_ramp_steer` (direksiyon hızı),
  `PAD_CURVE`, `PAD_DEADZONE`.
- `scripts/car/formula_car_controller.gd`: `MU` (genel tutuş), `REAR_GRIP`, `WET_GRIP`, `max_steer_at`.

## Ses

Bütün sesler (34 adet WAV, 16-bit mono, 44.1 kHz) `tools/generate_audio.py` ile **sıfırdan sentezlendi**.
Dışarıdan kayıt kullanılmadı.

- **Motor:** 6 devir bandı (3500–15500 rpm) × gazda / gaz kesik = 12 döngü. On silindirli ateşleme düzeni
  tadında darbe dizisi, egzoz rezonansları (520 / 1350 / 2900 / 5200 Hz), silindirler arası farklılık,
  zamanlama titremesi, yumuşak doyum. Oyun devire göre komşu iki bandı karıştırıp perdesini kaydırıyor.
- **Ek sesler:** vites atma/düşürme, egzoz patlamaları, wastegate, turbo ve dişli ıslığı, lastik çığlığı,
  kerb, rüzgâr, yağmur, sürtme, çarpma, pit tabancası, kriko, telsiz, start sinyalleri.
- En yakın 3 rakibin motoru 3 boyutlu olarak duyuluyor. Ses Mikseri: motor / efekt / hava.

İncelenip **kullanılmayan** kaynaklar: OpenGameArt'taki yarış arabası döngüleri (yol arabası kaydı) ve
Wikimedia'daki Red Bull RB1 (2005) kaydı (CC BY-SA 3.0).

## Nasıl test edersin

**Hasar:** Yarış ayarlarında "Hasar Sistemi" = Standart. Duvara veya başka araca sert vur. Sağdaki araç
şeması renk değiştirir, kanatlar kırılabilir, araç hasarlıyken "ARAÇ HASARLI" uyarısı çıkar. Standart modda
pite kadar sürülebilir; Gerçekçi modda her zaman değil.

**Pit stop:** Klavye / gamepad:

| İşlem | Klavye | Gamepad |
|---|---|---|
| Pit isteği (BOX BOX) | B | D-pad yukarı |
| Lastik seç | Q / E | D-pad sol / sağ |
| Hasar onarımı aç/kapat | V | D-pad aşağı |
| Elle pit sınırlayıcı | L | Sol çubuğa bas |

1. B'ye bas; ekranda pit girişine kalan mesafe ve yön görünür (giriş start/finiş düzlüğünde).
2. Pit tarafına yaklaş. Yardımlar açıkken oyun frenliyor, pit yoluna giriyor, kutunda duruyor ve çıkarıyor
   (pit yolunda direksiyon, gaz ve fren otomatik).
3. Lastik + onarım yaklaşık 5.7 sn. Çıkışta kısa süre hayalet olursun.

**Hayalet modu:** Yarış ayarlarında "Start Hayalet Modu" ilk 5 saniye için. Yarışta spin at, ters dur ya da
pist ortasında dur: araçlar yarı saydam camgöbeği olur, "HAYALET BÖLGESİ" yazar. Araçlar ancak birbirinden
1.5 m'den fazla ayrılınca tekrar katılaşır. Duvarlar her zaman katıdır.

**Multiplayer:** Hasar, lastik, pit durumu ve hayalet modu host'tan istemcilere aktarılıyor.

## Doğrulama

| Test | Sonuç |
|---|---|
| `validate_project.py` | 0 hata |
| Ses dosyası ve çalışma testi | 0 hata (34 dosya) |
| Klavye + gamepad sürüş testi (10 pist, kuru + yağmur) | 0 hata |
| Hasar, hayalet testleri | 0 hata |
| Pit testi (10 pist, AI + klavye sürücüsü) | 0 hata |
| 24 araçlık yarış (10 pist; güneşli, yağmurlu, değişken) | 0 hata |
| Ağ testi (1 host + 2 istemci) | 3/3 geçti |

Bu son turda bulunup düzeltilenler:
- **Multiplayer'da istemciler yarışı bir tur erken "bitmiş" sayıyordu.** Artık bitişi yalnızca host ilan ediyor.
- Hayalet araçların altında düz camgöbeği bir levha çıkıyordu.
- Gece yarışları "Çok Düşük" ve "Düşük" ayarlarında neredeyse zifiri karanlıktı.

Bilinen küçük konular:
- Başsız (headless) testlerde motor `Parameter "m" is null` ve çıkışta kaynak sızıntısı uyarısı yazabiliyor.
  İlki V1'de de vardı; testleri etkilemiyor.
- Değişken havada bir pistte, yarış kapandığında 2 AI aracı hâlâ pitteydi (22/24 bitirdi). Takılmamışlardı:
  biri kutudan çıkıyordu, diğerinin servisine 1 saniye kalmıştı.
- Pit ekibi figürleri çok sade (kapsül gövde, küre baş).

## Yayınlamak için

`main` hazır. Onayladığında:

```
git tag v1.0.0 && git push origin v1.0.0
```

Bu, Windows ve Linux sürümlerini derleyip GitHub Releases'te yayınlar.
