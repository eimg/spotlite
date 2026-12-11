import Foundation
import Darwin

public struct Listener: Hashable, Sendable, Identifiable {
    public var id: String { "\(pid):\(port)" }
    public let port: Int
    public let pid: Int32
    public let name: String
    let started: UInt64

    public var directory: String? {
        var paths = proc_vnodepathinfo()
        let size = Int32(MemoryLayout.size(ofValue: paths))
        guard started != 0, proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &paths, size) == size else { return nil }
        let path = withUnsafeBytes(of: &paths.pvi_cdir.vip_path) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        return path.isEmpty || path == "/" ? nil : (path as NSString).abbreviatingWithTildeInPath
    }

    public func matches(_ query: String) -> Bool {
        query.isEmpty || String(port).hasPrefix(query) || name.localizedCaseInsensitiveContains(query)
    }
}

public enum Ports {
    public enum Failure: LocalizedError {
        case read, changed, denied
        public var errorDescription: String? {
            switch self {
            case .read: "Couldn’t read local TCP listeners. Press ⌘R to retry."
            case .changed: "That listener changed. Refresh before trying again."
            case .denied: "macOS didn’t allow that process to be stopped."
            }
        }
    }

    static func identity(_ pid: Int32) -> UInt64 {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout.size(ofValue: info))
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
              info.pbi_uid == getuid() else { return 0 }
        return info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
    }

    public static func scan() throws -> [Listener] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        task.arguments = ["-nP", "-a", "-u", String(getuid()), "-iTCP", "-sTCP:LISTEN", "-Fpcn"]
        let output = Pipe()
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        try task.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 || (task.terminationStatus == 1 && data.isEmpty) else { throw Failure.read }
        return parse(String(decoding: data, as: UTF8.self))
    }

    static func parse(_ text: String) -> [Listener] {
        var pid: Int32 = 0, name = "", start: UInt64 = 0
        var listeners = Set<Listener>()
        for line in text.split(separator: "\n") {
            let value = line.dropFirst()
            switch line.first {
            case "p":
                pid = Int32(value) ?? 0
                name = ""
                start = pid > 1 ? identity(pid) : 0
            case "c": name = String(value)
            case "n":
                if pid > 1, !name.isEmpty, let suffix = value.split(separator: ":").last,
                   let port = Int(suffix), (1...65535).contains(port) {
                    listeners.insert(Listener(port: port, pid: pid, name: name, started: start))
                }
            default: break
            }
        }
        return listeners.sorted { ($0.port, $0.pid) < ($1.port, $1.pid) }
    }

    public static func terminate(_ listener: Listener) throws {
        guard listener.pid > 1, listener.pid != getpid(), listener.started > 0,
              try scan().contains(listener), identity(listener.pid) == listener.started else { throw Failure.changed }
        guard Darwin.kill(listener.pid, SIGTERM) == 0 else { throw Failure.denied }
    }
}
