# Gece raporu — 0.6.0 (31 Aralık 2026)

Dal: `night` (`big-world` üstünden). `main`'e ve `big-world`'e birleştirilmedi, etiket atılmadı, yayınlanmadı.
GitHub'daki v0.5.0'a dokunulmadı.

## Denemek için

Windows sürümü (yalnız senin bilgisayarında, git'te değil):

{{BUILD}}

## Denemen gereken 5 şey

1. **Monte Azur'da tam gaz** dar virajlarda çite doğru git: artık yolun üstüne taşan bir şey olmamalı.
2. **Dikiz aynası**: yarışta arkandaki araçlar, gece ve yağmurda. Ayarlar'dan kapatıp açabilirsin.
3. **Kokpit kamerası** (C tuşu): direksiyonu sonuna kadar çevir, kollara ve ellere bak.
4. **Aynı pistte iki tur üst üste** daha hızlı sür: "YENİ TUR REKORU" yazısı ve yarış kurma ekranında rekorun.
5. **Yarışı bitir**: yeni podyum ve start ışıkları.

## Ne değişti

1. **Çitler ve bariyerler.** Çit artık bariyeri izleyen kesintisiz bir şerit; duvar kerbin üstüne gelmiyor,
   metre başına en çok 20 cm içeri kayıyor; daralmalar 110 m'ye yayıldı (en dar 10 m); görünen duvarla
   çarpılan duvar aynı yerde. Yeni `clearance_test` 10 pistte kurulan mesh'leri yola karşı tarıyor: 0 ihlal.
   Çit dışında DRS/fren tabelaları, pit burnu, kontrol direkleri, ışık direği, sponsor köprüsü, çim ve pit
   güvertesi de taşıyormuş, onlar da düzeltildi.
2. **Dikiz aynası.** Viraj uyarısı (ok + metre) tamamen kalktı, yerine gerçek zamanlı, ters görüntülü ayna.
3. **Hız göstergesi.** Yuvarlak kadran: vites, sabit haneli hız, devir yayı, gaz/fren yayları, ERS, DRS,
   pit sınırlayıcı.
4. **Pilot ve takım adları.** 24 pilot, 12 takım, sponsorlar, numaralar ve renkler baştan uyduruldu.
5. **Pilot modeli.** Skeleton3D + iki kemikli IK ile kollar, pişirilmiş kumaş kırışıklıkları, kemer/HANS,
   yeni kask ve eldivenler.
6. **Monte Azur binaları.** Yola yakın binalarda girintili pencere, pervaz, panjur, balkon, kapı, dükkân,
   tente ve 4 çatı tipi; gece pencerelerin üçte biri yanıyor. Uzaktakiler sade.
7. **Kendi seçtiklerim.**
   - Menü, garaj ve sonuç ekranındaki siyah boşluk yerine stüdyo duvarı.
   - Podyum: numaralı basamaklar, 2-1-3 sırası (eskiden ters taraftaydı), pist adı, konfeti.
   - Her pist için kuru/yağmur tur rekoru, kalıcı.
   - Start ışıkları: beş çift lambalı yayın paneli.

## Önce / sonra (`docs/night`)

| Konu | Önce | Sonra |
| --- | --- | --- |
| Menü | [once_menu](docs/night/once_menu.jpg) | [sonra_menu](docs/night/sonra_menu.jpg) |
| Podyum | [once_podyum](docs/night/once_podyum.jpg) | [sonra_podyum](docs/night/sonra_podyum.jpg) |
| Yarış ekranı (ayna, gösterge) | [once_yaris](docs/night/once_yaris.jpg) | [sonra_yaris](docs/night/sonra_yaris.jpg) |
| Monte Azur turu (binalar) | [once_monte](docs/night/once_monte.jpg) | [sonra_monte](docs/night/sonra_monte.jpg) |
| Pilot | [once_pilot](docs/night/once_pilot.jpg) | [sonra_pilot](docs/night/sonra_pilot.jpg) |
| Gece Monte Azur | | [sonra_gece](docs/night/sonra_gece.jpg) |
| Start ışıkları | | [sonra_start](docs/night/sonra_start.jpg) |

## FPS

{{FPS}}

## Testler

{{TESTS}}

## Geri alınanlar

Yarış çizgisini iri bloklar yerine ince çizgilere çevirmiştim; daha önce senin istediğin saydam blok
olduğu için (`ground_test` de bunu denetliyor) geri aldım. İncesini istersen tek commit'i geri getirmek yeter
(`87e7a56`).

Performans çalışmasında denenip bırakılanlar: cadde binalarında ayrıntının 130/100 m'ye
kadar tutulması (62 m'ye indi), aynanın 260 m görmesi (130 m), balkon parmaklıklarının sık aralığı.

## Bilinen eksikler

- Pit ekibi senin V2.2'de istediğin özgün robot ikilisi; lego görünümlü bir insan olmadığı için değiştirmedim.
- Ayrıntılı binalar yalnız Monte Azur'da. Diğer pistlerin yapıları eskisi gibi.
- Aynada çim, seyirci, çit teli, pilot kolları ve süspansiyon çizilmiyor (küçük aynada seçilmiyorlar).
- Gece gökyüzündeki yıldızlar yakından kare görünüyor; gece Monte Azur'da asfalt koyu.
- Hayalet (çarpışmasız) durumdaki araçlar, kendi aracın dahil, tamamen saydam mavi oluyor.
- Yapay zekânın geçiş/savunma davranışına ve seslere bu gece dokunmadım.
- Podyumda ayakta duran pilot yok, araçlar basamakta.
