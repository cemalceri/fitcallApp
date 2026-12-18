# Sürüm Notları

Mağaza "Yenilikler" metni ve teknik özet; yeni sürüm en üste eklenir. Yalnız son iki sürüm burada
tutulur, öncekiler git geçmişinde ve `C:\Django\tenis\history.md`'de.

**Yalnızca tr-TR yazılır.** Mağazaya bir en-US yerelleştirmesi girildiği anda Apple o dil için ekran
görüntüsü, açıklama ve gizlilik metni de istiyor.

## Sürüm notu popup'ı — her sürümde yapılacaklar

3.12.0'dan itibaren sürüm notları mağaza vitrininde kalmıyor: yeni sürümü kuran
kullanıcı ilk açılışta **kendi profiline** ait yenilikleri açılır liste olarak
görüyor (tam ekran popup; kalıcı erişim Ayarlar › "Neler yeni").

İçeriğin tek doğruluk kaynağı **backend deposundaki `surum_notlari.json`**
(`C:\Django\tenis`). Mağaza metni (`release_notes.json`) ve bu dosyanın
"Mağaza metni" bloğu hâlâ elle yazılıyor; popup bunlardan bağımsızdır.

1. `surum_notlari.json`'a yeni sürüm bloğunu yaz: `surum`, `yayin_tarihi`,
   `rol_basliklari` ve `maddeler`. Her madde `roller` listesiyle hangi
   profilleri ilgilendirdiğini söyler (ortak madde bir kez yazılır, yükleyici
   her role çoğaltır).
2. Madde yazarken üç soru: kullanıcı ekranda bir **fark** görecek mi; "hangi
   menüden" cümlesini (`yol`) yazabiliyor muyum; bu rol o ekrana **girebiliyor**
   mu? Bir rol için madde yoksa o rolü **hiç yazma** — "çeşitli iyileştirmeler"
   dolgusu yerine o profil popup görmez.
3. Sınırlar: başlık ≤ 42, açıklama ≤ 180 karakter (yükleyici aşarsa hata
   verir), rol başına en çok 4 madde popup'ta görünür — fazlası "Tümünü gör"
   ile arşiv sayfasına düşer.
4. `python manage.py surum_notlari_yukle` (dry-run) ile doğrula. Heroku
   `release` fazı `--uygula` ile kendisi koşuyor, elle yüklemek gerekmez.
5. Backend'i deploy et (sıra değişmedi: **önce backend**). Notlar
   `yayinda_mi=False` gelir, yani henüz kimseye çıkmaz.
6. `pubspec.yaml` sürümünü bump'la, `release_notes.json`'ı yeniden yaz, tag'i
   pushla, Codemagic'i bekle.
7. **Mağazada canlı görülünce** Django admin › Sürüm Notları'ndan
   `yayinda_mi`'yı aç ve kendi hesabında bir açılış dene. Popup yalnız
   istemcinin kurduğu sürümle birebir eşleşen notu gösterdiği için, aşamalı
   yayında güncellemeyen kullanıcı hiçbir şey görmez.
8. Benimseme: Django admin › Sürüm Notu Görülmeleri — `kaynak` ve
   `acilan_maddeler`. En az bir madde açan / gören oranı **%25'in altındaysa**
   popup işe yaramıyor demektir; kararı tek sürüme değil birkaç sürüme bakarak
   ver.

## 3.17.1 — 2026-12-18

### Mağaza metni (tr-TR)

`release_notes.json`'da `tr` ve `tr-TR` girdileri aynı (163 karakter); yalnız üye maddeleri.

- Etkinlik süresince turnike girişi yalnız biletle yapılıyorsa uygulamadaki QR düğmesi pasif görünür, dokununca bilgi verir.
- Hata düzeltmeleri ve iyileştirmeler.

### "Neler yeni?" popup'ı

Bu sürüm için blok yok: fark yalnız etkinlik süresince görünüyor, popup çıkmaz.

### Yayın sırası (bu sürüme özel)

1. Backend zaten canlı (Heroku v370, `getirUyeQrDurumu` ve ücretli etkinlik kuralları).
2. Tag `v3.17.1` → doğrudan üretim. **25.12 Neon Tennis Party'den önce mağazada olmalı.**

### Teknik

- **Etkinlikte üye QR kapanışı.** Normal girişi kapalı aktif etkinlik süresince üyenin alt bardaki QR
  düğmesi pasif (`KabukAltBar.merkezPasif`), dokununca sunucunun mesajı (`getirUyeQrDurumu`; açılışta ve
  uygulamaya dönüşte sorulur, `uye_kabuk.dart`). Asıl kapatma sunucuda (turnike), eski sürümler de reddedilir.
- **Ücretli etkinlik sayfası.** Sunucu `EVENT_UCRETLI` derse Etkinlik/Davet sayfası `EventUcretliGorunum`
  gösterir (bilet kayıt formundan satılır, SMS ve e-postayla gelir); davet düğmesi yok.

## 3.17.0 — 2026-12-08

### Mağaza metni (tr-TR)

`release_notes.json`'da `tr` ve `tr-TR` girdileri aynı (263 karakter); yalnız üye maddeleri.

- Özel günlerde uygulama simgesi değişir: milli bayramlarda bayrak, 10 Kasım'da siyah kurdele, yılbaşında ve hesabınızdaki üyelerden birinin doğum gününde özel simge.
- Profil seçiminde ve menüde işletmenizin logosu görünür.
- Hata düzeltmeleri ve iyileştirmeler.

### "Neler yeni?" popup'ı

Backend `surum_notlari.json`'da 3.17.0 bloğu: dört role aynı iki madde (özel gün simgesi, menüde işletme
logosu). Yeni ikon yok (`auto_awesome_rounded`, `menu_rounded`).

### Yayın sırası (bu sürüme özel)

1. Backend push + deploy (önce backend): yalnız `surum_notlari.json` + history; `isletme_logo` alanı zaten
   canlı.
2. Tag `v3.17.0` → doğrudan üretim.
3. Mağazada canlı görülünce admin'den 3.17.0 sürüm notunun `yayinda`'sını aç (konfig kullanıcıda).
4. iOS: ilk Codemagic derlemesi alternatif ikon ayarını ve Swift kanalını doğrular; telefonda tarihi
   değiştirip ikonu ve sistem uyarısını dene.

### Teknik

- **İşletme logosu.** Profil listesi `isletme_logo` taşır (backend `b20ba84`); `IsletmeLogosu`
  (`CachedNetworkImage`, yüklenemezse eski simge) profil seçiminde ve sol menü başlığında. Menü alt başlığı
  işletme adı (`AktifIsletme`). Ana sayfa değişmedi.
- **Özel gün uygulama ikonu.** `uygulama_ikonu.dart`: 10 Kasım > hesaba bağlı herhangi bir üyenin doğum
  günü > milli bayram > yılbaşı. iOS alternatif ikon setleri + `AppDelegate` kanalı (her değişimde sistem
  uyarısı). Android `activity-alias` (yalnız release); aktivite `AnaAktivite` oldu, varsayılan alias eski
  `.MainActivity` adını korur. Geçiş kullanıcı gerçekten çıkınca: uygulamanın açtığı ekranlar ve ekran
  kapanması beklenir, ekrandaki bildirimler `AnaAktivite`'ye bağlanıp yeniden yayınlanır. Ayrıntı
  MIMARI.md "Business branding".
- **Profil değiştirme.** Token alınamazsa açık profil kaydı (`uye_profil`, `gruplar`…) eskisine döner.
- **iOS dili.** `CFBundleLocalizations` = tr, geliştirme bölgesi tr (App Store "Dil" alanı).
