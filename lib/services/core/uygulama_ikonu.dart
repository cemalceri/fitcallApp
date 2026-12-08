// lib/services/core/uygulama_ikonu.dart
//
// Özel günlerde telefonun ana ekranındaki uygulama ikonu (kullanıcı kararı,
// 2026-12-08; maket onaylı):
//   - 10 Kasım: siyah kurdeleli ikon.
//   - Doğum günü: hesaba bağlı ÜYELERDEN HERHANGİ BİRİNİN doğum günü (ör.
//     veli hesabında çocuğun). Kural popup'takiyle aynı: 1 Ocak kutlanmaz,
//     29 Şubat artık olmayan yılda 28 Şubat'ta.
//   - Milli bayramlar (23 Nisan, 19 Mayıs, 30 Ağustos, 29 Ekim): tek bayrak ikonu.
//   - Yılbaşı (31 Aralık, 1 Ocak).
// Aynı güne iki sebep düşerse öncelik bu sıradadır: 10 Kasım'da konfetili ikon
// gösterilmez; doğum günü kişiye özel ve yılda bir olduğu için bayramı geçer.
//
// İkonlar uygulamanın içinde (iOS alternatif ikon, Android activity-alias);
// yenisi sürüm ister. Tarihler kulüp saatiyle. Değişim yalnız uygulama
// açıkken tetiklenir: iOS her değişimde sistem uyarısı gösterir (kapatılamaz),
// Android ikonu uygulama arka plana geçince değiştirir. Kullanıcı o gün
// uygulamayı açmazsa ikon değişmez; gün bitince ilk açılışta normale döner.

import 'package:fitcall/common/tarih_util.dart';
import 'package:fitcall/models/4_auth/uye_kullanici_model.dart';
import 'package:fitcall/services/core/acilis_popup_service.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum UygulamaIkonu {
  normal(null),
  yilbasi('Yilbasi'),
  bayram('Bayram'),
  anma('Anma'),
  dogumGunu('DogumGunu');

  const UygulamaIkonu(this.yerelAd);

  /// Native taraftaki ad: iOS `AppIcon<ad>` ikon seti, Android `.Ikon<ad>`
  /// activity-alias'ı. Normal ikon için null.
  final String? yerelAd;
}

const Set<(int, int)> _milliBayramlar = {(4, 23), (5, 19), (8, 30), (10, 29)};

/// [bugun] (kulüp saati) için gösterilecek ikon. [dogumTarihleri] hesaba bağlı
/// üyelerin doğum tarihleri; null olanlar yok sayılır.
UygulamaIkonu bugununIkonu(
    DateTime bugun, Iterable<DateTime?> dogumTarihleri) {
  final gun = (bugun.month, bugun.day);
  if (gun == (11, 10)) return UygulamaIkonu.anma;
  if (dogumTarihleri.any((d) => d != null && dogumGunuMu(d, bugun))) {
    return UygulamaIkonu.dogumGunu;
  }
  if (_milliBayramlar.contains(gun)) return UygulamaIkonu.bayram;
  if (gun == (12, 31) || gun == (1, 1)) return UygulamaIkonu.yilbasi;
  return UygulamaIkonu.normal;
}

/// Hesaba bağlı üyelerin doğum tarihleri. Açık profil kaydı yalnız aynı
/// hesabınsa sayılır: oturum düşünce `uye_profil` silinmez, başka hesapla
/// girişte önceki hesabın üyesi sayılmasın. Liste boşsa (eski önbellek) açık
/// profil tek kaynaktır.
List<DateTime?> hesabinDogumTarihleri(
    List<KullaniciProfilModel> profiller, KullaniciProfilModel? aktif) {
  return [
    for (final p in profiller) p.uye?.dogumTarihi,
    if (aktif != null &&
        (profiller.isEmpty || profiller.any((p) => p.user.id == aktif.user.id)))
      aktif.uye?.dogumTarihi,
  ];
}

class UygulamaIkonuServisi {
  UygulamaIkonuServisi._();

  static const MethodChannel _kanal = MethodChannel('fitcall/uygulama_ikonu');
  static bool _calisiyor = false;
  static bool _tekrarIstendi = false;

  /// Native yanıt hiç gelmezse (iOS tamamlanma bildirimi) servis
  /// kilitlenmesin diye bekleme sınırı; sonraki çağrılar yine çalışır.
  @visibleForTesting
  static Duration yanitSuresi = const Duration(seconds: 15);

  /// Bugünün ikonunu hesaplayıp native tarafa bildirir. Native taraf ikon
  /// zaten oysa hiçbir şey yapmaz (iOS uyarısı her açılışta çıkmaz).
  /// Açılışta, uygulamaya dönüşte, girişte, profil listesi tazelenince ve
  /// çıkışta çağrılır. Biri sürerken gelen çağrı düşmez: süren çağrı eski
  /// listeyi okumuş olabilir, bitince bir kez daha hesaplanır. Hata fırlatmaz.
  static Future<void> guncelle() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    if (_calisiyor) {
      _tekrarIstendi = true;
      return;
    }
    _calisiyor = true;
    try {
      do {
        _tekrarIstendi = false;
        await _birKezGuncelle();
      } while (_tekrarIstendi);
    } finally {
      _calisiyor = false;
    }
  }

  static Future<void> _birKezGuncelle() async {
    try {
      final tarihler = hesabinDogumTarihleri(
        await StorageService.kullaniciProfilleriniGetir(),
        await StorageService.uyeProfilBilgileriniGetir(),
      );
      final ikon = bugununIkonu(simdiKulup(), tarihler);
      await _kanal
          .invokeMethod<bool>('ayarla', {'ad': ikon.yerelAd})
          .timeout(yanitSuresi);
    } catch (_) {
      // Desteklemeyen cihaz ya da geliştirme derlemesi (Android'de alias'lar
      // yalnız release'te): ikon olduğu gibi kalır.
    }
  }

  /// Android'de uygulamanın kendi etkinliğinden geçmeden açılan bir dış
  /// ekrandan (ör. `openAppSettings`, uygulama bağlamıyla açılıyor) hemen
  /// önce çağrılır. Native taraf o ekrandan dönülene kadar ikonu değiştirmez;
  /// değiştirseydi görev kapanır, kullanıcı geri dönünce ana ekrana düşerdi.
  static Future<void> disEkranAcilacak() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _kanal.invokeMethod<bool>('disEkran');
    } catch (_) {
      // Geliştirme derlemesinde de kanal var; hata yalnız eski sürümde.
    }
  }
}
