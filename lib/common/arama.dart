// lib/common/arama.dart

/// Arama kutusu karşılaştırması için metnin sade hâli: küçük harf, kenar
/// boşluğu yok ve I, İ, ı, i aynı harf. Dart'ın toLowerCase'i "I"yı "i"
/// yaptığı için "ırmak" araması "Irmak"ı bulmuyordu; dördü birleşince telefon
/// klavyesi İngilizce de olsa ("irmak", "ismail") kayıt bulunur.
String aramaAnahtari(String s) =>
    s.replaceAll(RegExp('[Iİı]'), 'i').toLowerCase().trim();
