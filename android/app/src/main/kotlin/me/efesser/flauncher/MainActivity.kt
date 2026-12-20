/*
 * FLauncher
 * Copyright (C) 2021  Étienne Fesser
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

package me.efesser.flauncher

import android.Manifest
import android.content.Intent
import android.content.Intent.*
import android.content.pm.*
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.BitmapFactory
import android.graphics.drawable.Drawable
import android.media.tv.TvContract
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.os.UserHandle
import android.util.Log
import android.provider.Settings
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.EventChannel.EventSink
import io.flutter.plugin.common.EventChannel.StreamHandler
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.Serializable
import java.util.concurrent.ExecutorService
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.Executors

private const val METHOD_CHANNEL = "me.efesser.flauncher/method"
private const val EVENT_CHANNEL = "me.efesser.flauncher/event"
private const val WATCH_NEXT_PERMISSION = "android.permission.READ_TV_LISTINGS"
private const val WATCH_NEXT_PERMISSION_REQUEST = 1001
private const val WATCH_NEXT_MAX_PROGRAMS = 20

class MainActivity : FlutterActivity() {
    val launcherAppsCallbacks = ArrayList<LauncherApps.Callback>()

    // Rendering and encoding app images is slow: keep it off the platform thread
    private val imageExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    /** Paired Bluetooth devices, or null when they cannot be read (no adapter, or no permission on Android 12+). */
    private fun getPairedBluetoothDevices(): List<Map<String, Any>>? = try {
        val adapter = (getSystemService(BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        adapter?.bondedDevices?.map { device ->
            val type = when (device.bluetoothClass?.majorDeviceClass) {
                BluetoothClass.Device.Major.AUDIO_VIDEO -> "audio"
                BluetoothClass.Device.Major.PERIPHERAL -> "input"
                else -> "other"
            }
            mapOf(
                "name" to (device.name ?: device.address),
                "address" to device.address,
                "type" to type,
                "connected" to isBluetoothDeviceConnected(device)
            )
        }?.sortedBy { (it["name"] as String).lowercase() }
    } catch (e: SecurityException) {
        null
    }

    // There is no public API to read the connection state or to connect a paired device: the hidden methods are
    // called by reflection and may be refused by the system, in which case the device is shown as not connected.
    private fun isBluetoothDeviceConnected(device: BluetoothDevice): Boolean = try {
        device.javaClass.getMethod("isConnected").invoke(device) as Boolean
    } catch (e: Throwable) {
        false
    }

    /**
     * Asks the system to connect a paired device: first with the hidden BluetoothDevice.connect(), then through the
     * hidden connect(device) of the HID host, A2DP and headset profiles. Succeeds when any of them accepts the request;
     * the connection itself is established asynchronously.
     */
    private fun connectBluetoothDevice(address: String, result: MethodChannel.Result) {
        val adapter = (getSystemService(BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        val device = try {
            adapter?.bondedDevices?.firstOrNull { it.address == address }
        } catch (e: SecurityException) {
            null
        }
        if (adapter == null || device == null) {
            result.success(false)
            return
        }
        try {
            if (device.javaClass.getMethod("connect").invoke(device) as Boolean) {
                result.success(true)
                return
            }
        } catch (e: Throwable) {
            Log.w("FLauncher", "BluetoothDevice.connect() unavailable: $e")
        }
        val profiles = listOf(4 /* HID_HOST */, BluetoothProfile.A2DP, BluetoothProfile.HEADSET)
        val pending = AtomicInteger(profiles.size)
        val accepted = AtomicBoolean(false)
        val replied = AtomicBoolean(false)
        fun finish() {
            if (replied.compareAndSet(false, true)) {
                result.success(accepted.get())
            }
        }
        fun profileDone() {
            if (pending.decrementAndGet() == 0) finish()
        }
        for (profile in profiles) {
            val listener = object : BluetoothProfile.ServiceListener {
                override fun onServiceConnected(p: Int, proxy: BluetoothProfile) {
                    try {
                        if (proxy.javaClass.getMethod("connect", BluetoothDevice::class.java).invoke(proxy, device) as Boolean) {
                            accepted.set(true)
                        }
                    } catch (e: Throwable) {
                        Log.w("FLauncher", "Profile $p connect unavailable: $e")
                    } finally {
                        adapter.closeProfileProxy(p, proxy)
                        profileDone()
                    }
                }

                override fun onServiceDisconnected(p: Int) {}
            }
            try {
                if (!adapter.getProfileProxy(this, listener, profile)) profileDone()
            } catch (e: Throwable) {
                profileDone()
            }
        }
        // do not wait forever for profiles that never answer
        android.os.Handler(mainLooper).postDelayed({ finish() }, 5000)
    }

    /**
     * The "Remotes & accessories" screen (paired devices, connect, pair), which the TV settings of some vendors
     * (e.g. TCL) expose through this action. False when the TV does not have it.
     */
    private fun openAccessoriesSettings(): Boolean = try {
        startActivity(Intent("com.android.tv.settings.ACCESSORIES_CONNECTED_DEVICES").addFlags(FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }

    // Not every Android TV handles the standard Bluetooth action: fall back to the TV pairing screen, then to settings.
    private fun openBluetoothSettings(): Boolean {
        val candidates = listOf(
            Intent(Settings.ACTION_BLUETOOTH_SETTINGS),
            Intent("com.google.android.intent.action.CONNECT_INPUT"),
            Intent(Settings.ACTION_SETTINGS)
        )
        for (intent in candidates) {
            try {
                startActivity(intent)
                return true
            } catch (e: Exception) {
                // nothing handles this intent (ActivityNotFoundException): try the next one
            }
        }
        return false
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getApplications" -> result.success(getApplications())
                "getApplicationImages" -> getApplicationImages(call.arguments as List<String>, result)
                "applicationExists" -> result.success(applicationExists(call.arguments as String))
                "launchApp" -> result.success(launchApp(call.arguments as String))
                "openSettings" -> result.success(openSettings())
                "getPairedBluetoothDevices" -> result.success(getPairedBluetoothDevices())
                "connectBluetoothDevice" -> connectBluetoothDevice(call.arguments as String, result)
                "openAccessoriesSettings" -> result.success(openAccessoriesSettings())
                "openBluetoothSettings" -> result.success(openBluetoothSettings())
                "openAppInfo" -> result.success(openAppInfo(call.arguments as String))
                "uninstallApp" -> result.success(uninstallApp(call.arguments as String))
                "isDefaultLauncher" -> result.success(isDefaultLauncher())
                "checkForGetContentAvailability" -> result.success(checkForGetContentAvailability())
                "startAmbientMode" -> result.success(startAmbientMode())
                "hasWatchNextPermission" -> result.success(hasWatchNextPermission())
                "requestWatchNextPermission" -> requestWatchNextPermission(result)
                "getWatchNextPrograms" -> result.success(getWatchNextPrograms())
                "launchWatchNextProgram" -> result.success(launchWatchNextProgram(call.arguments as String))
                "loadImage" -> result.success(loadImage(call.arguments as String))
                "scaleImage" -> scaleImage(call.argument<ByteArray>("bytes")!!, call.argument<Int>("width")!!, call.argument<Int>("height")!!, result)
                else -> throw IllegalArgumentException()
            }
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(object : StreamHandler {
            lateinit var launcherAppsCallback: LauncherApps.Callback
            val launcherApps = getSystemService(LAUNCHER_APPS_SERVICE) as LauncherApps
            override fun onListen(arguments: Any?, events: EventSink) {
                launcherAppsCallback = object : LauncherApps.Callback() {
                    override fun onPackageRemoved(packageName: String, user: UserHandle) {
                        events.success(mapOf("action" to "PACKAGE_REMOVED", "packageName" to packageName))
                    }

                    override fun onPackageAdded(packageName: String, user: UserHandle) {
                        getApplication(packageName)
                            ?.let { events.success(mapOf("action" to "PACKAGE_ADDED", "activitiyInfo" to it)) }
                    }

                    override fun onPackageChanged(packageName: String, user: UserHandle) {
                        getApplication(packageName)
                            ?.let { events.success(mapOf("action" to "PACKAGE_CHANGED", "activitiyInfo" to it)) }
                    }

                    override fun onPackagesAvailable(packageNames: Array<out String>, user: UserHandle, replacing: Boolean) {
                        val applications = packageNames.map(::getApplication)
                        if (applications.isNotEmpty()) {
                            events.success(mapOf("action" to "PACKAGES_AVAILABLE", "activitiesInfo" to applications))
                        }
                    }

                    override fun onPackagesUnavailable(packageNames: Array<out String>, user: UserHandle, replacing: Boolean) {}
                }

                launcherAppsCallbacks.add(launcherAppsCallback)
                launcherApps.registerCallback(launcherAppsCallback)
            }

            override fun onCancel(arguments: Any?) {
                launcherApps.unregisterCallback(launcherAppsCallback)
                launcherAppsCallbacks.remove(launcherAppsCallback)
            }
        })
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var permissionRequestedAt = 0L

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == WATCH_NEXT_PERMISSION_REQUEST) {
            val granted = hasWatchNextPermission()
            // Denied and no dialog was (or can be) shown: the system will not ask again, or the firmware suppresses the
            // dialog. Nobody answers a dialog in under half a second. The only way left is the permissions of the app
            // in the system settings.
            val answeredInstantly = SystemClock.elapsedRealtime() - permissionRequestedAt < 500
            if (!granted && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                (answeredInstantly || !shouldShowRequestPermissionRationale(WATCH_NEXT_PERMISSION))) {
                openAppDetailsSettings()
            }
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    override fun onDestroy() {
        imageExecutor.shutdown()
        val launcherApps = getSystemService(LAUNCHER_APPS_SERVICE) as LauncherApps
        launcherAppsCallbacks.forEach(launcherApps::unregisterCallback)
        super.onDestroy()
    }

    private fun getApplications(): List<Map<String, Serializable?>> {
        val tvActivitiesInfo = queryIntentActivities(false)
        val nonTvActivitiesInfo = queryIntentActivities(true)
                .filter { nonTvActivityInfo -> !tvActivitiesInfo.any { tvActivityInfo -> tvActivityInfo.packageName == nonTvActivityInfo.packageName } }
        return tvActivitiesInfo.map { buildAppMetadata(it, false) } + nonTvActivitiesInfo.map { buildAppMetadata(it, true) }
    }

    /**
     * Banner and icon of the given packages, as PNG. Only the apps whose images are not known yet are requested, the
     * result is { packageName: { "banner": bytes?, "icon": bytes? } }.
     */
    private fun getApplicationImages(packageNames: List<String>, result: MethodChannel.Result) {
        imageExecutor.execute {
            try {
                val tvActivitiesInfo = queryIntentActivities(false)
                val nonTvActivitiesInfo = queryIntentActivities(true)
                    .filter { nonTvActivityInfo -> !tvActivitiesInfo.any { it.packageName == nonTvActivityInfo.packageName } }
                // the last activity of a package is the one getApplications() ends up keeping
                val activitiesByPackage = (tvActivitiesInfo + nonTvActivitiesInfo).groupBy { it.packageName }
                val images = HashMap<String, Map<String, ByteArray?>>()
                packageNames.forEach { packageName ->
                    activitiesByPackage[packageName]?.last()?.let { activityInfo ->
                        images[packageName] = mapOf(
                            "banner" to activityInfo.loadBanner(packageManager)?.let(::drawableToByteArray),
                            "icon" to activityInfo.loadIcon(packageManager)?.let(::drawableToByteArray),
                        )
                    }
                }
                runOnUiThread { result.success(images) }
            } catch (e: Exception) {
                runOnUiThread { result.error("IMAGES_ERROR", e.message, null) }
            }
        }
    }

    private fun getApplication(packageName: String): Map<String, Serializable?>? {
        return packageManager.getLeanbackLaunchIntentForPackage(packageName)
            ?.resolveActivityInfo(packageManager, 0)
            ?.let { buildAppMap(it, false) }
            ?: return packageManager.getLaunchIntentForPackage(packageName)
                ?.resolveActivityInfo(packageManager, 0)
                ?.let { buildAppMap(it, true) }
    }

    private fun applicationExists(packageName: String) = try {
        val flag = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            PackageManager.MATCH_UNINSTALLED_PACKAGES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_UNINSTALLED_PACKAGES
        }
        packageManager.getApplicationInfo(packageName, flag)
        true
    } catch (e: PackageManager.NameNotFoundException) {
        false
    }

    private fun queryIntentActivities(sideloaded: Boolean) = packageManager
            .queryIntentActivities(Intent(ACTION_MAIN, null)
                    .addCategory(if (sideloaded) CATEGORY_LAUNCHER else CATEGORY_LEANBACK_LAUNCHER), 0)
            .map(ResolveInfo::activityInfo)

    private fun buildAppMetadata(activityInfo: ActivityInfo, sideloaded: Boolean): Map<String, Serializable?> = mapOf(
            "name" to activityInfo.loadLabel(packageManager).toString(),
            "packageName" to activityInfo.packageName,
            "version" to packageManager.getPackageInfo(activityInfo.packageName, 0).versionName,
            "sideloaded" to sideloaded,
    )

    private fun buildAppMap(activityInfo: ActivityInfo, sideloaded: Boolean): Map<String, Serializable?> = buildAppMetadata(activityInfo, sideloaded) + mapOf<String, Serializable?>(
            "banner" to activityInfo.loadBanner(packageManager)?.let(::drawableToByteArray),
            "icon" to activityInfo.loadIcon(packageManager)?.let(::drawableToByteArray),
    )

    private fun launchApp(packageName: String) = try {
        val intent = packageManager.getLeanbackLaunchIntentForPackage(packageName)
                ?: packageManager.getLaunchIntentForPackage(packageName)
        startActivity(intent)
        true
    } catch (e: Exception) {
        false
    }

    private fun openSettings() = try {
        startActivity(Intent(Settings.ACTION_SETTINGS))
        true
    } catch (e: Exception) {
        false
    }

    private fun openAppInfo(packageName: String) = try {
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(Uri.fromParts("package", packageName, null))
                .let(::startActivity)
        true
    } catch (e: Exception) {
        false
    }

    private fun uninstallApp(packageName: String) = try {
        Intent(ACTION_DELETE)
                .setData(Uri.fromParts("package", packageName, null))
                .let(::startActivity)
        true
    } catch (e: Exception) {
        false
    }

    private fun checkForGetContentAvailability() = try {
        val intentActivities = packageManager.queryIntentActivities(Intent(ACTION_GET_CONTENT, null).setTypeAndNormalize("image/*"), 0)
        intentActivities.isNotEmpty()
    } catch (e: Exception) {
        false
    }

    private fun isDefaultLauncher() = try {
        val defaultLauncher = packageManager.resolveActivity(Intent(ACTION_MAIN).addCategory(CATEGORY_HOME), 0)
        defaultLauncher?.activityInfo?.packageName == packageName
    } catch (e: Exception) {
        false
    }

    private fun startAmbientMode() = try {
        Intent(ACTION_MAIN)
            .setClassName("com.android.systemui", "com.android.systemui.Somnambulator")
            .let(::startActivity)
        true
    } catch (e: Exception) {
        false
    }

    private fun openAppDetailsSettings() = try {
        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                .addFlags(FLAG_ACTIVITY_NEW_TASK))
    } catch (e: Exception) {
        // no settings screen to show
    }

    private fun hasWatchNextPermission() = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
        checkSelfPermission(WATCH_NEXT_PERMISSION) == PackageManager.PERMISSION_GRANTED

    private fun requestWatchNextPermission(result: MethodChannel.Result) {
        if (hasWatchNextPermission()) {
            result.success(true)
            return
        }
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        permissionRequestedAt = SystemClock.elapsedRealtime()
        requestPermissions(arrayOf(WATCH_NEXT_PERMISSION), WATCH_NEXT_PERMISSION_REQUEST)
    }

    private fun getWatchNextPrograms(): List<Map<String, Serializable?>> {
        if (!hasWatchNextPermission()) {
            return emptyList()
        }
        return try {
            // No projection on purpose: the season/episode columns do not exist on every Android version
            contentResolver.query(
                TvContract.WatchNextPrograms.CONTENT_URI,
                null,
                null,
                null,
                "${TvContract.WatchNextPrograms.COLUMN_LAST_ENGAGEMENT_TIME_UTC_MILLIS} DESC"
            )?.use { cursor ->
                fun string(column: String) = cursor.getColumnIndex(column).takeIf { it >= 0 }?.let(cursor::getString)
                fun long(column: String) = cursor.getColumnIndex(column).takeIf { it >= 0 }?.let(cursor::getLong) ?: 0L

                val programs = ArrayList<Map<String, Serializable?>>()
                while (cursor.moveToNext() && programs.size < WATCH_NEXT_MAX_PROGRAMS) {
                    val intentUri = string(TvContract.WatchNextPrograms.COLUMN_INTENT_URI) ?: continue
                    programs.add(mapOf(
                        "id" to long(TvContract.WatchNextPrograms._ID),
                        "packageName" to string(TvContract.WatchNextPrograms.COLUMN_PACKAGE_NAME),
                        "title" to string(TvContract.WatchNextPrograms.COLUMN_TITLE),
                        // prefer the landscape thumbnail, fall back to poster art
                        "imageUri" to (string(TvContract.WatchNextPrograms.COLUMN_THUMBNAIL_URI)
                            ?: string(TvContract.WatchNextPrograms.COLUMN_POSTER_ART_URI)),
                        "intentUri" to intentUri,
                        "playbackPositionMillis" to long(TvContract.WatchNextPrograms.COLUMN_LAST_PLAYBACK_POSITION_MILLIS),
                        "durationMillis" to long(TvContract.WatchNextPrograms.COLUMN_DURATION_MILLIS),
                        "season" to string("season_display_number"),
                        "episode" to string("episode_display_number"),
                    ))
                }
                programs
            } ?: emptyList()
        } catch (e: Exception) {
            Log.w("FLauncher", "Unable to read Watch Next programs", e)
            emptyList()
        }
    }

    private fun launchWatchNextProgram(intentUri: String) = try {
        val intent = Intent.parseUri(intentUri, URI_INTENT_SCHEME)
        // the URI comes from another app: never let it target components that are not exported
        intent.selector = null
        startActivity(intent)
        true
    } catch (e: Exception) {
        false
    }

    private fun loadImage(uri: String): ByteArray? = try {
        contentResolver.openInputStream(Uri.parse(uri))?.use { it.readBytes() }
    } catch (e: Exception) {
        null
    }

    /**
     * Scales the image down so that it covers exactly width x height, centre-cropping what overflows. Never upscales:
     * returns null when the image is not larger than that or cannot be decoded, the caller then keeps the original.
     */
    private fun scaleImage(bytes: ByteArray, width: Int, height: Int, result: MethodChannel.Result) {
        imageExecutor.execute {
            val scaled: ByteArray? = try {
                scaleImageToCover(bytes, width, height)
            } catch (e: Throwable) {
                null
            }
            runOnUiThread { result.success(scaled) }
        }
    }

    private fun scaleImageToCover(bytes: ByteArray, width: Int, height: Int): ByteArray? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val sourceWidth = bounds.outWidth
        val sourceHeight = bounds.outHeight
        if (sourceWidth <= 0 || sourceHeight <= 0 || width <= 0 || height <= 0) {
            return null
        }
        val scale = Math.max(width.toFloat() / sourceWidth, height.toFloat() / sourceHeight)
        if (scale >= 1f) {
            return null
        }
        val scaledWidth = Math.max(width, Math.ceil((sourceWidth * scale).toDouble()).toInt())
        val scaledHeight = Math.max(height, Math.ceil((sourceHeight * scale).toDouble()).toInt())

        // let the decoder skip pixels in powers of two, then finish with an exact (filtered) resize
        var sampleSize = 1
        while (sourceWidth / (sampleSize * 2) >= scaledWidth && sourceHeight / (sampleSize * 2) >= scaledHeight) {
            sampleSize *= 2
        }
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sampleSize })
                ?: return null
        val resized = Bitmap.createScaledBitmap(decoded, scaledWidth, scaledHeight, true)
        val cropped = Bitmap.createBitmap(resized, (scaledWidth - width) / 2, (scaledHeight - height) / 2, width, height)
        val stream = ByteArrayOutputStream()
        if (cropped.hasAlpha()) {
            cropped.compress(Bitmap.CompressFormat.PNG, 100, stream)
        } else {
            cropped.compress(Bitmap.CompressFormat.JPEG, 92, stream)
        }
        if (resized !== decoded) decoded.recycle()
        if (cropped !== resized) resized.recycle()
        cropped.recycle()
        return stream.toByteArray()
    }

    private fun drawableToByteArray(drawable: Drawable): ByteArray? {
        if (drawable.intrinsicWidth <= 0 || drawable.intrinsicHeight <= 0) {
            return null
        }

        fun drawableToBitmap(drawable: Drawable): Bitmap {
            val bitmap = Bitmap.createBitmap(drawable.intrinsicWidth, drawable.intrinsicHeight, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            drawable.setBounds(0, 0, canvas.width, canvas.height)
            drawable.draw(canvas)
            return bitmap
        }

        val bitmap = drawableToBitmap(drawable)
        val stream = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
        return stream.toByteArray()
    }
}
