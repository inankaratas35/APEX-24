# APEX 24 V3.0 — Sabah Raporu

Sekiz görevin hepsi yapıldı ve test edildi. Bilmen gereken iki şey var:

1. **FPS, V2.2'ye göre yaklaşık %15 düşük.** Ayrıntı aşağıda. Akıcılık sorunu yok, ama "hiç kayıp yok" diyemem.
2. **Pit ekibi değişmedi.** İstekteki sarı araba + mavi forklift yerine projenin kendi özgün ikilisi
   (Şef Düdük + Cıvata) duruyor.

## Yapılanlar

| # | Görev | Kısaca |
|---|---|---|
| 1 | Akıllı anti-troll hayalet | Fren yapmadan bindiren araç hayalet olur, önündeki araç katı kalır. Kural: Akıllı / Yalnız yığılma / Kapalı |
| 2 | Pit tabelaları + BOX BOX | Tabelalar küçültüldü, tek BOX BOX tuşu (B / Y veya D-Pad →), telsiz kartı, pite kadar yol okları |
| 3 | Motor sesi | 48 kHz, 7 devir bandı, sıkıştırıcı + limiter |
| 4 | Gamepad | Tüm menüler ve yarış, ölü bölge / hassasiyet ayarı, titreşim |
| 5 | 12 bölgeli hasar | Parçalar çizilir, eğilir, kopar; pit hepsini onarır |
| 6 | Pistte enkaz | En fazla 18 fizikli parça, 45 sn sonra temizlenir, çok oyunculuda eşitlenir |
| 7 | Temas ve takla | Arabayı yakalaman gereken darbeler, ters dönme, 3 sn sonra kurtarma / Gerçekçi modda DNF, kızaran diskler, egzoz alevi, devir ışıklı direksiyon |
| 8 | Araç kişiselleştirme | 6 desen, 4 yüzey, renkler, numara, kısaltma, kask, 3 aero ayarı; kaydedilir ve herkese görünür |

Aero ayarlarının ölçülen etkisi (maks. hız / viraj): Dengeli 345 km/h, Yüksek Downforce 335 km/h
(viraj +%5), Düşük Sürtünme 360 km/h (viraj −%5).

## Testler

- 13 başsız test: hepsi 0 hata (temas, kişiselleştirme, enkaz, hasar, hayalet, pit, sürüş, viraj, giriş,
  10 pistte duman testi, yol okları, gamepad, ses).
- Ağ testi (1 sunucu + 2 istemci): geçti. İstemciler hasarı, lastiği, pit'i, hayaleti, onarımı ve
  diğerinin araç tasarımını gördü.
- `validate_project.py`: 0 hata.

## Ses ölçümleri

- `verify_audio.py`: 32 dosya, 0 hata; kırpılma ve döngü dikişi tıklaması yok.
- Motor dosyaları: RMS −12 dBFS, tepe −3,6 ile −5,9 dBFS. RMS hedef tavanı olan −9'un altında.
- Kaydedilen oyun karışımı: tepe −3,4 dBFS, kırpılan örnek 0. En ağır yük testinde limiter −1,5 dBFS'de tuttu.
- Kulakla dinleme testi yapılmadı; bu sayılar ölçümdür. Sesi bir kez kendin dinle.

## Görsel kontroller

Ekran görüntüleriyle bakıldı: pit tabelaları ve BOX BOX okları, pistte duran kanat ve burun parçası,
kızaran fren diskleri, ters dönmüş araç, sistemin kendisinin tetiklediği anti-troll hayalet, kişiselleştirme
paneli ve tüm desenler.

## FPS (24 araç, yoğun yağmur, 1600×900, ortalama / %1 düşük)

Aynı makinede arka arkaya ölçüldü (RTX 3070 Laptop, iki koşunun ortalaması):

| Preset | V2.2 | V3 | V3 + 18 parça enkaz |
|---|---|---|---|
| Potato | 302 / 123 | 252 / 98 | 234 / 85 |
| Medium | 258 / 109 | 221 / 90 | 186 / 76 |
| Ultra | 197 / 97 | 166 / 83 | 143 / 65 |
| Potato, Intel UHD | 115 / 66 | 105 / 57 | 106 / 58 |

- Kalan fark yeni özelliklerin işlemci yükü (tahminli hayalet, temas, enkaz, araç animasyonları).
- Bu dizüstünde koşudan koşuya ±%15 oynama oluyor.
- V2.2'nin eski rapordaki sayıları başka koşullarda alınmıştı, bu tabloyla karşılaştırma.

## Son kontrolde bulup düzelttiklerim

- **Kalkışta yığılma:** temas fiziği hafif yan temasta bile araçları havaya atıyordu. İlk 20 saniyede
  ortalama 4–5 araç hasar alıyordu (V2.2: 0,3). Şimdi 0,2. Buna bir test eklendi.
- **Uçan araçlar:** çok sert darbede araç 8–9 m yükselebiliyordu. Artık en fazla yaklaşık 2 m.
- **FPS kaybı:** ilk ölçümde V3 %40–50 yavaştı. Uzak araçların parçaları sahneden çıkarıldı, hasarsız
  araçlar iki parça olarak çiziliyor ve çarpışma tahmini hızlandırıldı.
- **İlk yarış takılması:** fren diski ve egzoz alevi shader'ları yükleme ekranında hazırlanıyor.

## Senin denemeni istediklerim

- Temas hissi: kaç km/h'lik yan darbenin aracı kaldıracağı bir zevk ayarı
  (`scripts/race/race.gd`, `INTERLOCK_SWIPE`, şu an 11 m/s).
- Gerçek bir gamepad ile oyun (testler sanal olaylarla yapıldı).
- İnternet üzerinden çok oyunculu (test tek makinede yapıldı). Herkes aynı sürümü kullanmalı: ağ paketi
  değiştiği için `VERSION` 0.3.0 yapıldı, eski sürümler artık bağlanamaz.

Sürüm etiketi (tag) oluşturulmadı.
