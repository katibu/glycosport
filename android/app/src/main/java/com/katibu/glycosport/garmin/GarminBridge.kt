package com.katibu.glycosport.garmin

import android.content.Context
import com.garmin.android.connectiq.ConnectIQ
import com.garmin.android.connectiq.IQApp
import com.garmin.android.connectiq.IQDevice
import com.katibu.glycosport.core.FreshnessPolicy
import com.katibu.glycosport.core.GarminPayload
import com.katibu.glycosport.core.GlucoseReading
import com.katibu.glycosport.source.ReadingRepository
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.Locale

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

    init {
        connectIQ.initialize(context, false, object : ConnectIQ.ConnectIQListener {
            override fun onSdkReady() {
                ready = true
                registerDevices()
                pending?.let { send(it) }
                pending = null
            }

            override fun onInitializeError(status: ConnectIQ.IQSdkErrorStatus) {
                _state.value = State.ERROR
                _detail.value = "Garmin Connect: $status"
            }

            override fun onSdkShutDown() {
                ready = false
            }
        })
    }

    private fun devices(): List<IQDevice> =
        runCatching { connectIQ.knownDevices.orEmpty() }.getOrElse {
            _detail.value = "Garmin Connect no disponible"
            emptyList()
        }

    private fun registerDevices() {
        val known = devices()
        _state.value = if (known.isEmpty()) State.NO_WATCH else State.READY
        for (device in known) {
            runCatching {
                connectIQ.registerForDeviceEvents(device) { _, status ->
                    _detail.value = "${device.friendlyName}: $status"
                }
                for (app in apps) {
                    connectIQ.registerForAppEvents(device, app) { _, _, messages, _ ->
                        if (messages.any(::isRefreshRequest)) answerRefresh()
                    }
                }
            }
        }
    }

    private fun isRefreshRequest(message: Any?): Boolean =
        (message as? Map<*, *>)?.get("cmd") == "refresh"

    /** The watch asked: answer with what this phone already has. */
    private fun answerRefresh() {
        ReadingRepository.get(context).latest.value?.let { send(it) }
    }

    fun send(reading: GlucoseReading) {
        if (!ready) {
            pending = reading
            return
        }
        val now = System.currentTimeMillis() / 1000
        // Same rule as the iPhone: a stale reading is not sent as current.
        if (!FreshnessPolicy.isDisplayable(reading.sourceTimestamp, now)) return
        val payload = GarminPayload.build(reading, now, language())
        val connected = devices().filter {
            runCatching { connectIQ.getDeviceStatus(it) == IQDevice.IQDeviceStatus.CONNECTED }.getOrDefault(false)
        }
        if (connected.isEmpty()) {
            _state.value = State.NO_WATCH
            return
        }
        for (device in connected) {
            for (app in apps) {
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

    private fun language(): String = when (Locale.getDefault().language) {
        "ca" -> "ca"
        "es" -> "es"
        else -> "en"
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
