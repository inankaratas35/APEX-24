# APEX 24 — Sabah Raporu

Günaydın. Oyun yazıldı, Godot 4.3 ile test edildi ve `main` dalı GitHub'a gönderildi (`inankaratas35/APEX-24`).
Henüz etiket (tag) atılmadı, yani release de yayınlanmadı.

## Oyunu başlatmak

Bilgisayarında Godot kurulu değildi. Testler için geçici klasöre taşınabilir bir Godot 4.3 indirdim; kalıcı kurulum yapmadım.

1. Godot 4.3 veya üstünü kur (standart sürüm, .NET değil): https://godotengine.org/download
2. Godot'ta **Import** ile `project.godot` dosyasını aç, **F5**'e bas.

Kontroller: W/S gaz-fren, A/D direksiyon, Space DRS, Shift ERS, C kamera, T zaman kulesi, R piste dön, Esc menü.

## GitHub'da release çıkarmak (2 komut)

```
git tag v1.0.0
git push origin v1.0.0
```

İş akışı Windows ve Linux sürümlerini derleyip GitHub Release olarak yayınlar. **Bu iş akışı henüz hiç çalışmadı**;
ilk etiketten sonra Actions sekmesini kontrol et.

## Neler var

- 12 parodi takım, 24 pilot, 3D Padok Garajı
- 10 pist (2,1–3,2 km), 5 hava seçeneği
- Kendi fizik motoru: süspansiyon, lastik modeli, DRS, ERS, hava koridoru, ıslak zemin
- 24 araçlık yapay zeka, 3 zorluk seviyesi
- Takip / T-Cam / kokpit kameraları, yayın tarzı HUD, mini harita, sentezlenmiş ses
- 24 kişilik çok oyunculu lobi, AI tamamlama, Playit.gg yardım penceresi
- Türkçe ve İngilizce, dört grafik seviyesi, güncelleme denetleyicisi

## Doğrulama sonuçları

| Test | Sonuç |
|---|---|
| `tools/validate_project.py` | 0 hata (res:// yolları, GDScript, shader, 12/24/10, release.yml) |
| 10 pist × 24 AI araç, 1 tur | Her pistte 24/24 bitirdi, pist geometrisi sorunsuz |
| Gerçek tuş girdileriyle sürüş (kuru + yağmur) | Geçti |
| Ağ testi: 1 host + 2 istemci (aynı bilgisayar) | Geçti |
| Ekran görüntüsü kontrolü (RTX 3070 Laptop) | Yağmur, güneş, gün batımı, gece ve menüler |
| Export paketi | Oluştu ve pencerede hatasız açıldı |

Headless araçlarda `apex_wetness` shader mesajı ve `Parameter "m" is null` satırları görünebilir. Pencereli çalışmada çıkmıyor.

## Performans (1600×900, yağmurda 24 araç)

| Ayar | Kare süresi | Yaklaşık FPS |
|---|---|---|
| Düşük | 11,0 ms | 90 |
| Orta | 15,5 ms | 64 |
| Yüksek (varsayılan) | 18,4 ms | 54 |
| Ultra | 36,1 ms | 28 |

**Sabit 60 FPS istiyorsan Orta'yı seç.** Yüksek ayarda 60'ın biraz altında kalıyor; daha büyük çözünürlükte fark artar.

## Senin denemen gerekenler

- **Sürüş hissi ve ses:** Oyunu bir insan oynamadı ve sesi kimse dinlemedi. Testler yalnızca çalıştığını gösteriyor.
- **İnternet üzerinden oyun:** Gerçek gecikmeyle ve farklı bilgisayarlarla denenmedi.
- **Gamepad:** Tuş atamaları var, fiziksel bir kolla denenmedi.

## İstediğinden farklı olanlar

- Süspansiyon ışınları Godot fizik motoru yerine pist eğrisine karşı matematiksel olarak hesaplanıyor.
- Godot 4'te yönlü ışık için hazır "contact shadow" yok; araçların altında yumuşak bir gölge lekesi ve SSAO kullandım.
- Pit şeridi yalnızca görsel; pit stop mekaniği yok.
- Yüksek ayarda SDFGI düşük kalitede; SSIL ve ağaç gölgeleri yalnızca Ultra'da.
- Ağaç sayısı çalı ve kaya gibi bitki örtüsünü de içeriyor (Yüksek'te yaklaşık 22.000).
- "Adresi Kopyala" yerel ağ adresini kopyalar. Playit kullanırken adresi Playit panelinden kopyala.
- Blender kurulu olmadığı için `tools/generate_f1_car.py` çalıştırılmadı (yalnızca sözdizimi kontrol edildi). Oyun bu dosyaya ihtiyaç duymuyor.
- Motor testleri Faz 3 ve 5 sonrasında değil, Faz 6'dan sonra çalıştırıldı. Ara faz commit'leri tek başına çalışmayabilir; güncel `main` test edilmiş olandır.

## Yayınlamadan önce bir uyarı

Takım ve pilot adları gerçek kişi ve markalara çok benziyor, numaralar da çoğunlukla aynı. Parodi olmaları bunu
"telif açısından güvenli" yapmaz: herkese açık bir release, marka veya kişilik hakkı şikâyetiyle kaldırılabilir.
Riski azaltmak istersen adlar tek dosyadan değişir: `data/roster_data.gd`.
