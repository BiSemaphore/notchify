import Foundation

struct PortProcess: Identifiable, Equatable {
    let id = UUID()
    let pid: Int32
    let command: String
}

/// Looks up which process is listening on a TCP port via `lsof`, and can kill it.
/// The app is un-sandboxed, so shelling out is allowed.
enum PortPeek {
    static func processes(onPort port: Int, completion: @escaping ([PortProcess]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            // `+c 0` prints the full command name; lsof truncates it to 9 chars otherwise.
            let output = run("/usr/sbin/lsof", ["+c", "0", "-nP", "-iTCP:\(port)", "-sTCP:LISTEN"])
            var result: [PortProcess] = []
            var seen = Set<Int32>()
            // Skip the header line; columns are: COMMAND PID USER ...
            for line in output.split(separator: "\n").dropFirst() {
                let cols = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                guard cols.count >= 2, let pid = Int32(cols[1]) else { continue }
                if seen.insert(pid).inserted {
                    // lsof escapes spaces in names ("Google\x20Chrome") so columns stay split.
                    let command = cols[0].replacingOccurrences(of: "\\x20", with: " ")
                    result.append(PortProcess(pid: pid, command: command))
                }
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    static func kill(_ pid: Int32, completion: @escaping () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            _ = run("/bin/kill", ["-9", "\(pid)"])
            DispatchQueue.main.async { completion() }
        }
    }

    private static func run(_ launchPath: String, _ arguments: [String]) -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: launchPath)
        task.arguments = arguments
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
        } catch {
            return ""
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
