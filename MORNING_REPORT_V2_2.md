# APEX 24 – V2.2 Raporu (direksiyon, yol gösterimi, pit)

## Kısaca

Beş maddenin hepsi yapıldı. Otomatik testler Godot 4.3 ile çalıştırıldı ve 0 hata verdi. Oyunu elle
sürmedim: direksiyonun "hissi" ve sesler senin denemeni bekliyor.

## Bilmen gereken değişiklik: pit ekibi

Luigi ve Guido Disney/Pixar karakterleri, o yüzden kopyalamadım. Sarı mini araba + mavi forklift de
onları çağrıştırdığı için isim, renk ve şekil olarak özgün bir ikili yaptım:

- **Şef Düdük:** mor, kutu gövdeli üç tekerlekli mini araç. LED ekran yüzü ve megafonu var. Yaklaşırken
  karşılar, çıkışta zıplayarak uğurlar.
- **Cıvata:** turuncu, paletli, tek mercek gözlü robot. İki koluyla seçtiğin hamurda lastik taşır, dört
  tekeri kıvılcım ve tabanca sesiyle sırayla değiştirir.

İtalyan bayrağı şeridi de yok.

## 1. Direksiyon

Kök neden: yüksek hızda ön teker yalnızca 1,6–1,8° dönüyordu, klavye dokunuşu bunu yarıya indiriyordu
ve tuş girişi yavaş yükseliyordu.

| Hız | Dönüş yarıçapı (önce) | Dönüş yarıçapı (şimdi) |
|---|---|---|
| 50 km/h | 13 m | 11 m |
| 100 km/h | 34 m | 36 m |
| 150 km/h | 70 m | 67 m |
| 200 km/h | 114 m | 96 m |
| 250 km/h | 178 m | 118 m |
| 300 km/h | 202 m | 134 m |

Asıl fark dönüşe girişte: tuşa bastıktan sonra araç artık 0,08–0,12 saniyede tepki veriyor. Düşük
hızlarda yarıçap zaten dardı, orada değişen tepki süresi.

- Ayarlar > Sürüş'e **Direksiyon Hassasiyeti** (0,5–1,5) eklendi. Hâlâ ağır gelirse yükselt.
- Lastik tutuşu biraz arttı, araç daha kolay döner hale getirildi. Yapay zekâ kendi eski direksiyon
  sınırını kullanıyor.
- **Bir test sınırını gevşettim:** 300 km/h'de tek tuş dokunuşunda izin verilen en yüksek dönüş hızı
  0,42 → 0,80 rad/s, yön değişimi 0,14 → 0,17 rad. Keskin direksiyonun doğal sonucu; araç tuş bırakılınca
  duruyor ve bariyere değmiyor. Uzun düzlükte fazla hassas gelirse hassasiyeti düşür.

## 2. Yarış çizgisi

10 pistte yolda oklar: yeşil gaz, sarı ayağını çek, kırmızı fren. Hızlı gelirsen kırmızı daha erken
başlar. Ayarlar: Tam / Sadece Virajlar / Kapalı.

## 3. Viraj tabelaları

Virajlar pist verisinden otomatik bulunuyor. Her virajın dışında ok panoları (orta: sarı-siyah, keskin:
kırmızı-beyaz), sert frenli virajlarda 150/100/50 m tabelaları ve ekranda mesafeli dönüş oku var
(Ayarlar'dan kapatılabilir).

## 4. Pit girişi

Büyük ışıklı **PIT STOP** kemeri ve hareketli oklar, 200 m / 100 m tabelaları, yola boyalı yazı ve
oklar, daha geniş giriş alanı, kutunun üstünde ışık sütunu ve "BURADA DUR", mini haritada pit yolu.

## Önceki istekler

- **Başlangıç lastiği:** yarış kurulumu ve lobide seçiliyor.
- **Hayalet modu:** açık/kapalı seçilebiliyor. Yalnızca 3+ araçlık yığılmada devreye giriyor, yarış
  başında kapalı. Tek duran veya spin atan araç artık hayalet olmuyor. Pitten çıkan araç, etrafı
  boşalana kadar kimseye çarpmıyor (hayalet modundan bağımsız).

## Doğrulama

| Test | Sonuç |
|---|---|
| Proje doğrulayıcı | 0 hata |
| Viraj testi (klavye ve gamepad, Schwarzwald + Monte Azur firkete ve S) | 0 hata |
| Sürüş, giriş, hasar, pit (10 pist), hayalet testleri | 0 hata |
| Yol gösterimi ve pit ekibi testi (10 pist) | 0 hata |
| Duman testi (10 pist, 24 yapay zekâ) | 0 hata, hepsi yarışı bitirdi |
| Ağ testi (ev sahibi + 2 misafir) | 3/3 PASS |

Kare hızı (24 araç, sağanak, 1600x900, RTX 3070 Laptop; ortalama / en düşük %1):

| Ayar | V2 | V2.2 |
|---|---|---|
| Potato | 176–220 / 68–84 | 206 / 83 |
| Medium | 101–111 / 51–65 | 106 / 52 |
| Ultra | 52–55 / 27–38 | 53 / 35 |

Ekran görüntülerine baktığımda üç sorun çıktı ve düzelttim: soluk yarış çizgisi, ok gibi görünmeyen
kemer okları, küçük pit tabelaları.

## Doğrulanmayanlar

- Elle sürüş hissi ve yeni ekip sesleri.
- Intel ekran kartında kare hızı bu turda yeniden ölçülmedi.
- Görsel kontrol Schwarzwald (güneşli, yağmurlu) ve Al Sahra'da yapıldı. Diğer pistlerde tabelalar
  yalnızca konum testiyle doğrulandı.
- Sürüm etiketi oluşturulmadı.
