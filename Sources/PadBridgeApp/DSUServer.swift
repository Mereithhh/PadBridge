import Foundation
import Darwin

struct DSUServerStats: Equatable {
    var running = false
    var port: UInt16 = 26760
    var slot: UInt8 = 0
    var activeClients = 0
    var sentHz: Int = 0
    var totalSent: UInt64 = 0
    var lastError: String? = nil
    var clientEndpoints: [String] = []
}

/// Pure Swift Cemuhook / DSU 1001 UDP server.
/// Byte-exact protocol verified against MacNativeGames `dsu_protocol.h` + Ryujinx/Dolphin/Cemu.
final class DSUServer {
    private struct Subscriber {
        var addr: sockaddr_in
        var key: String
        var expiresAt: UInt64
        var wantsAllSlots: Bool
        var wantedSlot: UInt8
    }

    private let lock = NSLock()
    private var sockFD: Int32 = -1
    private var running = false
    private var port: UInt16 = 26760
    private var slot: UInt8 = 0
    private var serverID: UInt32 = UInt32.random(in: 1...UInt32.max)
    private var sequence: UInt32 = 1
    private var subscribers: [String: Subscriber] = [:]
    private var latestSnapshot = GamepadSnapshot()
    private var latestIsUSB = true
    private var triggerThreshold: UInt8 = 25

    private var recvQueue: DispatchQueue?
    private var readSource: DispatchSourceRead?
    private var keepaliveTimer: DispatchSourceTimer?

    private var totalSent: UInt64 = 0
    private var sentWindowStartNs: UInt64 = 0
    private var sentWindowCount: Int = 0
    private var lastMeasuredSentHz: Int = 0
    private var lastPushNs: UInt64 = 0
    private var lastError: String? = nil

    private static let crcTable: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    static func crc32(_ data: [UInt8]) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for i in 0..<data.count {
            let b: UInt8 = (i >= 8 && i < 12) ? 0 : data[i]
            let idx = Int((c ^ UInt32(b)) & 0xFF)
            c = (c >> 8) ^ crcTable[idx]
        }
        return ~c
    }

    func setOptions(triggerThreshold: UInt8, slot: UInt8) {
        lock.lock()
        self.triggerThreshold = triggerThreshold
        self.slot = min(3, slot)
        lock.unlock()
    }

    func start(port: UInt16 = 26760, slot: UInt8 = 0) -> Bool {
        stop()

        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else {
            lock.lock(); lastError = "socket() 失败: errno=\(errno)"; lock.unlock()
            return false
        }

        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_REUSEPORT, &reuse, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if bindRes != 0 {
            let err = errno
            Darwin.close(fd)
            lock.lock(); lastError = "端口 \(port) 绑定失败 (errno=\(err))"; lock.unlock()
            return false
        }

        let q = DispatchQueue(label: "dev.mereith.padbridge.dsu", qos: .userInteractive)
        let rSrc = DispatchSource.makeReadSource(fileDescriptor: fd, queue: q)
        rSrc.setEventHandler { [weak self] in
            self?.drainIncoming()
        }
        rSrc.setCancelHandler {
            Darwin.close(fd)
        }

        // Event-driven: do NOT start keepaliveTimer while idle (0 wakeups, 0.0% CPU when no game is subscribed).
        lock.lock()
        self.sockFD = fd
        self.port = port
        self.slot = min(3, slot)
        self.running = true
        self.lastError = nil
        self.recvQueue = q
        self.readSource = rSrc
        self.keepaliveTimer = nil
        self.subscribers.removeAll()
        lock.unlock()

        rSrc.resume()
        return true
    }

    func stop() {
        lock.lock()
        let rSrc = readSource
        let timer = keepaliveTimer
        readSource = nil
        keepaliveTimer = nil
        recvQueue = nil
        running = false
        sockFD = -1
        subscribers.removeAll()
        lock.unlock()

        timer?.cancel()
        rSrc?.cancel()
    }

    func pushSnapshot(_ snapshot: GamepadSnapshot, isUSB: Bool) {
        lock.lock()
        latestSnapshot = snapshot
        latestIsUSB = isUSB
        guard running, sockFD >= 0, !subscribers.isEmpty else {
            lock.unlock()
            return
        }
        let pkt = buildPadDataPacketLocked(snapshot: snapshot, isUSB: isUSB, targetSlot: slot)
        lastPushNs = DispatchTime.now().uptimeNanoseconds
        sendToSubscribersLocked(packet: pkt, targetSlot: slot)
        lock.unlock()
    }

    func stats() -> DSUServerStats {
        let now = DispatchTime.now().uptimeNanoseconds
        lock.lock()
        pruneSubscribersLocked(now: now)
        if sentWindowStartNs > 0 && now - sentWindowStartNs >= 1_000_000_000 {
            lastMeasuredSentHz = sentWindowCount
            sentWindowCount = 0
            sentWindowStartNs = now
        }
        let hz = subscribers.isEmpty ? 0 : (lastMeasuredSentHz > 0 ? lastMeasuredSentHz : sentWindowCount)
        let out = DSUServerStats(
            running: running,
            port: port,
            slot: slot,
            activeClients: subscribers.count,
            sentHz: hz,
            totalSent: totalSent,
            lastError: lastError,
            clientEndpoints: Array(subscribers.keys).sorted()
        )
        lock.unlock()
        return out
    }

    private func ensureKeepaliveTimerLocked() {
        guard keepaliveTimer == nil, let q = recvQueue, running, sockFD >= 0 else { return }
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: q)
        timer.schedule(deadline: .now() + .milliseconds(8), repeating: .milliseconds(8), leeway: .nanoseconds(0))
        timer.setEventHandler { [weak self] in
            self?.keepaliveTick()
        }
        keepaliveTimer = timer
        timer.resume()
    }

    private func stopKeepaliveTimerLocked() {
        if let t = keepaliveTimer {
            keepaliveTimer = nil
            t.cancel()
        }
    }

    private func keepaliveTick() {
        let now = DispatchTime.now().uptimeNanoseconds
        lock.lock()
        defer { lock.unlock() }
        guard running, sockFD >= 0 else {
            stopKeepaliveTimerLocked()
            return
        }
        pruneSubscribersLocked(now: now)
        guard !subscribers.isEmpty else {
            // All clients disconnected / expired -> stop timer cleanly for 0.0% idle CPU
            stopKeepaliveTimerLocked()
            return
        }
        if lastPushNs > 0 && now > lastPushNs && (now - lastPushNs) < 6_000_000 {
            return
        }
        let pkt = buildPadDataPacketLocked(snapshot: latestSnapshot, isUSB: latestIsUSB, targetSlot: slot)
        sendToSubscribersLocked(packet: pkt, targetSlot: slot)
    }

    private func drainIncoming() {
        var buf = [UInt8](repeating: 0, count: 512)
        while true {
            var fromAddr = sockaddr_in()
            var fromLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let fd: Int32
            lock.lock(); fd = sockFD; lock.unlock()
            guard fd >= 0 else { return }

            let n = withUnsafeMutablePointer(to: &fromAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    Darwin.recvfrom(fd, &buf, buf.count, 0, sa, &fromLen)
                }
            }
            if n <= 0 { break }
            handleIncoming(bytes: Array(buf[0..<n]), from: fromAddr)
        }
    }

    private func handleIncoming(bytes: [UInt8], from: sockaddr_in) {
        guard bytes.count >= 20 else { return }
        guard bytes[0] == 0x44, bytes[1] == 0x53, bytes[2] == 0x55, bytes[3] == 0x43 else { return }
        let version = UInt16(bytes[4]) | (UInt16(bytes[5]) << 8)
        guard version == 1001 else { return }
        let msgType = readU32(bytes, 16)

        var ipBuf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        var addrCopy = from.sin_addr
        inet_ntop(AF_INET, &addrCopy, &ipBuf, socklen_t(INET_ADDRSTRLEN))
        let ipStr = String(cString: ipBuf)
        let clientPort = UInt16(bigEndian: from.sin_port)
        let key = "\(ipStr):\(clientPort)"
        let now = DispatchTime.now().uptimeNanoseconds

        lock.lock()
        defer { lock.unlock() }
        guard running, sockFD >= 0 else { return }

        switch msgType {
        case 0x00100000:
            sendPacketLocked(buildVersionPacketLocked(), to: from)

        case 0x00100001:
            guard bytes.count >= 24 else { return }
            let count = Int(readU32(bytes, 20))
            let maxCount = min(count, min(4, bytes.count - 24))
            for i in 0..<maxCount {
                sendPacketLocked(buildControllerInfoPacketLocked(reqSlot: bytes[24 + i]), to: from)
            }

        case 0x00100002:
            guard bytes.count >= 28 else { return }
            let flags = bytes[20]
            let reqSlot = bytes[21]
            let wantsAll = (flags == 0)
            subscribers[key] = Subscriber(
                addr: from,
                key: key,
                expiresAt: now + 5_000_000_000,
                wantsAllSlots: wantsAll,
                wantedSlot: reqSlot
            )
            ensureKeepaliveTimerLocked()
            if wantsAll || reqSlot == slot {
                let pkt = buildPadDataPacketLocked(snapshot: latestSnapshot, isUSB: latestIsUSB, targetSlot: slot)
                sendPacketLocked(pkt, to: from)
            }

        default:
            break
        }
    }

    private func pruneSubscribersLocked(now: UInt64) {
        subscribers = subscribers.filter { $0.value.expiresAt > now }
    }

    private func sendToSubscribersLocked(packet: [UInt8], targetSlot: UInt8) {
        let now = DispatchTime.now().uptimeNanoseconds
        pruneSubscribersLocked(now: now)
        for (_, sub) in subscribers where sub.wantsAllSlots || sub.wantedSlot == targetSlot {
            sendPacketLocked(packet, to: sub.addr)
        }
    }

    private func sendPacketLocked(_ pkt: [UInt8], to addr: sockaddr_in) {
        guard sockFD >= 0 else { return }
        var dst = addr
        _ = withUnsafePointer(to: &dst) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.sendto(sockFD, pkt, pkt.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        totalSent &+= 1
        let now = DispatchTime.now().uptimeNanoseconds
        if sentWindowStartNs == 0 {
            sentWindowStartNs = now
        } else if now - sentWindowStartNs >= 1_000_000_000 {
            lastMeasuredSentHz = sentWindowCount
            sentWindowCount = 0
            sentWindowStartNs = now
        }
        sentWindowCount += 1
    }

    private func buildHeader(_ p: inout [UInt8], payloadLenAfter16: UInt16, msgType: UInt32) {
        p[0] = 0x44; p[1] = 0x53; p[2] = 0x55; p[3] = 0x53 // "DSUS"
        p[4] = 0xE9; p[5] = 0x03                           // 1001
        p[6] = UInt8(payloadLenAfter16 & 0xFF)
        p[7] = UInt8((payloadLenAfter16 >> 8) & 0xFF)
        writeU32(&p, 12, serverID)
        writeU32(&p, 16, msgType)
    }

    private func finalizeCRC(_ p: inout [UInt8]) {
        writeU32(&p, 8, Self.crc32(p))
    }

    private func buildVersionPacketLocked() -> [UInt8] {
        var p = [UInt8](repeating: 0, count: 22)
        buildHeader(&p, payloadLenAfter16: 6, msgType: 0x00100000)
        p[20] = 0xE9; p[21] = 0x03
        finalizeCRC(&p)
        return p
    }

    private func buildControllerInfoPacketLocked(reqSlot: UInt8) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: 32)
        buildHeader(&p, payloadLenAfter16: 16, msgType: 0x00100001)
        p[20] = reqSlot
        if reqSlot == slot && latestSnapshot.connected {
            p[21] = 2
            p[22] = latestSnapshot.imu.hasData ? 2 : 1
            p[23] = latestIsUSB ? 1 : 2
            p[24] = 0x50; p[25] = 0x42; p[26] = 0x52; p[27] = 0x49; p[28] = 0x44; p[29] = reqSlot
            p[30] = 0x05
        }
        finalizeCRC(&p)
        return p
    }

    private func buildPadDataPacketLocked(snapshot: GamepadSnapshot, isUSB: Bool, targetSlot: UInt8) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: 100)
        buildHeader(&p, payloadLenAfter16: 84, msgType: 0x00100002)

        p[20] = targetSlot
        if !snapshot.connected {
            p[21] = 0
            p[31] = 0
            finalizeCRC(&p)
            return p
        }

        p[21] = 2
        p[22] = snapshot.imu.hasData ? 2 : 1
        p[23] = isUSB ? 1 : 2
        p[24] = 0x50; p[25] = 0x42; p[26] = 0x52; p[27] = 0x49; p[28] = 0x44; p[29] = targetSlot
        p[30] = 0x05
        p[31] = 1

        sequence &+= 1
        if sequence == 0 { sequence = 1 }
        writeU32(&p, 32, sequence)

        let b = snapshot.buttons
        var b1: UInt8 = 0
        if b.dpadLeft  { b1 |= 0x80 }
        if b.dpadDown  { b1 |= 0x40 }
        if b.dpadRight { b1 |= 0x20 }
        if b.dpadUp    { b1 |= 0x10 }
        if b.start     { b1 |= 0x08 }
        if b.r3        { b1 |= 0x04 }
        if b.l3        { b1 |= 0x02 }
        if b.back      { b1 |= 0x01 }
        p[36] = b1

        var b2: UInt8 = 0
        if b.y  { b2 |= 0x80 }
        if b.b  { b2 |= 0x40 }
        if b.a  { b2 |= 0x20 }
        if b.x  { b2 |= 0x10 }
        if b.rb { b2 |= 0x08 }
        if b.lb { b2 |= 0x04 }
        if snapshot.rt >= triggerThreshold { b2 |= 0x02 }
        if snapshot.lt >= triggerThreshold { b2 |= 0x01 }
        p[37] = b2

        p[38] = b.guide ? 1 : 0
        p[39] = 0

        p[40] = axisToU8(snapshot.lxRaw)
        p[41] = axisToU8(snapshot.lyRaw)
        p[42] = axisToU8(snapshot.rxRaw)
        p[43] = axisToU8(snapshot.ryRaw)

        p[44] = b.dpadLeft ? 255 : 0
        p[45] = b.dpadDown ? 255 : 0
        p[46] = b.dpadRight ? 255 : 0
        p[47] = b.dpadUp ? 255 : 0
        p[48] = b.y ? 255 : 0
        p[49] = b.b ? 255 : 0
        p[50] = b.a ? 255 : 0
        p[51] = b.x ? 255 : 0
        p[52] = b.rb ? 255 : 0
        p[53] = b.lb ? 255 : 0
        p[54] = snapshot.rt
        p[55] = snapshot.lt

        if snapshot.imu.hasData {
            writeU64(&p, 68, snapshot.imu.timestampUs)
            writeFloat(&p, 76, snapshot.imu.accX)
            writeFloat(&p, 80, snapshot.imu.accY)
            writeFloat(&p, 84, snapshot.imu.accZ)
            writeFloat(&p, 88, snapshot.imu.gyroPitch)
            writeFloat(&p, 92, snapshot.imu.gyroYaw)
            writeFloat(&p, 96, snapshot.imu.gyroRoll)
        }

        finalizeCRC(&p)
        return p
    }

    private func axisToU8(_ raw: Int16) -> UInt8 {
        let shifted = max(0, min(65535, Int(raw) + 32768))
        return UInt8(shifted >> 8)
    }

    private func readU32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    private func writeU32(_ bytes: inout [UInt8], _ offset: Int, _ value: UInt32) {
        bytes[offset]     = UInt8(value & 0xFF)
        bytes[offset + 1] = UInt8((value >> 8) & 0xFF)
        bytes[offset + 2] = UInt8((value >> 16) & 0xFF)
        bytes[offset + 3] = UInt8((value >> 24) & 0xFF)
    }

    private func writeU64(_ bytes: inout [UInt8], _ offset: Int, _ value: UInt64) {
        for i in 0..<8 {
            bytes[offset + i] = UInt8((value >> (8 * i)) & 0xFF)
        }
    }

    private func writeFloat(_ bytes: inout [UInt8], _ offset: Int, _ value: Float) {
        writeU32(&bytes, offset, value.bitPattern)
    }
}
