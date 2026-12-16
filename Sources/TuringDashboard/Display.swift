// Minimal driver for the Turing / UsbMonitor 3.5" serial display (protocol "revision A").
// Wire protocol as documented by mathoudebine/turing-smart-screen-python (lcd_comm_rev_a.py).
import Darwin
import Foundation
import IOKit

struct DisplayError: Error, CustomStringConvertible {
    let description: String
    init(_ what: String, errno code: Int32? = nil) {
        description = code.map { "\(what): \(String(cString: strerror($0)))" } ?? what
    }
}

protocol PixelSink {
    /// Draw little-endian RGB565 pixels at a position on the 480x320 landscape panel.
    func draw(_ pixels: [UInt16], x: Int, y: Int, width: Int, height: Int) throws
}

final class Display: PixelSink {
    static let width = 480, height = 320  // the panel always stays in landscape mode

    private enum Command: UInt8 {
        case hello = 69, screenOff = 108, screenOn = 109, brightness = 110, orientation = 121, bitmap = 197
    }

    let port: String
    private(set) var hello: [UInt8] = []
    private let fd: Int32

    init(brightness: Int) throws {
        port = try Self.findPort()
        fd = open(port, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { throw DisplayError("open \(port)", errno: errno) }
        // From here on every stored property is set, so deinit closes the port if init throws.
        // flock keeps out pyserial programs, TIOCEXCL everything else
        guard flock(fd, LOCK_EX | LOCK_NB) == 0, ioctl(fd, TIOCEXCL) == 0 else { throw DisplayError("port is in use", errno: errno) }
        var tio = termios()
        guard tcgetattr(fd, &tio) == 0 else { throw DisplayError("tcgetattr", errno: errno) }
        cfmakeraw(&tio)
        tio.c_cflag |= tcflag_t(CLOCAL | CREAD | CRTSCTS)
        cfsetspeed(&tio, speed_t(B115200))
        guard tcsetattr(fd, TCSANOW, &tio) == 0 else { throw DisplayError("tcsetattr", errno: errno) }

        try write([UInt8](repeating: Command.hello.rawValue, count: 6))
        hello = read(6, timeout: 1)
        tcflush(fd, TCIFLUSH)
        try send(.screenOn)
        try send(.brightness, x: 255 - brightness * 255 / 100)  // 0 is brightest
        let w = Self.width, h = Self.height, landscape: UInt8 = 2
        try write([0, 0, 0, 0, 0, Command.orientation.rawValue, landscape + 100,
                   UInt8(w >> 8), UInt8(w & 255), UInt8(h >> 8), UInt8(h & 255), 0, 0, 0, 0, 0])
    }

    deinit { close(fd) }

    func screenOff() throws { try send(.screenOff) }

    func draw(_ pixels: [UInt16], x: Int, y: Int, width: Int, height: Int) throws {
        try send(.bitmap, x: x, y: y, ex: x + width - 1, ey: y + height - 1)
        try pixels.withUnsafeBytes { raw in
            let step = Self.width * 8
            for i in stride(from: 0, to: raw.count, by: step) {
                try write(UnsafeRawBufferPointer(rebasing: raw[i..<min(i + step, raw.count)]))
            }
        }
    }

    private func send(_ c: Command, x: Int = 0, y: Int = 0, ex: Int = 0, ey: Int = 0) throws {
        try write([UInt8(x >> 2), UInt8(((x & 3) << 6) + (y >> 4)), UInt8(((y & 15) << 4) + (ex >> 6)),
                   UInt8(((ex & 63) << 2) + (ey >> 8)), UInt8(ey & 255), c.rawValue])
    }

    private func write(_ bytes: [UInt8]) throws { try bytes.withUnsafeBytes { try write($0) } }

    private func write(_ buf: UnsafeRawBufferPointer) throws {
        var sent = 0
        while sent < buf.count {
            let n = Darwin.write(fd, buf.baseAddress! + sent, buf.count - sent)
            if n > 0 { sent += n; continue }
            if n < 0 && errno == EINTR { continue }
            guard n < 0 && errno == EAGAIN else { throw DisplayError("write", errno: errno) }
            var p = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            let r = poll(&p, 1, 5000)
            if r == 0 { throw DisplayError("write timed out") }
            if r > 0 && p.revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 { throw DisplayError("display disconnected") }
        }
        // macOS corrupts bitmaps unless the buffer is drained regularly
        while tcdrain(fd) != 0 {
            if errno != EINTR { throw DisplayError("drain", errno: errno) }
        }
    }

    private func read(_ count: Int, timeout: TimeInterval) -> [UInt8] {
        var out: [UInt8] = []
        let deadline = Date().addingTimeInterval(timeout)
        while out.count < count {
            let left = deadline.timeIntervalSinceNow
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard left > 0, poll(&p, 1, Int32(left * 1000) + 1) > 0 else { break }
            var buf = [UInt8](repeating: 0, count: count - out.count)
            let n = Darwin.read(fd, &buf, buf.count)
            guard n > 0 else { break }
            out += buf[..<n]
        }
        return out
    }

    static func findPort() throws -> String {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOSerialBSDClient"), &it) == KERN_SUCCESS
        else { throw DisplayError("cannot list serial ports") }
        defer { IOObjectRelease(it) }
        while case let port = IOIteratorNext(it), port != 0 {
            defer { IOObjectRelease(port) }
            func property(_ key: String) -> Any? {
                IORegistryEntrySearchCFProperty(port, kIOServicePlane, key as CFString, kCFAllocatorDefault,
                                                IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents))
            }
            let ids = (property("idVendor") as? Int, property("idProduct") as? Int)
            if property("USB Serial Number") as? String == "USB35INCHIPSV2" || ids == (0x1A86, 0x5722),
               let path = property("IOCalloutDevice") as? String {
                return path
            }
        }
        throw DisplayError("3.5\" USB display not found")
    }
}
