package com.anxcye.anx_reader

import android.app.Activity
import android.os.Build
import android.view.View
import java.lang.reflect.Method

/**
 * Reflection-based E-ink EPD helper with zero vendor SDK binary dependency.
 * Safely probes known E-ink device controllers (e.g. Onyx/Boox EpdController)
 * and falls back cleanly when unsupported so Flutter can run software refresh.
 */
object EInkRefreshHelper {

    private val knownEInkVendors = listOf(
        "onyx",
        "boox",
        "bigme",
        "hisense",
        "boyue",
        "meebook",
        "likebook",
        "hanvon",
        "supernote",
        "ireader",
        "dasung",
        "pocketbook",
        "kobo",
        "tolino",
        "ratta",
        "moaan",
        "xiaomi_ink",
        "jdread",
        "kindle",
    )

    @Volatile
    private var probed = false

    @Volatile
    private var detectedDriver: String = "none"

    private var onyxInvalidateMethod: Method? = null
    private var onyxRepaintMethod: Method? = null
    private var onyxGcUpdateMode: Any? = null

    private fun ensureProbed() {
        if (probed) return
        synchronized(this) {
            if (probed) return
            try {
                val epdClass = Class.forName("com.onyx.android.sdk.api.device.epd.EpdController")
                val updateModeClass = Class.forName("com.onyx.android.sdk.api.device.epd.UpdateMode")
                val enumConstants = updateModeClass.enumConstants
                val gcMode = enumConstants?.firstOrNull { (it as? Enum<*>)?.name == "GC" }
                    ?: enumConstants?.firstOrNull { (it as? Enum<*>)?.name == "GC16" }

                if (gcMode != null) {
                    onyxGcUpdateMode = gcMode
                    onyxInvalidateMethod = runCatching {
                        epdClass.getMethod("invalidate", View::class.java, updateModeClass)
                    }.getOrNull()
                    onyxRepaintMethod = runCatching {
                        epdClass.getMethod("repaintEveryThing", updateModeClass)
                    }.getOrNull()
                    if (onyxInvalidateMethod != null || onyxRepaintMethod != null) {
                        detectedDriver = "onyx_epd"
                    }
                }
            } catch (_: Throwable) {
                // Not an Onyx/Boox device or SDK class unavailable.
            }
            probed = true
        }
    }

    fun getDeviceInfo(): Map<String, Any> {
        ensureProbed()
        val manufacturer = Build.MANUFACTURER ?: ""
        val brand = Build.BRAND ?: ""
        val model = Build.MODEL ?: ""
        val device = Build.DEVICE ?: ""
        val fingerprint = "$manufacturer $brand $model $device".lowercase()
        val isLikelyEInk = detectedDriver != "none" ||
            knownEInkVendors.any { vendor -> fingerprint.contains(vendor) }

        return hashMapOf(
            "manufacturer" to manufacturer,
            "brand" to brand,
            "model" to model,
            "device" to device,
            "isLikelyEInk" to isLikelyEInk,
            "nativeDriver" to detectedDriver,
        )
    }

    fun triggerFullRefresh(activity: Activity): Map<String, Any> {
        ensureProbed()
        val driver = detectedDriver
        if (driver == "onyx_epd" && onyxGcUpdateMode != null) {
            val handled = try {
                val decorView = activity.window?.decorView
                when {
                    decorView != null && onyxInvalidateMethod != null -> {
                        onyxInvalidateMethod!!.invoke(null, decorView, onyxGcUpdateMode)
                        true
                    }
                    onyxRepaintMethod != null -> {
                        onyxRepaintMethod!!.invoke(null, onyxGcUpdateMode)
                        true
                    }
                    else -> false
                }
            } catch (_: Throwable) {
                false
            }
            if (handled) {
                return hashMapOf(
                    "handled" to true,
                    "driver" to driver,
                )
            }
        }
        return hashMapOf(
            "handled" to false,
            "driver" to driver,
        )
    }
}
