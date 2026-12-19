// lib/screens/1_common/widgets/baglantili_metin.dart

import 'package:fitcall/common/tema.dart';
import 'package:fitcall/screens/1_common/widgets/show_message_widget.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Metindeki bir parça; [adres] doluysa dokunulunca açılacak bağlantıdır.
typedef MetinParcasi = ({String metin, Uri? adres});

final RegExp _adresDeseni =
    RegExp(r'(?:https?://|www\.)[^\s<>"]+', caseSensitive: false);

/// Cümle noktalaması adrese dahil değildir: "(www.binay.fit/x)." → "www.binay.fit/x".
final RegExp _sonNoktalama = RegExp(r'''[.,;:!?…)\]}'’”]+$''');

/// Metni düz yazı ve bağlantı parçalarına ayırır. "www." ile başlayan adres
/// https ile açılır; başka şema (tel, javascript…) bağlantı sayılmaz.
List<MetinParcasi> baglantilariAyir(String metin) {
  final parcalar = <MetinParcasi>[];
  var son = 0;
  for (final e in _adresDeseni.allMatches(metin)) {
    final yazi = e.group(0)!.replaceFirst(_sonNoktalama, '');
    final adres = Uri.tryParse(
        yazi.toLowerCase().startsWith('http') ? yazi : 'https://$yazi');
    if (adres == null || !adres.host.contains('.')) continue;
    if (e.start > son) {
      parcalar.add((metin: metin.substring(son, e.start), adres: null));
    }
    parcalar.add((metin: yazi, adres: adres));
    son = e.start + yazi.length;
  }
  if (son < metin.length) {
    parcalar.add((metin: metin.substring(son), adres: null));
  }
  return parcalar;
}

/// İçindeki web adresleri dokunulabilir olan metin (duyurular). Adres yoksa
/// düz [Text] çizer.
class BaglantiliMetin extends StatefulWidget {
  final String metin;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  const BaglantiliMetin(
    this.metin, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
  });

  @override
  State<BaglantiliMetin> createState() => _BaglantiliMetinState();
}

class _BaglantiliMetinState extends State<BaglantiliMetin> {
  late List<MetinParcasi> _parcalar;
  final Map<int, TapGestureRecognizer> _dokunuslar = {};

  @override
  void initState() {
    super.initState();
    _hazirla();
  }

  @override
  void didUpdateWidget(BaglantiliMetin eski) {
    super.didUpdateWidget(eski);
    if (eski.metin != widget.metin) _hazirla();
  }

  void _hazirla() {
    _birak();
    _parcalar = baglantilariAyir(widget.metin);
    for (final (i, p) in _parcalar.indexed) {
      final adres = p.adres;
      if (adres != null) {
        _dokunuslar[i] = TapGestureRecognizer()..onTap = () => _ac(adres);
      }
    }
  }

  void _birak() {
    for (final d in _dokunuslar.values) {
      d.dispose();
    }
    _dokunuslar.clear();
  }

  @override
  void dispose() {
    _birak();
    super.dispose();
  }

  Future<void> _ac(Uri adres) async {
    var acildi = false;
    try {
      acildi = await launchUrl(adres, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Tarayıcı yoksa ya da kapalıysa aşağıdaki mesaj çıkar.
    }
    if (!acildi && mounted) {
      ShowMessage.error(context, 'Bağlantı açılamadı.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_dokunuslar.isEmpty) {
      return Text(
        widget.metin,
        style: widget.style,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      );
    }
    final renk = context.cs.primary;
    return Text.rich(
      TextSpan(children: [
        for (final (i, p) in _parcalar.indexed)
          TextSpan(
            text: p.metin,
            recognizer: _dokunuslar[i],
            style: p.adres == null
                ? null
                : TextStyle(
                    color: renk,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: renk,
                  ),
          ),
      ]),
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }
}
