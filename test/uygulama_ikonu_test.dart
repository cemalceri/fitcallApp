// Özel gün ikonu: hangi gün hangi ikon (bkz. lib/services/core/uygulama_ikonu.dart)
// ve Dart'taki adların iOS ikon setleri / Android alias'larıyla tutarlılığı.

import 'dart:convert';
import 'dart:io';

import 'package:fitcall/services/core/uygulama_ikonu.dart';
import 'package:flutter_test/flutter_test.dart';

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
