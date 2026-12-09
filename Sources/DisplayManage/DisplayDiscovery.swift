import AppKit
import CoreGraphics
import IOKit

/// An external display that answered DDC/CI.
struct DiscoveredDisplay {
    let serial: UInt32
    let alphanumericSerial: String
    let productName: String
    let displayID: CGDirectDisplayID?
    let channel: DDCChannel
}

enum DisplayDiscovery {
    /// Walks the IOService plane. Each DCPAVServiceProxy (Location = External) follows the
    /// framebuffer shim that carries its DisplayAttributes, so we pair them by traversal order.
    static func discover() -> [DiscoveredDisplay] {
        // The registry can change while we walk it (e.g. right after login or a dock reconnect),
        // which invalidates the iterator. Retry a few times until a walk completes cleanly.
        for attempt in 0..<5 {
            if let result = walkRegistry() { return result }
            usleep(useconds_t(200_000 * (attempt + 1)))
        }
        return []
    }

    private static func walkRegistry() -> [DiscoveredDisplay]? {
        var iterator = io_iterator_t()
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        defer { IOObjectRelease(root) }
        guard IORegistryEntryCreateIterator(root, kIOServicePlane,
                                            IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }

        var lastAttributes: [String: Any]?
        var results: [DiscoveredDisplay] = []

        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let className = IOObjectCopyClass(entry)?.takeRetainedValue() as String? ?? ""

            if className == "IOMobileFramebufferShim" || className.hasPrefix("AppleCLCD") {
                if let attrs = property(entry, "DisplayAttributes") as? [String: Any] {
                    lastAttributes = attrs
                }
                continue
            }

            guard className == "DCPAVServiceProxy",
                  (property(entry, "Location") as? String) == "External" else { continue }

            let product = (lastAttributes?["ProductAttributes"] as? [String: Any]) ?? [:]
            lastAttributes = nil
            let serial = (product["SerialNumber"] as? NSNumber)?.uint32Value ?? 0
            let alnum = product["AlphanumericSerialNumber"] as? String ?? ""
            let name = product["ProductName"] as? String ?? String(localized: "Externer Monitor")

            guard let channel = DDCChannel(ioService: entry, label: alnum.isEmpty ? "\(serial)" : alnum) else { continue }
            results.append(DiscoveredDisplay(serial: serial, alphanumericSerial: alnum, productName: name,
                                             displayID: matchDisplayID(serial: serial), channel: channel))
        }
        return IOIteratorIsValid(iterator) != 0 ? results : nil
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func matchDisplayID(serial: UInt32) -> CGDirectDisplayID? {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return ids.first { CGDisplayIsBuiltin($0) == 0 && CGDisplaySerialNumber($0) == serial }
    }

    static func screenName(for id: CGDirectDisplayID?) -> String? {
        guard let id else { return nil }
        return NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }?.localizedName
    }
}
