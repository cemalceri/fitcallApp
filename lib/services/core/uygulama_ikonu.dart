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

class UygulamaIkonuServisi {
  UygulamaIkonuServisi._();

  static const MethodChannel _kanal = MethodChannel('fitcall/uygulama_ikonu');
  static bool _calisiyor = false;

  /// Bugünün ikonunu hesaplayıp native tarafa bildirir. Native taraf ikon
  /// zaten oysa hiçbir şey yapmaz (iOS uyarısı her açılışta çıkmaz).
  /// Açılışta, uygulamaya dönüşte, profil listesi tazelenince ve çıkışta
  /// çağrılır. Hata fırlatmaz.
  static Future<void> guncelle() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    if (_calisiyor) return;
    _calisiyor = true;
    try {
      final profiller = await StorageService.kullaniciProfilleriniGetir();
      final aktif = await StorageService.uyeProfilBilgileriniGetir();
      final tarihler = [
        for (final p in profiller) p.uye?.dogumTarihi,
        aktif?.uye?.dogumTarihi,
      ];
      final ikon = bugununIkonu(simdiKulup(), tarihler);
      await _kanal.invokeMethod<bool>('ayarla', {'ad': ikon.yerelAd});
    } catch (_) {
      // Desteklemeyen cihaz ya da geliştirme derlemesi (Android'de alias'lar
      // yalnız release'te): ikon olduğu gibi kalır.
    } finally {
      _calisiyor = false;
    }
  }
}
