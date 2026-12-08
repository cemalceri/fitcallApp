// lib/services/core/aktif_isletme.dart

import 'package:fitcall/models/4_auth/uye_kullanici_model.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:flutter/foundation.dart';

/// Açık profilin işletmesi: sol menü başlığında logo ve ad.
@immutable
class IsletmeMarkasi {
  final String? ad;

  /// Sunucu kökünden yol (`/static/images/...`); tam adres
  /// `isletmeLogoAdresi` ile kurulur.
  final String? logo;

  const IsletmeMarkasi({this.ad, this.logo});

  @override
  bool operator ==(Object other) =>
      other is IsletmeMarkasi && other.ad == ad && other.logo == logo;

  @override
  int get hashCode => Object.hash(ad, logo);
}

/// Açık profilin işletme markası. Girişte, profil listesi tazelenince ve
/// açılışta yeniden kurulur; çıkışta boşalır.
class AktifIsletme {
  AktifIsletme._();

  static final ValueNotifier<IsletmeMarkasi?> bilgi = ValueNotifier(null);

  /// Açık profil kaydı, logo alanı eklenmeden önce yazılmış olabilir (token
  /// geçerliyken profil yeniden kaydedilmiyor). Eksik alan, aynı profilin ya
  /// da aynı işletmenin listedeki kaydından tamamlanır; liste her girişte
  /// sunucudan tazelenir.
  static IsletmeMarkasi? coz(
      KullaniciProfilModel? aktif, List<KullaniciProfilModel> liste) {
    if (aktif == null) return null;
    final ayni = liste.where((p) =>
        p.id == aktif.id ||
        (aktif.isletmeId != null && p.isletmeId == aktif.isletmeId));

    String? ilkDolu(Iterable<String?> adaylar) {
      for (final a in adaylar) {
        if (a != null && a.trim().isNotEmpty) return a.trim();
      }
      return null;
    }

    final ad = ilkDolu([aktif.isletmeAdi, ...ayni.map((p) => p.isletmeAdi)]);
    final logo =
        ilkDolu([aktif.isletmeLogo, ...ayni.map((p) => p.isletmeLogo)]);
    if (ad == null && logo == null) return null;
    return IsletmeMarkasi(ad: ad, logo: logo);
  }

  static Future<void> yukle() async {
    try {
      bilgi.value = coz(
        await StorageService.uyeProfilBilgileriniGetir(),
        await StorageService.kullaniciProfilleriniGetir(),
      );
    } catch (_) {
      // Okunamazsa menü bugünkü raket simgesiyle açılır.
    }
  }

  static void temizle() => bilgi.value = null;
}
