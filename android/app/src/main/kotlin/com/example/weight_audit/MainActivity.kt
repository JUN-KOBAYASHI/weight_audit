package com.example.weight_audit

import android.content.Intent
import android.net.Uri
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit

class MainActivity : FlutterFragmentActivity() {

    private val channelName = "weight_audit/health"
    private val hcPackage = "com.google.android.apps.healthdata"

    private val readWeight = HealthPermission.getReadPermission(WeightRecord::class)
    private val readHistory = HealthPermission.PERMISSION_READ_HEALTH_DATA_HISTORY
    private val permissions = setOf(readWeight, readHistory)

    private var pendingPermissionResult: MethodChannel.Result? = null

    // Health Connect の権限リクエスト（FragmentActivity なので ActivityResult API が使える）
    private val permissionLauncher = registerForActivityResult(
        PermissionController.createRequestPermissionResultContract()
    ) { granted: Set<String> ->
        pendingPermissionResult?.success(permissionMap(granted))
        pendingPermissionResult = null
    }

    private val client by lazy { HealthConnectClient.getOrCreate(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sdkStatus" -> result.success(sdkStatus())

                    "openInstall" -> {
                        val uri = Uri.parse(
                            "market://details?id=$hcPackage&url=healthconnect%3A%2F%2Fonboarding"
                        )
                        startActivity(Intent(Intent.ACTION_VIEW, uri).setPackage("com.android.vending"))
                        result.success(null)
                    }

                    "grantedPermissions" -> lifecycleScope.launch {
                        try {
                            val granted = client.permissionController.getGrantedPermissions()
                            result.success(permissionMap(granted))
                        } catch (e: Exception) {
                            result.error("PERMISSION_CHECK_FAILED", e.message, e.toString())
                        }
                    }

                    "requestPermissions" -> {
                        if (pendingPermissionResult != null) {
                            result.error("BUSY", "権限リクエスト処理中です", null)
                        } else {
                            pendingPermissionResult = result
                            permissionLauncher.launch(permissions)
                        }
                    }

                    "readWeights" -> {
                        // days: null なら全期間（履歴権限が無い場合は直近30日分のみ返る）
                        val days = call.argument<Int>("days")
                        lifecycleScope.launch {
                            try {
                                result.success(readWeights(days))
                            } catch (e: SecurityException) {
                                result.error("NO_PERMISSION", "体重の読み取り権限がありません", e.toString())
                            } catch (e: Exception) {
                                result.error("READ_FAILED", e.message, e.toString())
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun sdkStatus(): String =
        when (HealthConnectClient.getSdkStatus(this, hcPackage)) {
            HealthConnectClient.SDK_AVAILABLE -> "AVAILABLE"
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "UPDATE_REQUIRED"
            else -> "UNAVAILABLE"
        }

    private fun permissionMap(granted: Set<String>) = mapOf(
        "weight" to granted.contains(readWeight),
        "history" to granted.contains(readHistory),
    )

    private suspend fun readWeights(days: Int?): List<Map<String, Any?>> {
        val start = if (days == null) Instant.EPOCH
        else Instant.now().minus(days.toLong(), ChronoUnit.DAYS)

        val out = mutableListOf<Map<String, Any?>>()
        var pageToken: String? = null
        do {
            val response = client.readRecords(
                ReadRecordsRequest(
                    recordType = WeightRecord::class,
                    timeRangeFilter = TimeRangeFilter.after(start),
                    ascendingOrder = false,
                    pageSize = 1000,
                    pageToken = pageToken,
                )
            )
            response.records.forEach { out.add(toMap(it)) }
            pageToken = response.pageToken
        } while (!pageToken.isNullOrEmpty())
        return out
    }

    private fun toMap(r: WeightRecord): Map<String, Any?> {
        val zone = ZoneId.systemDefault()
        val m = r.metadata
        val localTime = r.zoneOffset?.let { r.time.atOffset(it).toLocalDateTime() }
            ?: r.time.atZone(zone).toLocalDateTime()
        return mapOf(
            "id" to m.id,
            "weightKg" to r.weight.inKilograms,
            "timeLocal" to localTime.toString().replace('T', ' '),
            "timeUtc" to r.time.toString(),
            "zoneOffset" to r.zoneOffset?.toString(),
            "lastModifiedLocal" to m.lastModifiedTime.atZone(zone).toLocalDateTime().toString().replace('T', ' '),
            "lastModifiedUtc" to m.lastModifiedTime.toString(),
            "dataOrigin" to m.dataOrigin.packageName,
            "recordingMethod" to recordingMethodName(m.recordingMethod),
            "clientRecordId" to m.clientRecordId,
            "clientRecordVersion" to m.clientRecordVersion,
            "deviceType" to m.device?.let { deviceTypeName(it.type) },
            "manufacturer" to m.device?.manufacturer,
            "model" to m.device?.model,
        )
    }

    private fun recordingMethodName(v: Int): String = when (v) {
        Metadata.RECORDING_METHOD_AUTOMATICALLY_RECORDED -> "AUTOMATICALLY_RECORDED"
        Metadata.RECORDING_METHOD_ACTIVELY_RECORDED -> "ACTIVELY_RECORDED"
        Metadata.RECORDING_METHOD_MANUAL_ENTRY -> "MANUAL_ENTRY"
        else -> "UNKNOWN"
    }

    private fun deviceTypeName(v: Int): String = when (v) {
        Device.TYPE_WATCH -> "WATCH"
        Device.TYPE_PHONE -> "PHONE"
        Device.TYPE_SCALE -> "SCALE"
        Device.TYPE_RING -> "RING"
        Device.TYPE_HEAD_MOUNTED -> "HEAD_MOUNTED"
        Device.TYPE_FITNESS_BAND -> "FITNESS_BAND"
        Device.TYPE_CHEST_STRAP -> "CHEST_STRAP"
        Device.TYPE_SMART_DISPLAY -> "SMART_DISPLAY"
        else -> "UNKNOWN($v)"
    }
}
