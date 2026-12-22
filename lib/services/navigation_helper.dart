import 'package:material_ui/material_ui.dart';
import 'package:fitcall/common/constants.dart';
import 'package:fitcall/common/routes.dart';
import 'package:fitcall/services/notification/notification_router.dart';

class NavigationHelper {
  static void _pushClear(BuildContext context, String routeName, Roller role) {
    final nav = Navigator.of(context, rootNavigator: true);
    if (nav.canPop()) {
      nav.popUntil((route) => route is PageRoute);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final nav = Navigator.of(context, rootNavigator: true);
      nav.pushNamedAndRemoveUntil(routeName, (route) => false);
      // Girişten önce dokunulan bildirimin sayfası ana sayfanın üstüne açılır.
      NotificationRouter.giristenSonraAc(nav, role);
    });
  }

  static Future<void> redirectAfterLogin(
      BuildContext context, Roller role) async {
    if (!context.mounted) return;
    switch (role) {
      case Roller.antrenor:
        _pushClear(context, routeEnums[SayfaAdi.antrenorAnasayfa]!, role);
        break;
      case Roller.yonetici:
        _pushClear(context, routeEnums[SayfaAdi.yoneticiAnasayfa]!, role);
        break;
      case Roller.ofis:
        _pushClear(context, routeEnums[SayfaAdi.ofisAnasayfa]!, role);
        break;
      default:
        _pushClear(context, routeEnums[SayfaAdi.uyeAnasayfa]!, role);
    }
  }
}
