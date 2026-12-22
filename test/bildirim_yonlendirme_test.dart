// Uygulama kapalıyken dokunulan bildirim: sayfa açıkken otomatik giriş
// başlamaz; oturum yoksa hedef girişten sonra açılır.

import 'package:fitcall/common/constants.dart';
import 'package:fitcall/services/notification/notification_fcm_service.dart';
import 'package:fitcall/services/notification/notification_router.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _yoklama = {
  'notification_type': '',
  'action_screen': 'antrenor_yoklama',
  'action_params': '{"tarih": "2026-12-22", "ders_id": 9}',
};

void main() {
  final bekleyen = NotificationFCMService.instance.hasPendingNotification;
  late GlobalKey<NavigatorState> anahtar;

  Future<void> kur(WidgetTester tester, {required bool oturum}) async {
    final an = DateTime.now().add(Duration(days: oturum ? 2 : -2));
    // ignore: invalid_use_of_visible_for_testing_member
    FlutterSecureStorage.setMockInitialValues({
      'token': 't',
      'token_exp': an.toIso8601String(),
    });
    anahtar = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: anahtar,
      onGenerateRoute: (ayar) => MaterialPageRoute(
        settings: ayar,
        builder: (_) => Text('sayfa:${ayar.name}'),
      ),
    ));
    bekleyen.value = true;
  }

  testWidgets('sayfa kapanana dek otomatik giriş bekler', (tester) async {
    await kur(tester, oturum: true);
    NotificationRouter(navigatorKey: anahtar).routeFromFCMData(null, _yoklama);
    await tester.pumpAndSettle();
    expect(find.text('sayfa:/antrenor_dersler'), findsOneWidget);
    expect(bekleyen.value, isTrue);

    anahtar.currentState!.pop();
    await tester.pumpAndSettle();
    expect(bekleyen.value, isFalse);
  });

  testWidgets('oturum bitmişse hedef girişten sonra açılır', (tester) async {
    await kur(tester, oturum: false);
    NotificationRouter(navigatorKey: anahtar).routeFromFCMData(null, _yoklama);
    await tester.pumpAndSettle();
    // Giriş ekranı yerinde; otomatik giriş serbest.
    expect(find.text('sayfa:/'), findsOneWidget);
    expect(bekleyen.value, isFalse);

    NotificationRouter.giristenSonraAc(anahtar.currentState!, Roller.antrenor);
    await tester.pumpAndSettle();
    expect(find.text('sayfa:/antrenor_dersler'), findsOneWidget);
  });

  testWidgets('başka rolle girilirse hedef açılmaz ve unutulur',
      (tester) async {
    await kur(tester, oturum: false);
    NotificationRouter(navigatorKey: anahtar).routeFromFCMData(null, _yoklama);
    await tester.pumpAndSettle();
    NotificationRouter.giristenSonraAc(anahtar.currentState!, Roller.uye);
    NotificationRouter.giristenSonraAc(anahtar.currentState!, Roller.antrenor);
    await tester.pumpAndSettle();
    expect(find.text('sayfa:/'), findsOneWidget);
  });
}
