// Çıkış yığının tamamını boşaltır: geri tuşu önceki kullanıcının açık
// ekranlarına dönmemeli.

import 'package:fitcall/services/core/auth_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('çıkıştan sonra altta eski sayfa kalmaz', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'token': 'eski'});
    final anahtar = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: anahtar,
      initialRoute: '/ana',
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute(builder: (_) => const Text('Ana sayfa')),
      ],
      onGenerateRoute: (ayar) => MaterialPageRoute(
        settings: ayar,
        builder: (_) => Text(ayar.name == '/' ? 'Giriş' : 'Ayarlar'),
      ),
    ));
    anahtar.currentState!.pushNamed('/ayarlar');
    await tester.pumpAndSettle();

    await tester.runAsync(
        () => AuthService.logout(tester.element(find.text('Ayarlar'))));
    await tester.pumpAndSettle();

    expect(find.text('Giriş'), findsOneWidget);
    expect(anahtar.currentState!.canPop(), isFalse);
  });
}
