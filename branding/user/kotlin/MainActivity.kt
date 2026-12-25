package sa.haraj.haraj_saudi_app

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * يبدّل أيقونة التطبيق واسمه على شاشة الجوال بين الأشكال المدمجة في هذه النسخة (Look1..Look6)،
 * بتفعيل مدخل وإيقاف غيره. أندرويد يغلق الشاشة المفتوحة من المدخل الموقوف، فلا يتم إلا والتطبيق في الخلفية.
 */
class MainActivity : FlutterActivity() {
    private val slots = 1..6
    private var stopped = false

    /** فتح التطبيق شاشة خارجية (الكاميرا، صفحة الدفع): سيعود إليه المستخدم فلا يُغلق. */
    private var awaiting = false

    private val main get() = ComponentName(packageName, MainActivity::class.java.name)
    private fun look(slot: Int) = ComponentName(packageName, "sa.haraj.haraj_saudi_app.Look$slot")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "haraj/launcher").setMethodCallHandler { call, result ->
            if (call.method == "use") {
                result.success(use(call.argument<Int>("slot") ?: 0, call.argument<String>("rev") ?: ""))
            } else {
                result.notImplemented()
            }
        }
    }

    // إعدادات Flutter في المدخل الأساسي تُقرأ حتى وهو موقوف.
    override fun getMetaData(): Bundle? = packageManager.getActivityInfo(main, PackageManager.GET_META_DATA or PackageManager.MATCH_DISABLED_COMPONENTS).metaData

    override fun onStart() {
        super.onStart()
        stopped = false
        awaiting = false
    }

    override fun onStop() {
        super.onStop()
        stopped = true
    }

    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        awaiting = true
        super.startActivityForResult(intent, requestCode, options)
    }

    private fun enabled(name: ComponentName) = packageManager.getComponentEnabledSetting(name) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED

    private fun set(name: ComponentName, state: Int) {
        if (packageManager.getComponentEnabledSetting(name) != state) {
            packageManager.setComponentEnabledSetting(name, state, PackageManager.DONT_KILL_APP)
        }
    }

    private fun use(wanted: Int, rev: String): Boolean {
        if (!stopped || awaiting) return false
        return try {
            // الشكل المطلوب ليس في هذه النسخة (أو تغيرت صورته بعدها): تبقى الأيقونة الأساسية حتى التحديث.
            val slot = if (wanted in slots && rev.isNotEmpty() && revOf(wanted) == rev) wanted else 0
            // المدخل الجديد يُفعّل قبل إيقاف القديم، فلا يبقى التطبيق بلا أيقونة لحظة.
            if (slot > 0) set(look(slot), PackageManager.COMPONENT_ENABLED_STATE_ENABLED) else set(main, PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
            for (s in slots) if (s != slot && enabled(look(s))) set(look(s), PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
            if (slot > 0) set(main, PackageManager.COMPONENT_ENABLED_STATE_DISABLED)
            slot == wanted
        } catch (e: Exception) {
            set(main, PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
            false
        }
    }

    private fun revOf(slot: Int): String =
        packageManager.getActivityInfo(look(slot), PackageManager.GET_META_DATA or PackageManager.MATCH_DISABLED_COMPONENTS).metaData?.getString("look_rev") ?: ""
}
