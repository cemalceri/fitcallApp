// Veri alınamayınca ekran "boş" ya da "borcunuz yok" gibi yanlış bir bilgi
// göstermez: hata ve "Tekrar dene" kalır, tekrar deneyince içerik gelir.

import 'dart:async';
import 'dart:convert';

import 'package:fitcall/common/tarih_util.dart';
import 'package:fitcall/common/tema.dart';
import 'package:fitcall/models/5_etkinlik/etkinlik_model.dart';
import 'package:fitcall/screens/1_common/ders_listesi/dersler_page.dart';
import 'package:fitcall/screens/1_common/hesap/sifre_degistir_page.dart';
import 'package:fitcall/screens/2_uye/gecmis_dersler/gecmis_dersler_page.dart';
import 'package:fitcall/screens/2_uye/takvim/uye_takvim_page.dart';
import 'package:fitcall/screens/2_uye/widgets/uye_urun_list_page.dart';
import 'package:fitcall/screens/3_antrenor/eksik_yoklama/antrenor_eksik_yoklama_page.dart';
import 'package:fitcall/screens/3_antrenor/takvim/antrenor_takvim_page.dart';
import 'package:fitcall/screens/3_antrenor/takvim/widgets/lesson_approval_dialog.dart';
import 'package:fitcall/screens/3_antrenor/takvim/widgets/plan_disi_uye_secim_sheet.dart';
import 'package:fitcall/screens/5_etkinlik/teyit_bekleyenler_page.dart';
import 'package:fitcall/screens/6_muhasebe/muhasebe_page.dart';
import 'package:fitcall/services/ogrenme/uc_siniflari.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../tool/magaza_gorselleri/demo_veri.dart' as demo;
import '../tool/magaza_gorselleri/sahneler.dart' show uyeOturumu;

typedef _Yanit = FutureOr<Object?> Function(Map<String, dynamic> govde);

void main() {
  // ApiClient istemcisini ilk istekte sabitler: bütün testler bunu paylaşır.
  final yanitlar = <String, _Yanit>{};
  final istekler = <String>[];
  final istemci = MockClient((istek) async {
    final uc = ucAdi(istek.url.toString());
    istekler.add(uc);
    final yanit = yanitlar[uc];
    const baslik = {'content-type': 'application/json; charset=utf-8'};
    if (yanit == null) {
      return http.Response.bytes(
          utf8.encode(jsonEncode(
              {'code': 'SERVER_ERROR', 'message': 'Sunucuya ulaşılamadı'})),
          500,
          headers: baslik);
    }
    final govde = istek.body.isNotEmpty
        ? jsonDecode(istek.body) as Map<String, dynamic>
        : <String, dynamic>{};
    return http.Response.bytes(
        utf8.encode(jsonEncode({'data': await yanit(govde)})), 200,
        headers: baslik);
  });

  setUpAll(() => initializeDateFormatting('tr', null));
  setUp(() {
    yanitlar.clear();
    istekler.clear();
    // ignore: invalid_use_of_visible_for_testing_member
    FlutterSecureStorage.setMockInitialValues(uyeOturumu());
  });

  Future<void> bekle(WidgetTester tester, [int kare = 12]) async {
    for (var i = 0; i < kare; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> kur(WidgetTester tester, Widget sayfa) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: FitcallTema.temasi(TakimTemasi.binay, Brightness.light),
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: sayfa,
    ));
    await bekle(tester);
  }

  /// Hata hâlinde [yanlis] yazmaz; uçlar düzelince "Tekrar dene" içeriği getirir.
  void ekranTesti(
    String ad,
    Widget Function() sayfa, {
    required String yanlis,
    required Map<String, _Yanit> duzelen,
    required String sonra,
  }) {
    testWidgets(ad, (tester) async {
      await http.runWithClient(() async {
        await kur(tester, sayfa());
        expect(find.text('Tekrar dene'), findsOneWidget);
        expect(find.textContaining(yanlis), findsNothing);

        yanitlar.addAll(duzelen);
        await tester.tap(find.text('Tekrar dene'));
        await bekle(tester);
        expect(find.text('Tekrar dene'), findsNothing);
        expect(find.textContaining(sonra), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      }, () => istemci);
    });
  }

  ekranTesti('hesap özeti: bakiye bilinmeden "borcunuz yok" yazmaz',
      () => const MuhasebePage(),
      yanlis: 'Borcunuz yok',
      duzelen: {
        'getMuhasebeOzet': (_) => [
              {
                'yil': 2026,
                'ay': 12,
                'borc': 0,
                'odeme': 0,
                'acilis_bakiyesi': -3000,
                'kapanis_bakiyesi': -3000,
              },
            ],
      },
      sonra: 'Kalan borç');

  ekranTesti('geçmiş dersler', () => const GecmisDerslerPage(),
      yanlis: 'Son 30 günde ders yok',
      duzelen: {
        'getUyeGecmisDersler': (_) =>
            {'baslangic': '2026-01-01T00:00:00', 'dersler': []},
      },
      sonra: 'Son 30 günde ders yok');

  ekranTesti('teyit bekleyenler', () => const TeyitBekleyenlerPage(),
      yanlis: 'Bekleyen katılım bildirimi yok',
      duzelen: {'getUyeTeyitBekleyenler': (_) => []},
      sonra: 'Bekleyen katılım bildirimi yok');

  testWidgets('paketler: hata boş liste gibi görünmez', (tester) async {
    await http.runWithClient(() async {
      await kur(tester, const UyeUrunListPage());
      expect(find.text('Bilgiler alınamadı'), findsOneWidget);
      yanitlar['getUyeUrunList'] = (_) => [];
      await tester.tap(find.text('Tekrar dene'));
      await bekle(tester);
      expect(find.text('Bilgiler alınamadı'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => istemci);
  });

  ekranTesti('eksik yoklamalar', () => const AntrenorEksikYoklamaPage(),
      yanlis: 'Tüm derslerin yoklaması',
      duzelen: {'getAntrenorEksikYoklamalar': (_) => []},
      sonra: 'Tüm derslerin yoklaması');

  testWidgets('üye takvimi: yüklenemeyen hafta yeniden istenir',
      (tester) async {
    await http.runWithClient(() async {
      await kur(tester, const DersListesiPage());
      expect(find.text('Dersler yüklenemedi'), findsOneWidget);

      final simdi = simdiKulup();
      yanitlar['getUyeDersProgrami'] = (_) => [
            demo.ders(
                baslangic: DateTime(simdi.year, simdi.month, simdi.day, 9))
          ];
      await tester.tap(find.text('Tekrar dene'));
      await bekle(tester);
      expect(find.text('Dersler yüklenemedi'), findsNothing);
      expect(istekler.where((u) => u == 'getUyeDersProgrami'), hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => istemci);
  });

  testWidgets('antrenör takvimi: yüklenemeyen gün boş gün gibi durmaz',
      (tester) async {
    await http.runWithClient(() async {
      await kur(tester, const AntrenorTakvimPage());
      expect(find.text('Dersler yüklenemedi'), findsOneWidget);
      final once = istekler.length;
      await tester.tap(find.text('Tekrar dene'));
      await bekle(tester);
      expect(istekler.length, once + 1);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => istemci);
  });

  testWidgets('yoklama: katılımcılar gelmeden kaydedilemez', (tester) async {
    final ders = EtkinlikModel.fromMap(Map<String, dynamic>.from(
        demo.ders(baslangic: simdiKulup().subtract(const Duration(hours: 2)))));
    await http.runWithClient(() async {
      await kur(
        tester,
        Scaffold(
          body: LessonApprovalDialog(ders: ders, userId: 1, onSuccess: () {}),
        ),
      );
      expect(find.text('Katılımcılar yüklenemedi'), findsOneWidget);
      expect(find.textContaining('epsi geldi'), findsNothing);

      yanitlar['getDersKatilimlari'] =
          (_) => {'ders_id': ders.id, 'katilimlar': [], 'misafirler': []};
      await tester.tap(find.text('Tekrar dene'));
      await bekle(tester);
      expect(find.text('Katılımcılar yüklenemedi'), findsNothing);
      expect(istekler, isNot(contains('setDersKatilimi')));
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => istemci);
  });

  testWidgets('plan dışı üye seçimi: tekrar deneyince liste gelir',
      (tester) async {
    await http.runWithClient(() async {
      await kur(tester, const Scaffold(body: PlanDisiUyeSecimSheet()));
      expect(find.text('Üye listesi yüklenemedi'), findsOneWidget);
      yanitlar[istekler.last] = (_) => [
            {'id': 5, 'ad_soyad': 'Irmak Şahin', 'uye_no': 7, 'telefon': ''},
          ];
      await tester.tap(find.text('Tekrar dene'));
      await bekle(tester);
      expect(find.text('Üye listesi yüklenemedi'), findsNothing);
      expect(find.textContaining('Irmak'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => istemci);
  });

  testWidgets('dersler listesi: geç gelen eski gün yenisini ezmez',
      (tester) async {
    final bekleyen = <Completer<Object?>>[];
    await http.runWithClient(() async {
      await kur(tester, const Scaffold(body: SizedBox.shrink()));
      // İlk yükleme ve ilk "Sonraki gün" bekletilir, son istek hemen döner.
      final uc = <String>[];
      final ilkBoy = istekler.length;
      await tester.pumpWidget(MaterialApp(
        theme: FitcallTema.temasi(TakimTemasi.binay, Brightness.light),
        locale: const Locale('tr', 'TR'),
        supportedLocales: const [Locale('tr', 'TR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const DerslerPage(),
      ));
      await bekle(tester);
      uc.addAll(istekler.skip(ilkBoy));
      expect(uc, isNotEmpty);

      yanitlar[uc.last] = (_) {
        final c = Completer<Object?>();
        bekleyen.add(c);
        return c.future;
      };
      await tester.tap(find.byTooltip('Sonraki gün'));
      await tester.pump();
      await tester.tap(find.byTooltip('Sonraki gün'));
      await tester.pump();
      await bekle(tester, 2);
      expect(bekleyen, hasLength(2));

      bekleyen[1].complete({'istatistikler': {}, 'dersler': []});
      await bekle(tester);
      expect(find.text('Ders yok'), findsOneWidget);

      // Eski günün yanıtı hatalı (çözülemez) gelse bile ekrana yansımaz.
      bekleyen[0].complete('bozuk');
      await bekle(tester);
      expect(find.text('Ders yok'), findsOneWidget);
      expect(find.text('Liste alınamadı'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => istemci);
  });

  testWidgets('şifre: sondaki boşluk sessizce kırpılmaz, söylenir',
      (tester) async {
    await http.runWithClient(() async {
      await kur(tester, const SifreDegistirPage());
      final alanlar = find.byType(TextFormField);
      await tester.enterText(alanlar.at(0), 'eskisifre1');
      await tester.enterText(alanlar.at(1), 'tenis2026 ');
      await tester.enterText(alanlar.at(2), 'tenis2026 ');
      await tester.ensureVisible(find.text('Şifreyi Değiştir').last);
      await tester.tap(find.text('Şifreyi Değiştir').last);
      await tester.pump();
      expect(
          find.text('Başında ya da sonunda boşluk olmasın.'), findsOneWidget);
      expect(istekler, isEmpty);
    }, () => istemci);
  });
}
