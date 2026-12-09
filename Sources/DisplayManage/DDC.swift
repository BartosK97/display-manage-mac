import Foundation
import IOKit

// MARK: - Private IOAVService bindings (Apple Silicon DDC/CI over DCP)

typealias IOAVServiceRef = CFTypeRef

@_silgen_name("IOAVServiceCreateWithService")
private func IOAVServiceCreateWithService(_ alloc: CFAllocator?, _ service: io_service_t) -> Unmanaged<IOAVServiceRef>?

@_silgen_name("IOAVServiceReadI2C")
private func IOAVServiceReadI2C(_ service: IOAVServiceRef, _ chipAddress: UInt32, _ offset: UInt32,
                                _ buffer: UnsafeMutableRawPointer, _ length: UInt32) -> IOReturn

@_silgen_name("IOAVServiceWriteI2C")
private func IOAVServiceWriteI2C(_ service: IOAVServiceRef, _ chipAddress: UInt32, _ dataAddress: UInt32,
                                 _ buffer: UnsafeMutableRawPointer, _ length: UInt32) -> IOReturn

/// Standard MCCS VCP codes we use.
enum VCP: UInt8, CaseIterable {
    case factoryReset = 0x04
    case resetBrightnessContrast = 0x05
    case resetColor = 0x08
    case brightness = 0x10
    case contrast = 0x12
    case colorPreset = 0x14
    case redGain = 0x16
    case greenGain = 0x18
    case blueGain = 0x1A
    case inputSource = 0x60
    case sharpness = 0x87
    case powerMode = 0xD6
    case displayMode = 0xDC
}

/// Talks DDC/CI to a single external display. All I2C traffic runs on a private serial queue.
final class DDCChannel {
    private let service: IOAVServiceRef
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var pending: [VCP: UInt16] = [:]
    private var flushScheduled = false

    private static let chipAddress: UInt32 = 0x37
    private static let hostAddress: UInt32 = 0x51
    private static let displayAddress: UInt8 = 0x6E

    init?(ioService: io_service_t, label: String) {
        guard let av = IOAVServiceCreateWithService(kCFAllocatorDefault, ioService)?.takeRetainedValue() else {
            return nil
        }
        service = av
        queue = DispatchQueue(label: "ddc.\(label)", qos: .userInitiated)
    }

    /// Blocking read; call off the main thread. Returns (current, max).
    func readSync(_ code: VCP) -> (current: Int, max: Int)? {
        queue.sync { self.read(code) }
    }

    func read(_ code: VCP, completion: @escaping ((current: Int, max: Int)?) -> Void) {
        queue.async { completion(self.read(code)) }
    }

    /// Reads the MCCS capabilities string, e.g. "(prot(monitor)…vcp(10 12 14(05 08)…))". Blocking.
    func capabilitiesSync() -> String? {
        queue.sync { self.readCapabilities() }
    }

    /// Coalescing write: rapid slider updates only send the latest value.
    func write(_ code: VCP, value: UInt16) {
        lock.lock()
        pending[code] = value
        let needsSchedule = !flushScheduled
        flushScheduled = true
        lock.unlock()
        guard needsSchedule else { return }
        queue.async { self.flush() }
    }

    private func flush() {
        while true {
            lock.lock()
            guard let (code, value) = pending.first else {
                flushScheduled = false
                lock.unlock()
                return
            }
            pending.removeValue(forKey: code)
            lock.unlock()
            writeNow(code, value: value)
        }
    }

    private func writeNow(_ code: VCP, value: UInt16) {
        var packet: [UInt8] = [0x84, 0x03, code.rawValue, UInt8(value >> 8), UInt8(value & 0xFF), 0]
        packet[5] = checksum(packet[0..<5])
        // Some monitors drop the first packet; sending twice is the common workaround.
        for _ in 0..<2 {
            _ = IOAVServiceWriteI2C(service, Self.chipAddress, Self.hostAddress, &packet, UInt32(packet.count))
            usleep(15_000)
        }
    }

    private func read(_ code: VCP) -> (current: Int, max: Int)? {
        var request: [UInt8] = [0x82, 0x01, code.rawValue, 0]
        request[3] = checksum(request[0..<3])
        var reply = [UInt8](repeating: 0, count: 11)
        for _ in 0..<5 {
            _ = IOAVServiceWriteI2C(service, Self.chipAddress, Self.hostAddress, &request, UInt32(request.count))
            usleep(50_000)
            let result = IOAVServiceReadI2C(service, Self.chipAddress, Self.hostAddress, &reply, UInt32(reply.count))
            if result == KERN_SUCCESS, reply[2] == 0x02, reply[3] == 0x00, reply[4] == code.rawValue {
                let max = Int(reply[6]) << 8 | Int(reply[7])
                let current = Int(reply[8]) << 8 | Int(reply[9])
                if max > 0 { return (current, max) }
            }
            usleep(40_000)
        }
        return nil
    }

    private func readCapabilities() -> String? {
        var data = [UInt8]()
        var offset = 0
        while offset < 2048 {
            var request: [UInt8] = [0x83, 0xF3, UInt8(offset >> 8), UInt8(offset & 0xFF), 0]
            request[4] = checksum(request[0..<4])
            var chunk: [UInt8]?
            for _ in 0..<5 {
                _ = IOAVServiceWriteI2C(service, Self.chipAddress, Self.hostAddress, &request, UInt32(request.count))
                usleep(60_000)
                var reply = [UInt8](repeating: 0, count: 40)
                if IOAVServiceReadI2C(service, Self.chipAddress, Self.hostAddress, &reply, UInt32(reply.count)) == KERN_SUCCESS,
                   reply[2] == 0xE3 {
                    let length = Int(reply[1] & 0x7F) - 3
                    if (0...32).contains(length) { chunk = Array(reply[5..<(5 + length)]); break }
                }
                usleep(50_000)
            }
            guard let chunk, !chunk.isEmpty else { break }
            data += chunk
            offset += chunk.count
        }
        let text = String(decoding: data.filter { $0 != 0 }, as: UTF8.self)
        return text.isEmpty ? nil : text
    }

    private func checksum(_ bytes: ArraySlice<UInt8>) -> UInt8 {
        bytes.reduce(Self.displayAddress ^ UInt8(Self.hostAddress)) { $0 ^ $1 }
    }
}
