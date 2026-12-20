package com.samirhaysam.daftaraleish

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterFragmentActivity() {
    private val installerChannelName = "daftar_al_eish/installer"
    private val platformChannelName = "daftar_al_eish/platform"
    private val pickContactRequestCode = 4021

    private var pendingContactResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, installerChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallPackages" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            result.success(packageManager.canRequestPackageInstalls())
                        } else {
                            result.success(true)
                        }
                    }

                    "openInstallSettings" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val intent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                ).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(intent)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_ERROR", e.message, null)
                        }
                    }

                    "installApk" -> {
                        val filePath = call.argument<String>("path")
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_PATH", "APK path is empty", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val file = File(filePath)
                            if (!file.exists()) {
                                result.error("FILE_NOT_FOUND", "APK file does not exist: $filePath", null)
                                return@setMethodCallHandler
                            }

                            val apkUri: Uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.updateprovider",
                                file
                            )

                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(apkUri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, platformChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickContact" -> {
                        if (pendingContactResult != null) {
                            result.error("BUSY", "Contact picker is already open", null)
                            return@setMethodCallHandler
                        }
                        try {
                            pendingContactResult = result
                            val intent = Intent(
                                Intent.ACTION_PICK,
                                ContactsContract.CommonDataKinds.Phone.CONTENT_URI
                            )
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, pickContactRequestCode)
                        } catch (e: Exception) {
                            pendingContactResult = null
                            result.error("PICKER_ERROR", e.message, null)
                        }
                    }

                    "openWhatsApp" -> {
                        val phone = call.argument<String>("phone") ?: ""
                        val message = call.argument<String>("message") ?: ""
                        if (phone.isBlank()) {
                            result.error("INVALID_PHONE", "Phone number is empty", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val encodedMsg = Uri.encode(message)
                            val waUri = Uri.parse("https://api.whatsapp.com/send?phone=$phone&text=$encodedMsg")

                            // Prefer regular WhatsApp, then WhatsApp Business, then generic browser/chooser
                            val preferredPackages = listOf("com.whatsapp", "com.whatsapp.w4b")
                            var launched = false
                            for (pkg in preferredPackages) {
                                val pkgIntent = Intent(Intent.ACTION_VIEW, waUri).apply {
                                    setPackage(pkg)
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                if (pkgIntent.resolveActivity(packageManager) != null) {
                                    startActivity(pkgIntent)
                                    launched = true
                                    break
                                }
                            }
                            if (!launched) {
                                val fallback = Intent(Intent.ACTION_VIEW, waUri).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(fallback)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("WHATSAPP_ERROR", e.message, null)
                        }
                    }

                    "shareFileToWhatsApp" -> {
                        val phone = call.argument<String>("phone") ?: ""
                        val filePath = call.argument<String>("path") ?: ""
                        val mimeType = call.argument<String>("mimeType") ?: "image/png"
                        val caption = call.argument<String>("caption") ?: ""

                        try {
                            val file = File(filePath)
                            if (!file.exists()) {
                                result.error("FILE_NOT_FOUND", "Receipt file not found", null)
                                return@setMethodCallHandler
                            }

                            val uri: Uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.updateprovider",
                                file
                            )

                            val preferredPackages = listOf("com.whatsapp", "com.whatsapp.w4b")
                            var launched = false
                            for (pkg in preferredPackages) {
                                val waIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = mimeType
                                    setPackage(pkg)
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    if (caption.isNotBlank()) {
                                        putExtra(Intent.EXTRA_TEXT, caption)
                                    }
                                    if (phone.isNotBlank()) {
                                        putExtra("jid", "$phone@s.whatsapp.net")
                                    }
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                if (waIntent.resolveActivity(packageManager) != null) {
                                    startActivity(waIntent)
                                    launched = true
                                    break
                                }
                            }
                            result.success(launched)
                        } catch (e: Exception) {
                            result.error("WHATSAPP_SHARE_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == pickContactRequestCode) {
            val cb = pendingContactResult
            pendingContactResult = null
            if (cb == null) return

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                cb.success(null)
                return
            }

            try {
                val contactUri = data.data!!
                val projection = arrayOf(
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                    ContactsContract.CommonDataKinds.Phone.NUMBER
                )
                contentResolver.query(contactUri, projection, null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val nameIdx = cursor.getColumnIndex(
                            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME
                        )
                        val numIdx = cursor.getColumnIndex(
                            ContactsContract.CommonDataKinds.Phone.NUMBER
                        )
                        val name = if (nameIdx >= 0) cursor.getString(nameIdx) ?: "" else ""
                        val number = if (numIdx >= 0) cursor.getString(numIdx) ?: "" else ""
                        cb.success(mapOf("name" to name.trim(), "phone" to number.trim()))
                    } else {
                        cb.success(null)
                    }
                } ?: cb.success(null)
            } catch (e: Exception) {
                cb.error("READ_CONTACT_ERROR", e.message, null)
            }
        }
    }
}
