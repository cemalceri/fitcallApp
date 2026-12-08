// Profil değiştirme: token alınamazsa cihazdaki profil kaydı (menü başlığı,
// rol, açılış yönlendirmesi) önceki profile döner.

import 'dart:convert';

import 'package:fitcall/models/4_auth/uye_kullanici_model.dart';
import 'package:fitcall/services/api_exception.dart';
import 'package:fitcall/services/core/auth_service.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

KullaniciProfilModel _pilatesProfili() => KullaniciProfilModel.fromJson({
      'id': 42,
      'user': {
        'id': 7,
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
      'uye': {'id': 99, 'adi': 'Ayşe', 'soyadi': 'Yılmaz'},
      'antrenor': null,
      'ana_hesap_mi': true,
      'isletme_id': 2,
      'isletme_adi': 'Studio Pilates',
    });

/// Tenis profiliyle açık oturum: `antrenor` anahtarı hiç yazılmamış.
Map<String, String> _tenisOturumu() => {
      'token': 'tenis-token',
      'uye': '{"id":5,"adi":"Ayşe"}',
      'user': '{"id":7}',
      'ana_hesap_mi': 'true',
      'gruplar': '["uye"]',
      'uye_profil': '{"id":41,"isletme_adi":"Binay Tenis"}',
    };

void main() {
  test('profil kaydı okunup aynen geri yazılır; olmayan anahtar silinir', () async {
    FlutterSecureStorage.setMockInitialValues(_tenisOturumu());
    final kayit = await StorageService.profilKaydiniOku();
    expect(kayit['antrenor'], isNull);

    await StorageService.saveProfileData(
      uye: null,
      antrenor: '{"id":3}',
      user: '{"id":8}',
      anaHesapMi: false,
      gruplar: '["antrenor"]',
      uyeProfil: '{"id":50}',
    );
    await StorageService.profilKaydiniGeriYaz(kayit);

    for (final girdi in _tenisOturumu().entries) {
      expect(await SecureStorageService.getValue<String>(girdi.key), girdi.value,
          reason: girdi.key);
    }
    expect(await SecureStorageService.getValue<String>('antrenor'), isNull);
  });

  test('token alınamazsa açık profil kaydı eskisine döner', () async {
    FlutterSecureStorage.setMockInitialValues(_tenisOturumu());
    final istekler = <String>[];
    final istemci = MockClient((istek) async {
      istekler.add(istek.url.path);
      return http.Response.bytes(
          utf8.encode(jsonEncode({'detail': 'Sunucu hatası'})), 500,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });

    await http.runWithClient(() async {
      await expectLater(
          AuthService.loginUser(_pilatesProfili()), throwsA(isA<ApiException>()));
    }, () => istemci);

    expect(istekler, hasLength(1));
    for (final girdi in _tenisOturumu().entries) {
      expect(await SecureStorageService.getValue<String>(girdi.key), girdi.value,
          reason: girdi.key);
    }
    expect(await SecureStorageService.getValue<String>('antrenor'), isNull);
  });
}
