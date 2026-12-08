// lib/screens/1_common/widgets/isletme_logosu.dart

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fitcall/common/api_urls.dart';
import 'package:fitcall/common/tema.dart';
import 'package:material_ui/material_ui.dart';

/// Sunucunun döndüğü kök göreli logo yolunu (`/static/images/x.png`) tam
/// adrese çevirir. Tam adres gelirse olduğu gibi döner; boşsa null.
String? isletmeLogoAdresi(String? yol) {
  final y = yol?.trim() ?? '';
  if (y.isEmpty) return null;
  if (y.startsWith('http://') || y.startsWith('https://')) return y;
  return '$webKokUrl${y.startsWith('/') ? '' : '/'}$y';
}

/// İşletme logosu: beyaz zeminli, köşeleri yuvarlak kutu.
///
/// Logolar siyah çizgili ya da kendi zemini olan görseller (geniş Binay,
/// kare Datça); beyaz zemin her temada okunur kalmalarını sağlar
/// (`Marka.logoZemini`). Kutu yüksekliği sabit, genişlik logonun oranına göre
/// en fazla [enFazlaGenislik]'e kadar açılır.
///
/// Logo yoksa ya da yüklenemezse [yedek] çizilir (ör. bugünkü raket ya da
/// dükkân simgesi); ekran logo yüzünden boş ya da kırık görünmez.
class IsletmeLogosu extends StatelessWidget {
  final String? yol;
  final double yukseklik;
  final double enFazlaGenislik;
  final double ic;
  final Widget yedek;

  const IsletmeLogosu({
    super.key,
    required this.yol,
    required this.yukseklik,
    required this.yedek,
    this.enFazlaGenislik = double.infinity,
    this.ic = 3,
  });

  @override
  Widget build(BuildContext context) {
    final adres = isletmeLogoAdresi(yol);
    if (adres == null) return yedek;
    final yaricap = yukseklik >= 32 ? Yaricap.m : Yaricap.s / 2;

    return CachedNetworkImage(
      imageUrl: adres,
      // Yükleme süresince yedek görünür: profil seçimi ve menü hemen açılır.
      placeholder: (_, __) => yedek,
      errorWidget: (_, __, ___) => yedek,
      imageBuilder: (context, gorsel) => Container(
        height: yukseklik,
        constraints: BoxConstraints(
          minWidth: yukseklik,
          maxWidth: enFazlaGenislik,
        ),
        padding: EdgeInsets.all(ic),
        decoration: BoxDecoration(
          color: Marka.logoZemini,
          borderRadius: BorderRadius.circular(yaricap),
          border: Border.all(color: context.cs.outlineVariant, width: 0.5),
        ),
        child: Image(
          image: gorsel,
          fit: BoxFit.contain,
          height: yukseklik - 2 * ic,
          semanticLabel: 'İşletme logosu',
        ),
      ),
    );
  }
}
