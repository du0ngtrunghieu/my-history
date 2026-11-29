import Foundation
import os

/// Optional async LLM client (Orca Gemini via `agy` CLI / Ollama local / OpenAI-compatible / Gemini REST)
/// for deep poker coaching & conversational Q&A. Gracefully falls back to `AICoach` if unavailable.
public enum LLMCoachClient {
    public enum ClientError: Error, LocalizedError {
        case invalidURL
        case missingAPIKey
        case cliNotFound(String)
        case badResponse(Int, String)
        case emptyOutput

        public var errorDescription: String? {
            switch self {
            case .invalidURL: "URL endpoint không hợp lệ."
            case .missingAPIKey: "Chưa nhập API Key."
            case .cliNotFound(let path): "Không tìm thấy lệnh agy CLI tại \(path)."
            case .badResponse(let code, let msg): "HTTP/Exit \(code): \(msg)"
            case .emptyOutput: "Model không trả về nội dung."
            }
        }
    }

    public static func resolveAgyExecutablePath(configuredPath: String? = nil) -> String? {
        let fm = FileManager.default
        var candidates: [String] = []
        if let configuredPath {
            let trimmed = configuredPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                candidates.append((trimmed as NSString).expandingTildeInPath)
            }
        }
        let homeAgy = fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/agy").path
        candidates.append(contentsOf: [
            homeAgy,
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy"
        ])

        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    public static func listAgyModels(configuredPath: String? = nil) async -> [(id: String, label: String)] {
        guard let agyPath = resolveAgyExecutablePath(configuredPath: configuredPath) else {
            return LLMProvider.orcaRecommendedModels
        }
        do {
            let output = try await runProcess(
                executablePath: agyPath,
                arguments: ["models"],
                timeoutSeconds: 15
            )
            let parsed = parseAgyModelsOutput(output)
            return parsed.isEmpty ? LLMProvider.orcaRecommendedModels : parsed
        } catch {
            return LLMProvider.orcaRecommendedModels
        }
    }

    public static func ask(
        question: String,
        handContext: String,
        config: LLMConfig
    ) async throws -> String {
        let systemPrompt = """
        Bạn là chuyên gia huấn luyện Poker Texas Hold'em bàn Full-Ring 8-10 người tại Việt Nam.
        Thông số bàn: SB = $5 (100₫), BB = $10 (200₫), 1 Buy-in = 1,000 chip ($1,000) = 20,000 VND (20k).
        Hãy trả lời ngắn gọn, súc tích, thực chiến bằng tiếng Việt, giải thích rõ lý do theo vị trí, pot odds, range và cách khai thác đối thủ.
        """
        let userPrompt = """
        Bối cảnh ván bài hiện tại:
        \(handContext)

        Câu hỏi của người chơi:
        \(question)
        """

        switch config.provider {
        case .orcaGeminiCLI:
            return try await callOrcaAgyCLI(system: systemPrompt, user: userPrompt, config: config)
        case .ollama:
            return try await callOllama(system: systemPrompt, user: userPrompt, config: config)
        case .openAICompatible:
            return try await callOpenAI(system: systemPrompt, user: userPrompt, config: config)
        case .gemini:
            return try await callGemini(system: systemPrompt, user: userPrompt, config: config)
        }
    }

    private static func callOrcaAgyCLI(system: String, user: String, config: LLMConfig) async throws -> String {
        guard let agyPath = resolveAgyExecutablePath(configuredPath: config.endpointURL) else {
            throw ClientError.cliNotFound(config.endpointURL)
        }

        let model = config.modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? LLMProvider.orcaGeminiCLI.defaultModel
            : config.modelName.trimmingCharacters(in: .whitespacesAndNewlines)

        let combinedPrompt = """
        \(system)
        QUAN TRỌNG: Chỉ trả lời trực tiếp bằng văn bản tiếng Việt ngắn gọn, rõ ràng, thực chiến, KHÔNG gọi tool hay đọc file.

        \(user)
        """

        // Note: --model and flags MUST precede --print <prompt> because agy treats the next token after --print as the prompt.
        let args = [
            "--model", model,
            "--disable-slash-commands",
            "--print-timeout", "45s",
            "--output-format", "text",
            "--print", combinedPrompt
        ]

        let output = try await runProcess(executablePath: agyPath, arguments: args, timeoutSeconds: 50)
        let cleaned = stripANSIEscapes(output).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            throw ClientError.emptyOutput
        }
        return cleaned
    }

    private static func runProcess(
        executablePath: String,
        arguments: [String],
        timeoutSeconds: Int
    ) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = arguments
                process.currentDirectoryURL = FileManager.default.temporaryDirectory
                process.standardInput = FileHandle.nullDevice

                var env = ProcessInfo.processInfo.environment
                let homeBin = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin").path
                let existingPath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
                env["PATH"] = "\(homeBin):/opt/homebrew/bin:/usr/local/bin:\(existingPath)"
                process.environment = env

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe

                let stdoutData = OSAllocatedUnfairLock(initialState: Data())
                let stderrData = OSAllocatedUnfairLock(initialState: Data())

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                let readGroup = DispatchGroup()
                readGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    stdoutData.withLock { $0 = data }
                    readGroup.leave()
                }

                readGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    stderrData.withLock { $0 = data }
                    readGroup.leave()
                }

                // Safety watchdog in case child ignores --print-timeout
                let timeoutWork = DispatchWorkItem {
                    if process.isRunning {
                        process.terminate()
                    }
                }
                DispatchQueue.global(qos: .utility).asyncAfter(
                    deadline: .now() + .seconds(timeoutSeconds),
                    execute: timeoutWork
                )

                process.waitUntilExit()
                timeoutWork.cancel()
                readGroup.wait()

                let outStr = String(data: stdoutData.withLock { $0 }, encoding: .utf8) ?? ""
                let errStr = String(data: stderrData.withLock { $0 }, encoding: .utf8) ?? ""

                if process.terminationStatus != 0 {
                    let msg = errStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? outStr.trimmingCharacters(in: .whitespacesAndNewlines)
                        : errStr.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(throwing: ClientError.badResponse(Int(process.terminationStatus), msg))
                    return
                }

                continuation.resume(returning: outStr)
            }
        }
    }

    private static func parseAgyModelsOutput(_ raw: String) -> [(id: String, label: String)] {
        let clean = stripANSIEscapes(raw)
        var results: [(id: String, label: String)] = []
        var seen: Set<String> = []
        for line in clean.components(separatedBy: .newlines) {
            let normalized = line
                .replacingOccurrences(of: "\r", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalized.isEmpty,
                  !normalized.contains("Fetching available models") else { continue }

            let parts = normalized.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
            guard let idPart = parts.first else { continue }
            let id = String(idPart)
            guard id.contains("-") else { continue }
            let label = parts.count > 1
                ? String(parts[1]).trimmingCharacters(in: .whitespaces)
                : id
            if seen.insert(id).inserted {
                results.append((id, label))
            }
        }
        return results
    }

    private static func stripANSIEscapes(_ text: String) -> String {
        text.replacingOccurrences(
            of: "\u{001B}\\[[0-9;?]*[A-Za-z]",
            with: "",
            options: .regularExpression
        )
    }

    private static func callOllama(system: String, user: String, config: LLMConfig) async throws -> String {
        guard let url = URL(string: config.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw ClientError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload: [String: Any] = [
            "model": config.modelName,
            "stream": false,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ClientError.emptyOutput }
        guard (200...299).contains(http.statusCode) else {
            throw ClientError.badResponse(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let message = json["message"] as? [String: Any],
           let content = message["content"] as? String,
           !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        throw ClientError.emptyOutput
    }

    private static func callOpenAI(system: String, user: String, config: LLMConfig) async throws -> String {
        guard let url = URL(string: config.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw ClientError.invalidURL
        }
        let apiKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw ClientError.missingAPIKey }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let payload: [String: Any] = [
            "model": config.modelName,
            "temperature": 0.4,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ClientError.emptyOutput }
        guard (200...299).contains(http.statusCode) else {
            throw ClientError.badResponse(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let choices = json["choices"] as? [[String: Any]],
           let first = choices.first,
           let message = first["message"] as? [String: Any],
           let content = message["content"] as? String,
           !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        throw ClientError.emptyOutput
    }

    private static func callGemini(system: String, user: String, config: LLMConfig) async throws -> String {
        let base = config.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let apiKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw ClientError.missingAPIKey }
        let fullStr = "\(base)/\(config.modelName):generateContent?key=\(apiKey)"
        guard let url = URL(string: fullStr) else { throw ClientError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload: [String: Any] = [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": [["parts": [["text": user]]]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ClientError.emptyOutput }
        guard (200...299).contains(http.statusCode) else {
            throw ClientError.badResponse(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let candidates = json["candidates"] as? [[String: Any]],
           let first = candidates.first,
           let content = first["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]],
           let text = parts.first?["text"] as? String,
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        throw ClientError.emptyOutput
    }
}
