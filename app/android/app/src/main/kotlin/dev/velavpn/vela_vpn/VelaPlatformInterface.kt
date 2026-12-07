package dev.velavpn.vela_vpn

import android.content.Context
import android.net.ConnectivityManager
import android.net.IpPrefix
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.ProxyInfo
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import io.nekohasekai.libbox.BridgeOptions
import io.nekohasekai.libbox.BridgeSession
import io.nekohasekai.libbox.ConnectionOwner
import io.nekohasekai.libbox.ExchangeContext
import io.nekohasekai.libbox.InterfaceUpdateListener
import io.nekohasekai.libbox.Libbox
import io.nekohasekai.libbox.LocalDNSTransport
import io.nekohasekai.libbox.NeighborUpdateListener
import io.nekohasekai.libbox.NetworkInterface
import io.nekohasekai.libbox.NetworkInterfaceIterator
import io.nekohasekai.libbox.Notification
import io.nekohasekai.libbox.PlatformInterface
import io.nekohasekai.libbox.PlatformUser
import io.nekohasekai.libbox.ShellSession
import io.nekohasekai.libbox.StringIterator
import io.nekohasekai.libbox.TunOptions
import io.nekohasekai.libbox.WIFIState
import java.net.Inet4Address
import java.net.Inet6Address
import java.net.InetAddress
import java.net.InetSocketAddress

class VelaPlatformInterface(
    private val context: Context,
    private val vpnService: VelaVpnService? = null,
    private val tunEnabled: Boolean = true,
) : PlatformInterface {

    private val connectivity =
        context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    private var defaultCallback: ConnectivityManager.NetworkCallback? = null

    override fun usePlatformAutoDetectInterfaceControl(): Boolean = vpnService != null

    override fun autoDetectInterfaceControl(fd: Int) {
        val svc = vpnService ?: return
        if (!svc.protect(fd)) {
            throw IllegalStateException("VpnService.protect($fd) failed")
        }
    }

    override fun openTun(options: TunOptions): Int {
        val svc = vpnService ?: throw IllegalStateException("openTun requires active VpnService")
        if (!tunEnabled) throw IllegalStateException("TUN disabled for headless probe")
        val builder = svc.Builder()
        builder.setSession("Vela VPN")
        builder.setBlocking(false)

        val mtu = options.mtu
        builder.setMtu(if (mtu > 0) mtu else 9000)

        val inet4 = options.inet4Address
        while (inet4.hasNext()) {
            val addr = inet4.next()
            builder.addAddress(addr.address(), addr.prefix())
        }
        val inet6 = options.inet6Address
        while (inet6.hasNext()) {
            val addr = inet6.next()
            builder.addAddress(addr.address(), addr.prefix())
        }

        if (options.autoRoute) {
            val dns = options.dnsServerAddress
            while (dns.hasNext()) {
                val dnsAddr = dns.next()
                try {
                    builder.addDnsServer(dnsAddr)
                } catch (_: Exception) {
                }
            }

            var addedV4 = false
            val v4Routes = options.inet4RouteAddress
            while (v4Routes.hasNext()) {
                val r = v4Routes.next()
                builder.addRoute(r.address(), r.prefix())
                addedV4 = true
            }
            if (!addedV4) {
                val v4Range = options.inet4RouteRange
                while (v4Range.hasNext()) {
                    val r = v4Range.next()
                    builder.addRoute(r.address(), r.prefix())
                    addedV4 = true
                }
            }
            if (!addedV4) {
                builder.addRoute("0.0.0.0", 0)
            }

            val v6Routes = options.inet6RouteAddress
            var addedV6 = false
            while (v6Routes.hasNext()) {
                val r = v6Routes.next()
                builder.addRoute(r.address(), r.prefix())
                addedV6 = true
            }
            if (!addedV6) {
                val v6Range = options.inet6RouteRange
                while (v6Range.hasNext()) {
                    val r = v6Range.next()
                    builder.addRoute(r.address(), r.prefix())
                }
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val ex4 = options.inet4RouteExcludeAddress
                while (ex4.hasNext()) {
                    val r = ex4.next()
                    try {
                        builder.excludeRoute(IpPrefix(InetAddress.getByName(r.address()), r.prefix()))
                    } catch (_: Exception) {
                    }
                }
                val ex6 = options.inet6RouteExcludeAddress
                while (ex6.hasNext()) {
                    val r = ex6.next()
                    try {
                        builder.excludeRoute(IpPrefix(InetAddress.getByName(r.address()), r.prefix()))
                    } catch (_: Exception) {
                    }
                }
            }

            val include = options.includePackage
            while (include.hasNext()) {
                try {
                    builder.addAllowedApplication(include.next())
                } catch (_: Exception) {
                }
            }
            val exclude = options.excludePackage
            while (exclude.hasNext()) {
                try {
                    builder.addDisallowedApplication(exclude.next())
                } catch (_: Exception) {
                }
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && options.isHTTPProxyEnabled) {
                builder.setHttpProxy(
                    ProxyInfo.buildDirectProxy(
                        options.httpProxyServer,
                        options.httpProxyServerPort,
                        iteratorToList(options.httpProxyBypassDomain),
                    ),
                )
            }
        }

        val pfd: ParcelFileDescriptor = builder.establish()
            ?: throw IllegalStateException("VpnService.Builder.establish() returned null")
        svc.attachTunFd(pfd)
        return pfd.fd
    }

    override fun startDefaultInterfaceMonitor(listener: InterfaceUpdateListener) {
        val request = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
            .build()

        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                updateFromNetwork(network, listener)
            }

            override fun onCapabilitiesChanged(
                network: Network,
                networkCapabilities: NetworkCapabilities,
            ) {
                updateFromNetwork(network, listener)
            }

            override fun onLinkPropertiesChanged(
                network: Network,
                linkProperties: LinkProperties,
            ) {
                updateFromNetwork(network, listener)
            }

            override fun onLost(network: Network) {
                listener.updateDefaultInterface("", -1, false, false)
            }
        }

        defaultCallback = callback
        connectivity.registerNetworkCallback(request, callback)
        connectivity.activeNetwork?.let { updateFromNetwork(it, listener) }
    }

    private fun updateFromNetwork(
        network: Network,
        listener: InterfaceUpdateListener,
    ) {
        val caps = connectivity.getNetworkCapabilities(network) ?: return
        if (caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) return
        val link = connectivity.getLinkProperties(network) ?: return
        val ifName = link.interfaceName ?: return
        val sysIf = try {
            java.net.NetworkInterface.getByName(ifName)
        } catch (_: Exception) {
            null
        }
        val index = sysIf?.index ?: 0
        val expensive = !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
        listener.updateDefaultInterface(ifName, index, expensive, false)
    }

    override fun closeDefaultInterfaceMonitor(listener: InterfaceUpdateListener?) {
        defaultCallback?.let {
            try {
                connectivity.unregisterNetworkCallback(it)
            } catch (_: Exception) {
            }
        }
        defaultCallback = null
    }

    override fun getInterfaces(): NetworkInterfaceIterator {
        val items = mutableListOf<NetworkInterface>()
        val activeNet = connectivity.activeNetwork
        val activeLink = activeNet?.let { connectivity.getLinkProperties(it) }
        val activeCaps = activeNet?.let { connectivity.getNetworkCapabilities(it) }

        val enumIfs = java.net.NetworkInterface.getNetworkInterfaces()
        while (enumIfs != null && enumIfs.hasMoreElements()) {
            val nif = enumIfs.nextElement()
            if (nif.name.startsWith("tun")) continue
            val addrs = nif.interfaceAddresses.mapNotNull { ia ->
                val host = ia.address?.hostAddress?.substringBefore('%') ?: return@mapNotNull null
                "$host/${ia.networkPrefixLength}"
            }
            if (addrs.isEmpty()) continue

            val out = NetworkInterface()
            out.index = nif.index
            out.mtu = try { nif.mtu } catch (_: Exception) { 1500 }
            out.name = nif.name
            out.addresses = ListStringIterator(addrs)
            var flags = 0
            if (try { nif.isUp } catch (_: Exception) { false }) flags = flags or 1
            if (try { nif.isLoopback } catch (_: Exception) { false }) flags = flags or 4
            if (try { nif.supportsMulticast() } catch (_: Exception) { false }) flags = flags or 16
            out.flags = flags

            val isActiveIf = activeLink?.interfaceName == nif.name
            out.type = when {
                isActiveIf && activeCaps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true ->
                    Libbox.InterfaceTypeWIFI
                isActiveIf && activeCaps?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) == true ->
                    Libbox.InterfaceTypeCellular
                isActiveIf && activeCaps?.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) == true ->
                    Libbox.InterfaceTypeEthernet
                else -> Libbox.InterfaceTypeOther
            }
            out.metered = isActiveIf &&
                activeCaps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED) == false

            val dnsList = if (isActiveIf && activeLink != null) {
                activeLink.dnsServers.mapNotNull { it.hostAddress }
            } else {
                emptyList()
            }
            out.dnsServer = ListStringIterator(dnsList)
            out.gateway = ListStringIterator(emptyList())
            items.add(out)
        }
        return ListNetworkInterfaceIterator(items)
    }

    override fun localDNSTransport(): LocalDNSTransport {
        return object : LocalDNSTransport {
            override fun raw(): Boolean = false

            override fun lookup(ctx: ExchangeContext, network: String, domain: String) {
                try {
                    val addrs = InetAddress.getAllByName(domain)
                    val filtered = addrs.filter { addr ->
                        when (network) {
                            "ip4" -> addr is Inet4Address
                            "ip6" -> addr is Inet6Address
                            else -> true
                        }
                    }.mapNotNull { it.hostAddress }
                    ctx.success(filtered.joinToString("\n"))
                } catch (_: Exception) {
                    ctx.errorCode(3)
                }
            }

            override fun exchange(ctx: ExchangeContext, message: ByteArray) {
                ctx.errorCode(4)
            }
        }
    }

    override fun findConnectionOwner(
        ipProtocol: Int,
        sourceAddress: String,
        sourcePort: Int,
        destinationAddress: String,
        destinationPort: Int,
    ): ConnectionOwner {
        val owner = ConnectionOwner()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val uid = connectivity.getConnectionOwnerUid(
                    ipProtocol,
                    InetSocketAddress(sourceAddress, sourcePort),
                    InetSocketAddress(destinationAddress, destinationPort),
                )
                if (uid > 0) {
                    owner.userId = uid
                    val pkgs = context.packageManager.getPackagesForUid(uid)?.toList() ?: emptyList()
                    owner.setAndroidPackageNames(ListStringIterator(pkgs))
                }
            } catch (_: Exception) {
            }
        }
        return owner
    }

    override fun underNetworkExtension(): Boolean = false
    override fun includeAllNetworks(): Boolean = false
    override fun readWIFIState(): WIFIState? = null
    override fun clearDNSCache() {}
    override fun sendNotification(notification: Notification?) {}
    override fun cancelNotification(identifier: String?, typeID: Int) {}
    override fun startNeighborMonitor(listener: NeighborUpdateListener?) {}
    override fun closeNeighborMonitor(listener: NeighborUpdateListener?) {}
    override fun registerMyInterface(name: String?) {}
    override fun usePlatformShell(): Boolean = false
    override fun checkPlatformShell() {}
    override fun openShellSession(
        user: PlatformUser?,
        command: String?,
        environ: StringIterator?,
        term: String?,
        rows: Int,
        cols: Int,
    ): ShellSession {
        throw UnsupportedOperationException("Shell is unsupported")
    }

    override fun lookupUser(username: String?): PlatformUser {
        throw UnsupportedOperationException("User lookup is unsupported")
    }

    override fun lookupSFTPServer(): String = ""
    override fun readSystemSSHHostKey(): String = ""
    override fun tailscaleHostname(): String = ""
    override fun usePlatformBridge(): Boolean = false
    override fun createBridge(options: BridgeOptions?): BridgeSession {
        throw UnsupportedOperationException("Bridge is unsupported")
    }

    private fun iteratorToList(iter: StringIterator?): List<String> {
        if (iter == null) return emptyList()
        val list = mutableListOf<String>()
        while (iter.hasNext()) {
            list.add(iter.next())
        }
        return list
    }
}

private class ListStringIterator(private val items: List<String>) : StringIterator {
    private var idx = 0
    override fun len(): Int = items.size
    override fun hasNext(): Boolean = idx < items.size
    override fun next(): String = if (idx < items.size) items[idx++] else ""
}

private class ListNetworkInterfaceIterator(
    private val items: List<NetworkInterface>,
) : NetworkInterfaceIterator {
    private var idx = 0
    override fun hasNext(): Boolean = idx < items.size
    override fun next(): NetworkInterface = items[idx++]
}
