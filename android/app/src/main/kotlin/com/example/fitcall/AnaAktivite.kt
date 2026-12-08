package com.ceri.fitcall

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.MediaStore
import android.service.notification.StatusBarNotification
import android.view.WindowManager
import androidx.activity.enableEdgeToEdge
import androidx.annotation.RequiresApi
import androidx.lifecycle.Lifecycle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity: enableEdgeToEdge() ComponentActivity ister,
// düz FlutterActivity'de yok.
//
// Ana ekran girişi bu aktivitede değil, manifest'teki activity-alias'larda
// (özel gün ikonları). Varsayılan alias eski adı (.MainActivity) taşır:
// güncellemede launcher bileşeni değişmez, ana ekran kısayolları korunur.
class AnaAktivite : FlutterFragmentActivity() {

    companion object {
        private const val PARLAKLIK_KANALI = "fitcall/ekran_parlaklik"
        private const val INDIRME_KANALI = "fitcall/indirme"
        private const val IKON_KANALI = "fitcall/uygulama_ikonu"

        /** Android'in 4+ bildirimde kurduğu otomatik grup özetinin etiketi. */
        private const val SISTEM_GRUP_OZETI = "ranker_group"

        /** Saniyede ~4 güncelleme: Android'in paket sınırının (5) altında. */
        private const val BILDIRIM_ARALIGI_MS = 250L

        /** "disEkran"dan sonra dış ekranın açılması için beklenen süre. */
        private const val DIS_EKRAN_BEKLEME_MS = 2000L

        /**
         * Dart'taki UygulamaIkonu.yerelAd → activity-alias adı ve manifest'teki
         * varsayılan etkinlik durumu. Yalnız normal ikon varsayılan olarak açık.
         */
        private val IKON_ALIASLARI: Map<String?, Pair<String, Boolean>> = mapOf(
            null to ("MainActivity" to true),
            "Yilbasi" to ("IkonYilbasi" to false),
            "Bayram" to ("IkonBayram" to false),
            "Anma" to ("IkonAnma" to false),
            "DogumGunu" to ("IkonDogumGunu" to false),
        )
    }

    /** Flutter'ın istediği ikon; uygulama arka plana geçince uygulanır. */
    private var bekleyenIkon: String? = null
    private var ikonBekliyor = false

    /**
     * Uygulama kendisi başka bir ekran açtı (galeri, kamera, paylaşım menüsü,
     * dosya görüntüleyici). Bu durumda onStop gelir ama kullanıcı uygulamada:
     * ikon o an değişirse görev kapanır ve seçilen dosya kaybolur.
     */
    private var kendiEkraniniActi = false

    /**
     * Play Console "uçtan uca ekran" önerisi: Android 15+ zaten uçtan uca;
     * bu çağrı eski sürümleri de aynı düzene alır (sistem çubuklarının
     * altına çizim, boşluğu Flutter'daki SafeArea/Scaffold verir).
     */
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
    }

    // onStart değil onResume: paylaşım menüsü gibi yarı saydam ekranlardan
    // dönüşte onStop/onStart gelmez, yalnız onPause/onResume.
    override fun onResume() {
        super.onResume()
        kendiEkraniniActi = false
    }

    /**
     * Görevi başlatan alias kapanınca Android görevi kapatır (DONT_KILL_APP
     * süreci korur, görevi değil). Bu yüzden değişim kullanıcı uygulamadan
     * çıkınca yapılır; uygulamanın kendi açtığı ekranlarda (galeri, paylaşım)
     * beklenir. Ekran kapanınca da onStop gelir (zaman aşımı, güç tuşu);
     * kullanıcı kilidi açınca uygulamayı bekler, o an da değiştirilmez.
     * Bedeli: özel güne geçişte "son uygulamalar"daki kart gider, sonraki
     * açılış baştan olur.
     */
    override fun onStop() {
        super.onStop()
        if (ikonBekliyor && !kendiEkraniniActi && ekranAcikMi()) {
            ikonBekliyor = false
            ikonuUygula(bekleyenIkon)
        }
    }

    private fun ekranAcikMi(): Boolean =
        getSystemService(PowerManager::class.java)?.isInteractive ?: true

    // startActivity de buraya iner; eklentiler (image_picker, share_plus,
    // dosya açma) ekranı bu ikisiyle açar. Uygulama bağlamıyla açılanlar
    // (permission_handler openAppSettings) buraya uğramaz: Dart önce
    // "disEkran" der (UygulamaIkonuServisi.disEkranAcilacak). Ekran
    // açılamazsa (ör. dosyayı açacak uygulama yok) bayrak geri alınır;
    // kullanıcı uygulamadan hiç çıkmadığı için onResume gelmez.
    @Deprecated("Üst sınıfta kullanımdan kalktı; eklentiler hâlâ çağırıyor.")
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        kendiEkraniniActi = true
        try {
            @Suppress("DEPRECATION")
            super.startActivityForResult(intent, requestCode, options)
        } catch (e: Exception) {
            kendiEkraniniActi = false
            throw e
        }
    }

    @Deprecated("Üst sınıfta kullanımdan kalktı; eklentiler hâlâ çağırıyor.")
    override fun startIntentSenderForResult(
        intent: IntentSender,
        requestCode: Int,
        fillInIntent: Intent?,
        flagsMask: Int,
        flagsValues: Int,
        extraFlags: Int,
        options: Bundle?,
    ) {
        kendiEkraniniActi = true
        try {
            @Suppress("DEPRECATION")
            super.startIntentSenderForResult(
                intent, requestCode, fillInIntent, flagsMask, flagsValues, extraFlags, options,
            )
        } catch (e: Exception) {
            kendiEkraniniActi = false
            throw e
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, IKON_KANALI)
            .setMethodCallHandler { cagri, sonuc ->
                when (cagri.method) {
                    "ayarla" -> {
                        val ad = cagri.argument<String>("ad")
                        if (IKON_ALIASLARI.containsKey(ad)) {
                            bekleyenIkon = ad
                            ikonBekliyor = true
                            sonuc.success(true)
                        } else {
                            sonuc.success(false)
                        }
                    }
                    "disEkran" -> {
                        kendiEkraniniActi = true
                        // Ekran açılamazsa uygulama ön planda kalır, onResume
                        // gelmez: bayrak takılı kalmasın diye geri alınır.
                        Handler(Looper.getMainLooper()).postDelayed({
                            if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) {
                                kendiEkraniniActi = false
                            }
                        }, DIS_EKRAN_BEKLEME_MS)
                        sonuc.success(true)
                    }
                    else -> sonuc.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PARLAKLIK_KANALI)
            .setMethodCallHandler { cagri, sonuc ->
                when (cagri.method) {
                    "maksimumaAl" ->
                        sonuc.success(pencereParlakligiAyarla(1.0f))
                    "eskiHalineDondur" ->
                        sonuc.success(
                            pencereParlakligiAyarla(
                                WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                            )
                        )
                    else -> sonuc.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INDIRME_KANALI)
            .setMethodCallHandler { cagri, sonuc ->
                when (cagri.method) {
                    "kaydet" -> sonuc.success(
                        indirilenlereKaydet(
                            cagri.argument<String>("ad") ?: "dosya",
                            cagri.argument<ByteArray>("baytlar") ?: ByteArray(0),
                            cagri.argument<String>("tur") ?: "application/octet-stream",
                        )
                    )
                    "ac" -> sonuc.success(
                        dosyayiAc(
                            cagri.argument<String>("uri") ?: "",
                            cagri.argument<String>("tur") ?: "*/*",
                        )
                    )
                    else -> sonuc.notImplemented()
                }
            }
    }

    /**
     * Dosyayı telefonun "İndirilenler" klasörüne yazar, içerik adresini döner.
     * Android 10+ MediaStore ile izin istemeden yazar; aynı ad varsa sistem
     * "(1)" ekler. Android 9 ve altında (depolama izni gerekir) ya da hata
     * olursa null döner; Flutter tarafı paylaşım menüsüne düşer.
     */
    private fun indirilenlereKaydet(ad: String, baytlar: ByteArray, tur: String): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        return try {
            val cozucu = contentResolver
            val degerler = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, ad)
                put(MediaStore.MediaColumns.MIME_TYPE, tur)
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = cozucu.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, degerler)
                ?: return null
            val yazildi = cozucu.openOutputStream(uri)?.use { it.write(baytlar); true } ?: false
            if (!yazildi) {
                cozucu.delete(uri, null, null)
                return null
            }
            degerler.clear()
            degerler.put(MediaStore.MediaColumns.IS_PENDING, 0)
            cozucu.update(uri, degerler, null, null)
            uri.toString()
        } catch (e: Exception) {
            null
        }
    }

    /** İndirilen dosyayı telefondaki uygun uygulamayla açar; yoksa false. */
    private fun dosyayiAc(uri: String, tur: String): Boolean {
        if (uri.isEmpty()) return false
        return try {
            val niyet = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(Uri.parse(uri), tur)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(niyet)
            true
        } catch (e: ActivityNotFoundException) {
            false
        } catch (e: Exception) {
            false
        }
    }

    /**
     * İstenen alias'ı açar, diğerlerini kapatır; zaten öyleyse dokunmaz.
     * Önce yenisi açılır; böylece ana ekran girişinin hiç olmadığı bir an
     * olmaz (launcher kısayolu yeni girişe taşır, silmez).
     * Geliştirme derlemelerinde alias'lar yok (src/debug manifest'i siler):
     * bileşen bulunamaz, hata yutulur, ikon değişmez.
     */
    private fun ikonuUygula(ad: String?) {
        val hedef = IKON_ALIASLARI[ad] ?: return
        val paket = AnaAktivite::class.java.name.substringBeforeLast('.')
        val pm = packageManager
        try {
            fun bilesen(alias: String) = ComponentName(this, "$paket.$alias")
            fun acikMi(alias: String, varsayilan: Boolean) =
                when (pm.getComponentEnabledSetting(bilesen(alias))) {
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
                    PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> varsayilan
                    else -> false
                }

            if (!acikMi(hedef.first, hedef.second)) {
                pm.setComponentEnabledSetting(
                    bilesen(hedef.first),
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
            var kapatilanVar = false
            for ((alias, varsayilan) in IKON_ALIASLARI.values) {
                if (alias != hedef.first && acikMi(alias, varsayilan)) {
                    pm.setComponentEnabledSetting(
                        bilesen(alias),
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP,
                    )
                    kapatilanVar = true
                }
            }
            if (kapatilanVar && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                bildirimleriYenidenBagla()
            }
        } catch (e: Exception) {
            // Bileşen yok (debug derlemesi) ya da launcher reddetti: ikon kalır.
        }
    }

    /**
     * Bildirimin dokunma niyeti, gönderildiği an açık olan alias'ı hedefler
     * (eklentiler getLaunchIntentForPackage kullanıyor); alias kapanınca o
     * bildirime dokunmak hiçbir şey açmaz. Ekrandaki bildirimler hiç
     * kapanmayan AnaAktivite'ye bağlanıp sessizce yeniden yayınlanır.
     * Bildirimin yönlendirme verisi PendingIntent'ten okunamadığı için bu
     * bildirimler uygulamayı ana sayfada açar.
     *
     * Android paket başına saniyede ~5 güncelleme kabul edip fazlasını attığı
     * için bildirimler aralıklı yayınlanır; biri hata verirse diğerleri sürer.
     */
    @RequiresApi(Build.VERSION_CODES.N)
    private fun bildirimleriYenidenBagla() {
        val baglam = applicationContext
        val kayitlar = try {
            baglam.getSystemService(NotificationManager::class.java)?.activeNotifications
        } catch (e: Exception) {
            null
        } ?: return
        val zamanlayici = Handler(Looper.getMainLooper())
        var sira = 0L
        for (kayit in kayitlar) {
            // 4+ bildirimde Android'in kendi kurduğu grup özeti: uygulamanın
            // değil; yeniden yayınlanırsa sahipsiz boş özet kalabiliyor.
            if (kayit.tag == SISTEM_GRUP_OZETI) continue
            zamanlayici.postDelayed(
                { bildirimiYenidenBagla(baglam, kayit) },
                sira++ * BILDIRIM_ARALIGI_MS,
            )
        }
    }

    @RequiresApi(Build.VERSION_CODES.N)
    private fun bildirimiYenidenBagla(baglam: Context, kayit: StatusBarNotification) {
        try {
            val yonetici = baglam.getSystemService(NotificationManager::class.java) ?: return
            val niyet = Intent(baglam, AnaAktivite::class.java).apply {
                action = Intent.ACTION_MAIN
                addCategory(Intent.CATEGORY_LAUNCHER)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val dokunus = PendingIntent.getActivity(
                baglam,
                kayit.id,
                niyet,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val yeni = Notification.Builder.recoverBuilder(baglam, kayit.notification)
                .setContentIntent(dokunus)
                .setOnlyAlertOnce(true)
                .build()
            yonetici.notify(kayit.tag, kayit.id, yeni)
        } catch (e: Exception) {
            // Bu bildirim yeniden kurulamadı: eskisi olduğu gibi kalır.
        }
    }

    /**
     * Yalnızca uygulamanın kendi penceresinin parlaklığını değiştirir.
     * Sistem ayarına dokunulmadığı için WRITE_SETTINGS gibi bir izin gerekmez
     * ve uygulama kapanınca cihaz otomatik olarak kullanıcı ayarına döner.
     *
     * BRIGHTNESS_OVERRIDE_NONE (-1f) gönderilirse override kaldırılır.
     * Başarısız olursa false döner; Flutter tarafı bu durumda sayfayı mevcut
     * parlaklıkla göstermeye devam eder.
     */
    private fun pencereParlakligiAyarla(deger: Float): Boolean {
        return try {
            val pencere = window ?: return false
            val ayarlar = pencere.attributes
            ayarlar.screenBrightness = deger
            pencere.attributes = ayarlar
            true
        } catch (e: Exception) {
            false
        }
    }
}
