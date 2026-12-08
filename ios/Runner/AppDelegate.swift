import Flutter
import UIKit
import firebase_messaging

@main
@objc class AppDelegate: FlutterAppDelegate {

  /// QR sayfasında ekranı maksimuma almak için kullanılan kanal.
  private let parlaklikKanalAdi = "fitcall/ekran_parlaklik"

  /// Kullanıcının sayfaya girmeden önceki parlaklığı; çıkışta geri yüklenir.
  private var oncekiParlaklik: CGFloat?

  /// Özel gün ikonu (bkz. lib/services/core/uygulama_ikonu.dart).
  private let ikonKanalAdi = "fitcall/uygulama_ikonu"

  /// Uygulama etkin değilken (ya da bir değişim sürerken) istenen ikon;
  /// uygun olunca uygulanır.
  private var ikonBekliyor = false
  private var bekleyenIkon: String?

  /// Süren değişim: setAlternateIconName bitene kadar alternateIconName eski
  /// adı döner; aynı ikon ikinci kez istenip sistem uyarısı iki kez çıkmasın.
  private var ikonDegisiyor = false
  private var degisenIkon: String?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    // iOS 10+ için foreground notification desteği
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }

    parlaklikKanaliniKur()
    ikonKanaliniKur()

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func parlaklikKanaliniKur() {
    guard let controller = window?.rootViewController as? FlutterViewController else {
      // Kanal kurulamazsa Flutter tarafındaki çağrılar hata döner ve sayfa
      // mevcut parlaklıkla çalışmaya devam eder.
      return
    }

    let kanal = FlutterMethodChannel(
      name: parlaklikKanalAdi,
      binaryMessenger: controller.binaryMessenger
    )

    kanal.setMethodCallHandler { [weak self] cagri, sonuc in
      guard let self = self else {
        sonuc(false)
        return
      }
      switch cagri.method {
      case "maksimumaAl":
        sonuc(self.parlakligiMaksimumaAl())
      case "eskiHalineDondur":
        sonuc(self.parlakligiGeriAl())
      default:
        sonuc(FlutterMethodNotImplemented)
      }
    }
  }

  /// Dart'tan gelen ad ("Bayram" gibi) `AppIcon<ad>` ikon setine karşılık
  /// gelir (ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES); nil normal ikon.
  /// iOS her değişimde sistem uyarısı gösterir; ikon zaten istenen ikonsa
  /// çağrı yapılmaz, uyarı her açılışta çıkmaz.
  private func ikonKanaliniKur() {
    guard let controller = window?.rootViewController as? FlutterViewController else {
      return
    }
    let kanal = FlutterMethodChannel(
      name: ikonKanalAdi,
      binaryMessenger: controller.binaryMessenger
    )
    kanal.setMethodCallHandler { [weak self] cagri, sonuc in
      guard let self = self, cagri.method == "ayarla" else {
        sonuc(FlutterMethodNotImplemented)
        return
      }
      let argumanlar = cagri.arguments as? [String: Any]
      let ad = (argumanlar?["ad"] as? String).map { "AppIcon\($0)" }
      self.ikonuAyarla(ad, sonuc: sonuc)
    }
  }

  private func ikonuAyarla(_ ad: String?, sonuc: @escaping FlutterResult) {
    let uygulama = UIApplication.shared
    guard uygulama.supportsAlternateIcons else {
      sonuc(false)
      return
    }
    let gecerli = ikonDegisiyor ? degisenIkon : uygulama.alternateIconName
    if gecerli == ad {
      // En son istek bu; daha önce bekleyen başka ikon artık geçersiz.
      ikonBekliyor = false
      sonuc(true)
      return
    }
    // Apple, değişimi yalnız uygulama etkinken kabul ediyor; bir değişim
    // sürerken ikincisi de reddedilebiliyor. İkisinde de sonraya kalır.
    guard uygulama.applicationState == .active, !ikonDegisiyor else {
      bekleyenIkon = ad
      ikonBekliyor = true
      sonuc(true)
      return
    }
    ikonuDegistir(ad) { basarili in
      sonuc(basarili)
    }
  }

  /// Değişimi başlatır. UIKit sonucu başka bir kuyrukta bildirir; durum ve
  /// Flutter yanıtı ana kuyrukta işlenir, ardından bekleyen istek uygulanır.
  private func ikonuDegistir(_ ad: String?, bitti: ((Bool) -> Void)? = nil) {
    ikonDegisiyor = true
    degisenIkon = ad
    UIApplication.shared.setAlternateIconName(ad) { [weak self] hata in
      DispatchQueue.main.async {
        guard let self = self else { return }
        self.ikonDegisiyor = false
        bitti?(hata == nil)
        self.bekleyeniUygula()
      }
    }
  }

  private func bekleyeniUygula() {
    let uygulama = UIApplication.shared
    guard ikonBekliyor, !ikonDegisiyor, uygulama.applicationState == .active else {
      return
    }
    ikonBekliyor = false
    if uygulama.supportsAlternateIcons && uygulama.alternateIconName != bekleyenIkon {
      ikonuDegistir(bekleyenIkon)
    }
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    bekleyeniUygula()
  }

  /// iOS'ta ekran parlaklığı için ayrı bir izin gerekmez, ancak değişiklik
  /// sistem geneline uygulanır; bu yüzden önceki değer saklanır.
  private func parlakligiMaksimumaAl() -> Bool {
    if oncekiParlaklik == nil {
      oncekiParlaklik = UIScreen.main.brightness
    }
    UIScreen.main.brightness = 1.0
    return true
  }

  /// Saklanan değer yoksa (zaten geri alınmışsa) false döner; yapılacak bir şey
  /// olmadığı için Flutter tarafı bunu yok sayar.
  private func parlakligiGeriAl() -> Bool {
    guard let eski = oncekiParlaklik else { return false }
    UIScreen.main.brightness = eski
    oncekiParlaklik = nil
    return true
  }
}
