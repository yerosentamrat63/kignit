package com.kignit.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

/** Own subclass so the manifest entry cannot clash with a plugin's FileProvider. */
class UpdateFileProvider : FileProvider()

/** Android side of installing a Kignit APK downloaded from GitHub Releases. */
class AppUpdater(private val activity: Activity) {
    private val updateDir = File(activity.cacheDir, "updates")

    fun appInfo(): Map<String, Any> = mapOf(
        "versionName" to
            (activity.packageManager.getPackageInfo(activity.packageName, 0).versionName ?: "0"),
        "abis" to Build.SUPPORTED_ABIS.toList(),
        "updateDir" to updateDir.absolutePath
    )

    /** Opens Android's install prompt, or the permission page if not yet allowed. */
    fun install(path: String): String {
        val apk = File(path)
        require(apk.canonicalFile.parentFile == updateDir.canonicalFile) { "Unexpected APK path" }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !activity.packageManager.canRequestPackageInstalls()
        ) {
            activity.startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${activity.packageName}")
                )
            )
            return "needs_permission"
        }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", apk)
        activity.startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        )
        return "started"
    }
}
