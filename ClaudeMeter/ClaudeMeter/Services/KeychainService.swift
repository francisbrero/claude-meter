import Foundation

enum KeychainService {
    static func accessToken(for provider: Provider) -> String? {
        switch provider {
        case .claude:
            return read("Claude Code-credentials").flatMap { token(in: $0, for: .claude) }
                ?? read("Claude Code").flatMap { token(in: $0, for: .claude) }
        case .codex:
            if let data = read("Codex Auth"), let token = token(in: data, for: .codex, allowPlainText: true) {
                return token
            }
            let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/auth.json")
            return (try? Data(contentsOf: file)).flatMap { token(in: $0, for: .codex) }
        }
    }

    static func token(in data: Data, for provider: Provider, allowPlainText: Bool = false) -> String? {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let value: String?
        switch provider {
        case .claude:
            value = (json?["claudeAiOauth"] as? [String: Any])?["accessToken"] as? String
        case .codex:
            if let json {
                value = (json["tokens"] as? [String: Any])?["access_token"] as? String
                    ?? json["access_token"] as? String ?? json["token"] as? String
            } else {
                value = allowPlainText ? String(data: data, encoding: .utf8) : nil
            }
        }
        guard let token = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty, !token.contains(where: \.isWhitespace), !token.hasPrefix("{") else { return nil }
        return token
    }

    // Use the same Keychain access path as the CLIs, away from the main actor.
    private static func read(_ service: String) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", service, "-w"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? data : nil
        } catch {
            return nil
        }
    }
}
