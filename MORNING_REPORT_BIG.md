# APEX 24 — 0.5.0 raporu (30 Aralık 2026)

İndirme: https://github.com/inankaratas35/APEX-24/releases/tag/v0.5.0 (`big-world` dalından). `main`'e birleştirilmedi.

## Ne bitti

- **Hatalar:** gamepad yön tuşları yarış menüsü oldu, piste dönmek için tuş 1,5 sn basılı tutuluyor; pit yolu ayrı, virajda yanlışlıkla pite girilmiyor; Radmin VPN adresi öne alındı; "Tam Hayalet (Temas Yok)" eklendi.
- **Pistler:** 10 pist gerçek uzunlukta, gerçek tur sayısı ve hedef tur süreleriyle. Süre tablosu `PROGRESS_BIG.md` içinde.
- **Araç:** parça parça yeniden yapıldı, 12 takımın burun, yan bölme ve kanat ucu farklı.
- **Kurallar:** bayraklar, sanal ve gerçek Safety Car, pist sınırı ve cezalar.
- **Çevre:** Monte Azur liman şehri ve ışıklı tünel; diğer 9 pistte bölgeye özgü ufuk ve yapılar.
- **Görüntüler:** `docs/big`.

## Son anda bulup düzelttiklerim

- Kazanan bitirdikten 45 sn sonra yarış kapanıyordu; uzun pistlerde geride kalan çizgiyi geçemiyordu. Artık bir buçuk tur bekliyor.
- Mavi bayrakta yapay zekâ, kendisini bindiren aracın üstüne kırıyordu. Tam yarışta araç başı pit 2,8-4,1'den 1,6-1,8'e indi.

## Test durumu

- 31 test ve proje doğrulaması geçti.
- 1 host + 2 istemci: normal ve Tam Hayalet modunda 24/24 araç bitirdi; Tam Hayalet'te temas 0.
- 71 turluk tam yarış 4 kez sorunsuz bitti.
- 10 pistin hepsinde 24 araçlı yarış testi geçti (tam mesafe yalnız bir pistte).

## Eksik ya da sınırlı

- **FPS tablosu ölçülmedi** (isteğin üzerine). Önceki dağınık ölçümlerde Monte Azur'da Orta 60-121, Yüksek 54-98, Ultra 47-90 FPS görüldü; Orta için 90 hedefi garanti değil.
- 24 ayrı garaj yok; 12 takım garajı var, ikinci araç arkada bekliyor.
- Mavi bayrak: 40 zorlayıcı bindirme denemesinin 3'ünde hâlâ temas oluyor, 23'ünde 25 sn içinde geçiliyor. Baştaki hedefim 0 temas ve %80 geçişti.
- "Basit" kurallarda ceza yok. Hatalı start: 5 ışık yanarken gaza yeni basmak. Safety Car sonrası lider çizgiyi geçince herkes için geçiş serbest.
- İndirilen Windows paketi yalnız görüntüsüz açılışla denendi. İnternet üzerinden gerçek bilgisayarlarla çok oyunculu denenmedi.

## Senin denemen gerekenler

1. Arkadaşlarınla bağlanma (Radmin VPN ya da playit.gg) ve bir yarışı herkesin bitirmesi.
2. Gamepad: yarış menüsü ve basılı tutarak piste dönme.
3. Pite giriş ve son virajda geniş çıkınca pite alınmaman.
4. Safety Car ve sarı bayrak anları; tur bindirme sırasında yapay zekânın davranışı.
5. Yeni araç (garaj ve T-cam).
6. Monte Azur: tünel, liman ve takılma olup olmadığı.
