package com.local.clickyremote

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.Looper
import android.util.Log

/** Finds the Mac by Bonjour: service type "_clicky._tcp" on the local network. */
class NsdMacFinder(context: Context) : MacFinder {
    private val appContext = context.applicationContext
    private val nsd = appContext.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val wifi = appContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private val handler = Handler(Looper.getMainLooper())
    private val lock = Any()
    private val found = LinkedHashMap<String, MacEndpoint>()
    private var onChange: ((List<MacEndpoint>) -> Unit)? = null
    private var listener: NsdManager.DiscoveryListener? = null
    private var multicastLock: WifiManager.MulticastLock? = null

    override fun start(onChange: (List<MacEndpoint>) -> Unit) {
        stop()
        val newListener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) {}
            override fun onDiscoveryStopped(serviceType: String) {}
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                Log.w(TAG, "discovery failed to start: $errorCode")
            }
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {
                Log.w(TAG, "discovery failed to stop: $errorCode")
            }
            override fun onServiceFound(info: NsdServiceInfo) {
                resolve(this, info, 0)
            }
            override fun onServiceLost(info: NsdServiceInfo) {
                val list = synchronized(lock) {
                    if (listener !== this) return
                    found.remove(info.serviceName)
                    found.values.toList()
                }
                onChange(list)
            }
        }
        synchronized(lock) {
            this.onChange = onChange
            listener = newListener
            multicastLock = wifi.createMulticastLock("clicky-remote").apply {
                setReferenceCounted(false)
                acquire()
            }
        }
        try {
            nsd.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, newListener)
        } catch (e: Exception) {
            Log.w(TAG, "discoverServices threw", e)
        }
    }

    override fun stop() {
        val old: NsdManager.DiscoveryListener?
        synchronized(lock) {
            old = listener
            listener = null
            onChange = null
            found.clear()
            multicastLock?.let { if (it.isHeld) it.release() }
            multicastLock = null
        }
        if (old != null) {
            try { nsd.stopServiceDiscovery(old) } catch (e: Exception) { Log.w(TAG, "stopServiceDiscovery threw", e) }
        }
    }

    /** Android 9 resolves one service at a time and fails if another resolve is running, so retry a few times. */
    @Suppress("DEPRECATION")
    private fun resolve(owner: NsdManager.DiscoveryListener, info: NsdServiceInfo, attempt: Int) {
        try {
            nsd.resolveService(info, object : NsdManager.ResolveListener {
                override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) {
                    if (attempt < 5) handler.postDelayed({ resolve(owner, info, attempt + 1) }, 300)
                    else Log.w(TAG, "resolve failed: $errorCode")
                }
                override fun onServiceResolved(resolved: NsdServiceInfo) {
                    val host = resolved.host?.hostAddress ?: return
                    val callback: ((List<MacEndpoint>) -> Unit)?
                    val list: List<MacEndpoint>
                    synchronized(lock) {
                        if (listener !== owner) return
                        found[resolved.serviceName] = MacEndpoint(host, resolved.port)
                        list = found.values.toList()
                        callback = onChange
                    }
                    callback?.invoke(list)
                }
            })
        } catch (e: Exception) {
            Log.w(TAG, "resolveService threw", e)
        }
    }

    private companion object {
        const val TAG = "NsdMacFinder"
        const val SERVICE_TYPE = "_clicky._tcp"
    }
}
