package com.vasundharasolutions.upwatch.flutter

import com.vasundharasolutions.upwatch.InternalUpwatchApi
import com.vasundharasolutions.upwatch.Upwatch
import io.flutter.embedding.engine.plugins.FlutterPlugin
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Android side of upwatch_flutter. The Upwatch Android SDK starts by itself before the Flutter
 * engine, from the app's manifest meta-data (`com.vasundharasolutions.upwatch.dsn`); this library's
 * manifest adds `framework` / `framework_version`, so the SDK reports the Flutter package. This
 * class forwards the Dart side's calls to the SDK.
 */
@OptIn(InternalUpwatchApi::class)
class UpwatchFlutterPlugin : FlutterPlugin, UpwatchHostApi {
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        UpwatchHostApi.setUp(binding.binaryMessenger, this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        UpwatchHostApi.setUp(binding.binaryMessenger, null)
    }

    override fun isEnabled(): Boolean = Upwatch.isEnabled()

    override fun isIntegrationEnabled(name: String): Boolean = Upwatch.isIntegrationEnabled(name)

    override fun setDartOptions(options: DartOptions) {
        dartOptions = options
    }

    override fun dartOptions(): DartOptions? = dartOptions

    override fun addExternalIntegration(name: String) = Upwatch.addExternalIntegration(name)

    // Upwatch.captureEvent returns when the event is on disk, so the Dart future completes after that.
    override fun captureEvent(event: DartEvent): String? = Upwatch.captureEvent(DartEvents.event(event))

    override fun setUser(user: DartUser?) = Upwatch.setUser(user?.let(DartEvents::user))

    override fun setTag(key: String, value: String) = Upwatch.setTag(key, value)

    override fun removeTag(key: String) = Upwatch.removeTag(key)

    override fun setExtra(key: String, value: Any?) = Upwatch.setExtra(key, value)

    override fun removeExtra(key: String) = Upwatch.removeExtra(key)

    override fun setContext(name: String, value: Map<String, Any?>?) = Upwatch.setContext(name, value)

    override fun setScreen(name: String?) = Upwatch.setScreen(name)

    override fun addBreadcrumb(breadcrumb: DartBreadcrumb) = Upwatch.addBreadcrumb(DartEvents.breadcrumb(breadcrumb))

    override fun setConsent(granted: Boolean) = Upwatch.setConsent(granted)

    // Upwatch.flush blocks: never on the main thread.
    override suspend fun flush(timeoutMillis: Long): Boolean =
        withContext(Dispatchers.IO) { Upwatch.flush(timeoutMillis) }

    override fun installId(): String? = Upwatch.installId()

    private companion object {
        /** From the last `Upwatch.init`; the isolates of every engine share the process. */
        @Volatile
        var dartOptions: DartOptions? = null
    }
}
