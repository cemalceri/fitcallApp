// Özel gün ikonu: hangi gün hangi ikon (bkz. lib/services/core/uygulama_ikonu.dart)
// ve Dart'taki adların iOS ikon setleri / Android alias'larıyla tutarlılığı.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fitcall/models/4_auth/uye_kullanici_model.dart';
import 'package:fitcall/services/core/uygulama_ikonu.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// [hesap] kullanıcı (giriş hesabı) kimliği; aynı hesabın profilleri aynı
/// değeri taşır.
KullaniciProfilModel _profil(int id, {required int hesap, String? dogum}) =>
    KullaniciProfilModel.fromJson({
      'id': id,
      'user': {
        'id': hesap,
        'password': '',
        'is_superuser': false,
        'username': 'hesap$hesap',
        'first_name': 'Ayşe',
        'last_name': 'Yılmaz',
        'email': 'a@b.c',
        'is_staff': false,
        'is_active': true,
        'date_joined': '2026-01-01T00:00:00+03:00',
        'groups': <int>[],
        'user_permissions': <dynamic>[],
      },
      'rol': 'uye',
      'uye': {
        'id': id,
        'adi': 'Üye',
        'soyadi': '$id',
        if (dogum != null) 'dogum_tarihi': dogum,
      },
      'antrenor': null,
      'ana_hesap_mi': true,
    });

void main() {
  group('bugununIkonu', () {
    UygulamaIkonu ikon(int ay, int gun, [List<DateTime?> dogum = const []]) =>
        bugununIkonu(DateTime(2027, ay, gun, 10), dogum);

    test('sıradan gün normal', () {
      expect(ikon(3, 14), UygulamaIkonu.normal);
      expect(ikon(12, 30), UygulamaIkonu.normal);
    });

    test('milli bayramlar tek bayrak ikonu', () {
      for (final (ay, gun) in [(4, 23), (5, 19), (8, 30), (10, 29)]) {
        expect(ikon(ay, gun), UygulamaIkonu.bayram, reason: '$gun.$ay');
      }
    });

    test('yılbaşı 31 Aralık ve 1 Ocak', () {
      expect(ikon(12, 31), UygulamaIkonu.yilbasi);
      expect(ikon(1, 1), UygulamaIkonu.yilbasi);
      expect(ikon(1, 2), UygulamaIkonu.normal);
    });

    test('10 Kasım siyah kurdele', () {
      expect(ikon(11, 10), UygulamaIkonu.anma);
    });

    test('hesaba bağlı üyelerden herhangi birinin doğum günü', () {
      final dogumlar = [
        DateTime(1985, 2, 3), // veli
        null, // doğum tarihi girilmemiş üye
        DateTime(2015, 6, 9), // çocuk
      ];
      expect(ikon(6, 9, dogumlar), UygulamaIkonu.dogumGunu);
      expect(ikon(2, 3, dogumlar), UygulamaIkonu.dogumGunu);
      expect(ikon(6, 10, dogumlar), UygulamaIkonu.normal);
    });

    test('doğum günü bayram ve yılbaşını geçer, 10 Kasım\'ı geçmez', () {
      expect(ikon(10, 29, [DateTime(2010, 10, 29)]), UygulamaIkonu.dogumGunu);
      expect(ikon(12, 31, [DateTime(2010, 12, 31)]), UygulamaIkonu.dogumGunu);
      expect(ikon(11, 10, [DateTime(2010, 11, 10)]), UygulamaIkonu.anma);
    });

    test('1 Ocak doğum tarihi kutlanmaz (yer tutucu tarih)', () {
      expect(ikon(1, 1, [DateTime(2000, 1, 1)]), UygulamaIkonu.yilbasi);
    });

    test('29 Şubat doğumlu artık olmayan yılda 28 Şubat\'ta', () {
      expect(ikon(2, 28, [DateTime(2004, 2, 29)]), UygulamaIkonu.dogumGunu);
      expect(bugununIkonu(DateTime(2028, 2, 28), [DateTime(2004, 2, 29)]),
          UygulamaIkonu.normal);
      expect(bugununIkonu(DateTime(2028, 2, 29), [DateTime(2004, 2, 29)]),
          UygulamaIkonu.dogumGunu);
    });
  });

  group('hesabinDogumTarihleri', () {
    test('listedeki bütün üyeler; aynı hesabın açık profili de', () {
      final veli = _profil(1, hesap: 7, dogum: '1985-02-03');
      final cocuk = _profil(2, hesap: 7, dogum: '2015-06-09');
      expect(hesabinDogumTarihleri([veli, cocuk], veli),
          [DateTime(1985, 2, 3), DateTime(2015, 6, 9), DateTime(1985, 2, 3)]);
    });

    test('başka hesaptan kalan açık profil sayılmaz', () {
      // Oturum düştü (uye_profil silinmez), başka hesapla girildi.
      final eskiHesap = _profil(9, hesap: 3, dogum: '2010-12-08');
      final yeni = _profil(1, hesap: 7, dogum: '1985-02-03');
      expect(hesabinDogumTarihleri([yeni], eskiHesap), [DateTime(1985, 2, 3)]);
    });

    test('liste yoksa (eski önbellek) açık profil tek kaynak', () {
      final aktif = _profil(1, hesap: 7, dogum: '1985-02-03');
      expect(hesabinDogumTarihleri(const [], aktif), [DateTime(1985, 2, 3)]);
      expect(hesabinDogumTarihleri(const [], null), isEmpty);
    });
  });

  group('UygulamaIkonuServisi.guncelle', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const kanal = MethodChannel('fitcall/uygulama_ikonu');
    final mesajci =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => mesajci.setMockMethodCallHandler(kanal, null));

    test('süren çağrı sırasında gelen istek düşmez, bir kez daha hesaplanır',
        () async {
      FlutterSecureStorage.setMockInitialValues({});
      final cagrilar = <Object?>[];
      final ilkBitsin = Completer<void>();
      mesajci.setMockMethodCallHandler(kanal, (cagri) async {
        cagrilar.add(cagri.arguments);
        if (cagrilar.length == 1) await ilkBitsin.future;
        return true;
      });

      final ilk = UygulamaIkonuServisi.guncelle();
      await pumpEventQueue();
      expect(cagrilar, hasLength(1));

      // İlk çağrı native yanıtı beklerken liste tazelendi (iki istek: tek
      // tekrar yeter).
      unawaited(UygulamaIkonuServisi.guncelle());
      unawaited(UygulamaIkonuServisi.guncelle());
      ilkBitsin.complete();
      await ilk;
      expect(cagrilar, hasLength(2));

      // Sonraki bağımsız çağrı yine çalışır (bayrak takılı kalmaz).
      await UygulamaIkonuServisi.guncelle();
      expect(cagrilar, hasLength(3));
    });

    test('native yanıt hiç gelmezse servis kilitlenmez', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final onceki = UygulamaIkonuServisi.yanitSuresi;
      UygulamaIkonuServisi.yanitSuresi = const Duration(milliseconds: 50);
      addTearDown(() => UygulamaIkonuServisi.yanitSuresi = onceki);
      var sayi = 0;
      mesajci.setMockMethodCallHandler(kanal, (cagri) {
        sayi++;
        // İlk çağrıya hiç yanıt gelmez (iOS tamamlanma bildirimi gelmedi).
        return sayi == 1 ? Completer<Object?>().future : Future.value(true);
      });

      await UygulamaIkonuServisi.guncelle();
      await UygulamaIkonuServisi.guncelle();
      expect(sayi, 2);
    });

    test('dış ekran bildirimi Android kanalına gider', () async {
      final cagrilar = <String>[];
      mesajci.setMockMethodCallHandler(kanal, (cagri) async {
        cagrilar.add(cagri.method);
        return true;
      });
      await UygulamaIkonuServisi.disEkranAcilacak();
      expect(cagrilar, ['disEkran']);
    });
  });

  group('native ikonlarla tutarlılık', () {
    final ozel = UygulamaIkonu.values.where((i) => i.yerelAd != null).toList();
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final aktivite = File(
            'android/app/src/main/kotlin/com/example/fitcall/AnaAktivite.kt')
        .readAsStringSync();
    final pbxproj =
        File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();

    test('normal ikonun yerel adı yok, özel ikonların adları tekil', () {
      expect(UygulamaIkonu.normal.yerelAd, isNull);
      expect(ozel.map((i) => i.yerelAd).toSet().length, ozel.length);
    });

    test('Android kanalı Dart\'ın çağırdığı yöntemleri karşılar', () {
      expect(aktivite, contains('"ayarla" ->'));
      expect(aktivite, contains('"disEkran" ->'));
    });

    test('openAppSettings çağrılarından önce dış ekran bildirilir', () {
      // Uygulama bağlamıyla açılan Ayarlar etkinliğin startActivity'sine
      // uğramaz; bildirilmezse ikon değişip görev kapanır.
      final dosyalar = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      for (final f in dosyalar) {
        final satirlar = f.readAsLinesSync();
        for (var i = 0; i < satirlar.length; i++) {
          if (!satirlar[i].contains('openAppSettings()')) continue;
          final onceki = satirlar.sublist(i < 3 ? 0 : i - 3, i).join('\n');
          expect(onceki, contains('disEkranAcilacak()'),
              reason: '${f.path}:${i + 1}');
        }
      }
    });

    for (final ikon in ozel) {
      final ad = ikon.yerelAd!;

      test('$ad: iOS ikon seti var ve derlemeye tanıtılmış', () {
        final klasor = 'ios/Runner/Assets.xcassets/AppIcon$ad.appiconset';
        final contents = jsonDecode(
            File('$klasor/Contents.json').readAsStringSync()) as Map;
        final dosya = (contents['images'] as List).first['filename'] as String;
        expect(File('$klasor/$dosya').existsSync(), isTrue);
        final satir = RegExp(r'ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = "([^"]*)"')
            .allMatches(pbxproj)
            .toList();
        // Debug, Release, Profile
        expect(satir, hasLength(3));
        for (final m in satir) {
          expect(m.group(1)!.split(' '), contains('AppIcon$ad'));
        }
      });

      test('$ad: Android alias\'ı, ikonu ve native eşlemesi var', () {
        expect(manifest, contains('android:name=".Ikon$ad"'));
        expect(aktivite, contains('"$ad" to ("Ikon$ad" to false)'));
        final ikonAdi = RegExp('android:name="\\.Ikon$ad"[^>]*android:icon="@mipmap/([a-z_]+)"')
            .firstMatch(manifest)
            ?.group(1);
        expect(ikonAdi, isNotNull);
        for (final yogunluk in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
          expect(
              File('android/app/src/main/res/mipmap-$yogunluk/$ikonAdi.png')
                  .existsSync(),
              isTrue,
              reason: '$yogunluk/$ikonAdi');
        }
      });
    }

    test('varsayılan alias eski launcher adını korur, yalnız o açık', () {
      expect(manifest, contains('android:name=".MainActivity"'));
      expect(
          RegExp(r'<activity-alias[^>]*android:enabled="true"')
              .allMatches(manifest),
          hasLength(1));
      expect(aktivite, contains('null to ("MainActivity" to true)'));
    });

    test('release aktivitenin kendi girişini siler, geliştirme alias\'ları',
        () {
      final release =
          File('android/app/src/release/AndroidManifest.xml').readAsStringSync();
      expect(release, contains('tools:node="removeAll"'));
      for (final t in ['debug', 'profile']) {
        final gelistirme =
            File('android/app/src/$t/AndroidManifest.xml').readAsStringSync();
        for (final alias in ['MainActivity', ...ozel.map((i) => 'Ikon${i.yerelAd}')]) {
          expect(gelistirme,
              contains('android:name=".$alias" tools:node="remove"'),
              reason: '$t: $alias');
        }
      }
    });
  });
}
