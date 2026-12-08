// İşletme markası: profil yanıtındaki logo yolu, açık profilin işletmesi ve
// sol menü başlığı.

import 'package:fitcall/common/api_urls.dart';
import 'package:fitcall/models/4_auth/uye_kullanici_model.dart';
import 'package:fitcall/screens/1_common/widgets/isletme_logosu.dart';
import 'package:fitcall/screens/1_common/widgets/yan_menu.dart';
import 'package:fitcall/services/core/aktif_isletme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

KullaniciProfilModel _profil(int id,
        {int? isletmeId, String? isletmeAdi, String? logo}) =>
    KullaniciProfilModel.fromJson({
      'id': id,
      'user': {
        'id': 1,
        'password': '',
        'is_superuser': false,
        'username': 'veli',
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
      'uye': null,
      'antrenor': null,
      'ana_hesap_mi': true,
      'isletme_id': isletmeId,
      'isletme_adi': isletmeAdi,
      if (logo != null) 'isletme_logo': logo,
    });

void main() {
  group('KullaniciProfilModel.isletmeLogo', () {
    test('parse edilir ve önbelleğe yazılır', () {
      final p = _profil(1, logo: ' /static/images/binay.abc.png ');
      expect(p.isletmeLogo, '/static/images/binay.abc.png');
      expect(KullaniciProfilModel.fromJson(p.toJson()).isletmeLogo,
          '/static/images/binay.abc.png');
    });

    test('eski önbellek kaydında alan yok: null', () {
      expect(_profil(1).isletmeLogo, isNull);
    });
  });

  group('isletmeLogoAdresi', () {
    test('kök göreli yol sunucu köküne eklenir', () {
      expect(isletmeLogoAdresi('/static/images/binay.png'),
          '$webKokUrl/static/images/binay.png');
      expect(isletmeLogoAdresi('static/images/binay.png'),
          '$webKokUrl/static/images/binay.png');
    });

    test('tam adres olduğu gibi kalır', () {
      expect(isletmeLogoAdresi('https://cdn.x/logo.png'),
          'https://cdn.x/logo.png');
    });

    test('boşsa null', () {
      expect(isletmeLogoAdresi(null), isNull);
      expect(isletmeLogoAdresi('  '), isNull);
    });
  });

  group('AktifIsletme.coz', () {
    test('açık profilin kendi alanları', () {
      final aktif = _profil(1,
          isletmeId: 7, isletmeAdi: 'Binay', logo: '/static/images/b.png');
      expect(AktifIsletme.coz(aktif, const []),
          const IsletmeMarkasi(ad: 'Binay', logo: '/static/images/b.png'));
    });

    test('logosuz eski kayıt listedeki aynı profilden tamamlanır', () {
      final aktif = _profil(1, isletmeId: 7, isletmeAdi: 'Binay');
      final liste = [
        _profil(2, isletmeId: 9, isletmeAdi: 'Pilates', logo: '/p.png'),
        _profil(1, isletmeId: 7, isletmeAdi: 'Binay', logo: '/b.png'),
      ];
      expect(AktifIsletme.coz(aktif, liste)?.logo, '/b.png');
    });

    test('aynı işletmenin başka profilinden de tamamlanır', () {
      final aktif = _profil(1, isletmeId: 7, isletmeAdi: 'Binay');
      final liste = [_profil(3, isletmeId: 7, logo: '/b.png')];
      expect(AktifIsletme.coz(aktif, liste)?.logo, '/b.png');
    });

    test('başka işletmenin logosu alınmaz', () {
      final aktif = _profil(1, isletmeId: 7, isletmeAdi: 'Binay');
      final liste = [_profil(2, isletmeId: 9, logo: '/p.png')];
      expect(AktifIsletme.coz(aktif, liste),
          const IsletmeMarkasi(ad: 'Binay'));
    });

    test('açık profil yoksa ya da bilgi yoksa null', () {
      expect(AktifIsletme.coz(null, [_profil(1, logo: '/b.png')]), isNull);
      expect(AktifIsletme.coz(_profil(1), const []), isNull);
    });
  });

  group('YanMenuBasligi', () {
    Future<void> kur(WidgetTester tester, Widget w) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: w)));

    testWidgets('işletme adı alt başlığın yerine geçer', (tester) async {
      await kur(
          tester,
          const YanMenuBasligi(
            ad: 'Ayşe Yılmaz',
            altBaslik: 'Menü',
            isletme: IsletmeMarkasi(ad: 'Binay Tenis Akademi'),
          ));
      expect(find.text('Binay Tenis Akademi'), findsOneWidget);
      expect(find.text('Menü'), findsNothing);
      // Logo tanımsız: bugünkü raket simgesi.
      expect(find.byIcon(Icons.sports_tennis_rounded), findsOneWidget);
    });

    testWidgets('işletme yoksa alt başlık ve raket', (tester) async {
      AktifIsletme.temizle();
      await kur(tester,
          const YanMenuBasligi(ad: 'Ayşe Yılmaz', altBaslik: 'Menü'));
      expect(find.text('Menü'), findsOneWidget);
      expect(find.byIcon(Icons.sports_tennis_rounded), findsOneWidget);
    });

    testWidgets('açık profil değişince başlık güncellenir', (tester) async {
      // Statik bildirici: test yarıda kalsa da sonrakilere sızmasın.
      AktifIsletme.temizle();
      addTearDown(AktifIsletme.temizle);
      await kur(tester,
          const YanMenuBasligi(ad: 'Ayşe Yılmaz', altBaslik: 'Menü'));
      AktifIsletme.bilgi.value = const IsletmeMarkasi(ad: 'Studio Yeniköy');
      await tester.pump();
      expect(find.text('Studio Yeniköy'), findsOneWidget);
    });
  });
}
