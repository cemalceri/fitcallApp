// Profil değiştirme: token alınamazsa cihazdaki profil kaydı (menü başlığı,
// rol, açılış yönlendirmesi) önceki profile döner.

import 'dart:collection';
import 'dart:convert';

import 'package:fitcall/models/4_auth/uye_kullanici_model.dart';
import 'package:fitcall/services/api_exception.dart';
import 'package:fitcall/services/core/auth_service.dart';
import 'package:fitcall/services/core/storage_service.dart';
import 'package:flutter/services.dart';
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
  // ApiClient paylaşılan istemcisini ilk istekte sabitliyor: dosyadaki bütün
  // testler aynı taklit istemciyi kullanır, istek listesi her testte boşalır.
  final istekler = <String>[];
  final istemci = MockClient((istek) async {
    istekler.add(istek.url.path);
    return http.Response.bytes(
        utf8.encode(jsonEncode({'detail': 'Sunucu hatası'})), 500,
        headers: {'content-type': 'application/json; charset=utf-8'});
  });
  setUp(istekler.clear);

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

  test('önceki kayıt okunamasa da giriş denenir', () async {
    // Yedekten dönen, çözülemeyen profil kaydı: okuma hata verir, yazma çalışır.
    final depo = _CozulemeyenProfilDeposu();
    FlutterSecureStorage.setMockInitialValues(depo);
    await http.runWithClient(() async {
      await expectLater(
          AuthService.loginUser(_pilatesProfili()), throwsA(isA<ApiException>()));
    }, () => istemci);

    // Okuma hatası girişi engellemedi: token isteği gitti, profil yazıldı.
    expect(istekler, hasLength(1));
    expect(depo.yazilan['gruplar'], '["uye"]');
  });
}

/// Profil anahtarlarını okurken hata veren depo (çözülemeyen şifreli kayıt);
/// diğer anahtarlar boş, yazma normal.
class _CozulemeyenProfilDeposu extends MapBase<String, String> {
  static const _bozuk = {
    'uye',
    'antrenor',
    'user',
    'ana_hesap_mi',
    'gruplar',
    'uye_profil',
  };

  final yazilan = <String, String>{};

  @override
  String? operator [](Object? key) {
    if (_bozuk.contains(key) && !yazilan.containsKey(key)) {
      throw PlatformException(code: 'BadPaddingException');
    }
    return yazilan[key];
  }

  @override
  void operator []=(String key, String value) => yazilan[key] = value;

  @override
  void clear() => yazilan.clear();

  @override
  Iterable<String> get keys => yazilan.keys;

  @override
  String? remove(Object? key) => yazilan.remove(key);
}
