package com.katibu.glycosport.garmin

import android.content.Context
import com.katibu.glycosport.BuildConfig
import com.garmin.android.connectiq.ConnectIQ
import com.garmin.android.connectiq.IQApp
import com.garmin.android.connectiq.IQDevice
import com.katibu.glycosport.core.FreshnessPolicy
import com.katibu.glycosport.core.GarminPayload
import com.katibu.glycosport.core.AppLanguage
import com.katibu.glycosport.core.GlucoseReading
import com.katibu.glycosport.core.Preferences
import com.katibu.glycosport.sessions.ActivityLog
import com.katibu.glycosport.source.CloudSync
import com.katibu.glycosport.source.ReadingRepository
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * Sends readings to the existing Connect IQ Data Field and Glance through
 * Garmin Connect Mobile, over Bluetooth: no Internet needed. Same app UUIDs
 * and message as the iPhone (ios/App/Glycosport/GarminBridge.swift).
 */
class GarminBridge private constructor(private val context: Context) {
    enum class State { STARTING, READY, NO_WATCH, SENT, ERROR }

    private val _state = MutableStateFlow(State.STARTING)
    private val _detail = MutableStateFlow<String?>(null)
    val state: StateFlow<State> = _state.asStateFlow()
    val detail: StateFlow<String?> = _detail.asStateFlow()

    private val connectIQ = ConnectIQ.getInstance(context, ConnectIQ.IQConnectType.WIRELESS)
    private val apps = listOf(IQApp(DATA_FIELD_ID), IQApp(GLANCE_ID))
    private var ready = false
    private var pending: GlucoseReading? = null
    private val registered = mutableSetOf<Long>()
    // A message to a watch app that is not open waits on the watch, and once that store is full the
    // watch accepts nothing more from the phone. So an app only gets messages while it is open and
    // asking: the Data Field during an activity, the glance on screen. Same rule as iOS.
    @Volatile private var dataFieldAskedAt = 0L
    @Volatile private var glanceAskedAt = 0L
    private var demo = false

    private fun isListening(app: IQApp): Boolean {
        val now = System.currentTimeMillis()
        return if (app.applicationId == GLANCE_ID) now - glanceAskedAt < 60_000 else now - dataFieldAskedAt < 180_000
    }

    init { start() }

    /** Debug builds only: the watch as it looks when everything works, for emulator screenshots (no Garmin Connect there). */
    fun demoConnect() {
        if (!BuildConfig.DEBUG) return
        demo = true
        _state.value = State.SENT
        _detail.value = null   // the emulator's "not installed" error can land before this call
    }

    /** Also called again after a failed start (Garmin Connect updating at boot, for example). */
    private fun start() {
        _state.value = State.STARTING
        connectIQ.initialize(context, false, object : ConnectIQ.ConnectIQListener {
            override fun onSdkReady() {
                ready = true
                registerDevices()
                pending?.let { send(it) }
                pending = null
            }

            override fun onInitializeError(status: ConnectIQ.IQSdkErrorStatus) {
                if (demo) return
                _state.value = State.ERROR
                _detail.value = "Garmin Connect: $status"
            }

            override fun onSdkShutDown() {
                ready = false
                registered.clear()
            }
        })
    }

    private fun devices(): List<IQDevice> =
        runCatching { connectIQ.knownDevices.orEmpty() }.getOrElse {
            _detail.value = "Garmin Connect no disponible"
            emptyList()
        }

    /** Registers watches not seen yet: a watch paired later is picked up on the next send. */
    private fun registerDevices() {
        val known = devices()
        _state.value = if (known.isEmpty()) State.NO_WATCH else State.READY
        for (device in known) {
            if (!registered.add(device.deviceIdentifier)) continue
            runCatching {
                connectIQ.registerForDeviceEvents(device) { _, status ->
                    _detail.value = "${device.friendlyName}: $status"
                }
                for (app in apps) {
                    connectIQ.registerForAppEvents(device, app) { _, from, messages, _ ->
                        messages.forEach { handleMessage(from, it) }
                    }
                }
            }
        }
    }

    /** Same commands as on iOS: refresh, activity telemetry and quick entries. */
    private fun handleMessage(from: IQApp, message: Any?) {
        val payload = message as? Map<*, *> ?: return
        if ((payload["v"] as? Number)?.toInt() != 1) return
        val now = System.currentTimeMillis()
        if (from.applicationId.equals(DATA_FIELD_ID, ignoreCase = true) || payload["source"] == "datafield") {
            dataFieldAskedAt = now
        } else if (payload["cmd"] == "refresh" && payload["source"] != "background") {
            // The glance's background refresh only wakes this app; it is not answered.
            glanceAskedAt = now
        }
        when (payload["cmd"]) {
            "refresh" -> answerRefresh()
            "activity" -> ActivityLog.get(context).append(payload, ReadingRepository.get(context).latest.value)
            "intervention" -> ActivityLog.get(context).addGarminIntervention(payload)
        }
    }

    /** The watch asked: answer with what this phone has, after reading the cloud when that is the source. */
    private fun answerRefresh() {
        CloudSync.refresh(context) { ReadingRepository.get(context).latest.value?.let { send(it) } }
    }

    fun send(reading: GlucoseReading) {
        if (!ready) {
            pending = reading
            if (_state.value == State.ERROR) runCatching { connectIQ.shutdown(context) }.also { start() }
            return
        }
        registerDevices()
        val now = System.currentTimeMillis() / 1000
        // Same rule as the iPhone: a stale reading is not sent as current.
        if (!FreshnessPolicy.isDisplayable(reading.sourceTimestamp, now)) return
        val preferences = Preferences.get(context)
        val payload = GarminPayload.build(
            preferences.displayed(reading), now, AppLanguage.resolved(),
            preferences.targetLow.value, preferences.targetHigh.value,
        )
        val connected = devices().filter {
            runCatching { connectIQ.getDeviceStatus(it) == IQDevice.IQDeviceStatus.CONNECTED }.getOrDefault(false)
        }
        if (connected.isEmpty()) {
            _state.value = State.NO_WATCH
            return
        }
        val listening = apps.filter(::isListening)
        if (listening.isEmpty()) return
        for (device in connected) {
            for (app in listening) {
                runCatching {
                    connectIQ.sendMessage(device, app, payload) { _, _, status ->
                        if (status == ConnectIQ.IQMessageStatus.SUCCESS) {
                            _state.value = State.SENT
                            _detail.value = null
                        } else if (_state.value != State.SENT) {
                            _detail.value = "Enviament: $status"
                        }
                    }
                }.onFailure { _detail.value = "Enviament: ${it.javaClass.simpleName}" }
            }
        }
    }

    companion object {
        // Connect IQ app UUIDs, identical to the iPhone.
        const val DATA_FIELD_ID = "3e74eb5a-e908-43ac-a501-6ffbe9d2eeb1"
        const val GLANCE_ID = "db5bfba7-6181-4712-8390-173d06dc5aec"

        @Volatile private var instance: GarminBridge? = null

        fun get(context: Context): GarminBridge =
            instance ?: synchronized(this) {
                instance ?: GarminBridge(context.applicationContext).also { instance = it }
            }
    }
}
