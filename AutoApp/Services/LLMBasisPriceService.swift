import Foundation

final class LLMBasisPriceService {
    private let urlSession: URLSession
    private let requestTimeout: TimeInterval = 120
    private let resourceTimeout: TimeInterval = 240
    private let maxTimeoutRetries = 1
    private let baseRetryDelay: TimeInterval = 2
    private let runsPerEstimate = 5
    private let primaryModel = "gpt-5"
    private let fallbackModel = "gpt-5"
    private let chatPrimaryModel = "gpt-4o-search-preview"
    private let chatFallbackModel = "gpt-4o-mini-search-preview"
    private let preferChatCompletionsForWebSearch = false

    init(session: URLSession? = nil) {
        if let session {
            self.urlSession = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = requestTimeout
            configuration.timeoutIntervalForResource = resourceTimeout
            configuration.waitsForConnectivity = true
            configuration.httpShouldUsePipelining = true
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.urlSession = URLSession(configuration: configuration)
        }
    }

    enum ServiceError: Error, LocalizedError {
        case missingApiKey
        case invalidResponse(String)
        case decodingFailed

        var errorDescription: String? {
            switch self {
            case .missingApiKey:
                return "Kein OpenAI API‑Key gesetzt."
            case .invalidResponse(let message):
                return "Ungültige Antwort: \(message)"
            case .decodingFailed:
                return "Antwort konnte nicht gelesen werden."
            }
        }
    }

    func fetchFinalBasisPrice(brand: String,
                              model: String,
                              engineVariant: String?,
                              horsepower: String?,
                              mileageKm: Int,
                              firstRegistrationYear: Int,
                              trimline: String?) async throws -> Double {
        guard let apiKey = UserDefaults.standard.string(forKey: "openai_api_key"), !apiKey.isEmpty else {
            throw ServiceError.missingApiKey
        }

        let prompts = buildPromptVariants(brand: brand,
                                          model: model,
                                          engineVariant: engineVariant,
                                          horsepower: horsepower,
                                          mileageKm: mileageKm,
                                          firstRegistrationYear: firstRegistrationYear,
                                          trimline: trimline)
        var results: [Double] = []
        results.reserveCapacity(prompts.count)

        for prompt in prompts {
            try Task.checkCancellation()
            do {
                let price = try await runSingleEstimate(prompt: prompt, apiKey: apiKey)
                results.append(price)
            } catch {
                #if DEBUG
                print("[OpenAI] Lauf fehlschlug, fahre fort: \(error.localizedDescription)")
                #endif
                continue
            }
        }

        guard !results.isEmpty else {
            throw ServiceError.decodingFailed
        }
        let sorted = results.sorted()
        let n = sorted.count
        if n % 2 == 1 {
            return sorted[n/2]
        } else {
            let a = sorted[n/2 - 1]
            let b = sorted[n/2]
            return (a + b) / 2.0
        }
    }


    private func runSingleEstimate(prompt: String, apiKey: String) async throws -> Double {
        var lastError: Error = ServiceError.invalidResponse("Unbekannter Fehler")
        var shouldTryWebSearch = false
        var shouldForceToolChoice = true
        var toolTypePreference = "web_search_preview" // fallback auf "web_search" falls nicht unterstützt
        // Try Chat Completions path first for guaranteed web-search models
        if preferChatCompletionsForWebSearch {
            do {
                return try await runSingleEstimateChatCompletions(prompt: prompt, apiKey: apiKey)
            } catch {
                #if DEBUG
                print("[OpenAI] ChatCompletions WebSearch Fallback: \(error.localizedDescription)")
                #endif
            }
        }

        for (index, model) in [primaryModel, fallbackModel].enumerated() {
            var includeWebSearch = shouldTryWebSearch
            var includeToolChoice = shouldForceToolChoice && model.contains("mini")
            var toolType = toolTypePreference
            while true {
                do {
                    let body = makeRequestBody(apiModel: model,
                                               prompt: prompt,
                                               includeWebSearch: includeWebSearch,
                                               toolType: toolType,
                                               forceToolChoice: includeToolChoice)
                    return try await performRequest(body: body, prompt: prompt, apiKey: apiKey)
                } catch {
                    if includeToolChoice, toolChoiceUnsupported(in: error) || toolChoiceNotAllowedForModel(in: error) {
                        shouldForceToolChoice = false
                        includeToolChoice = false
                        continue
                    }
                    if includeWebSearch, webSearchUnsupported(in: error) {
                        shouldTryWebSearch = false
                        includeWebSearch = false
                        includeToolChoice = false
                        continue
                    }
                    if includeWebSearch, webSearchPreviewUnsupported(in: error, triedType: toolType) {
                        toolTypePreference = (toolType == "web_search_preview") ? "web_search" : "web_search_preview"
                        toolType = toolTypePreference
                        includeToolChoice = false // falls der Wechsel dennoch tool_choice nicht erlaubt
                        continue
                    }
                    lastError = error
                    if index == 0 {
                        #if DEBUG
                        print("[OpenAI] \(model) Fehler: \(error.localizedDescription)")
                        #endif
                    }
                    break
                }
            }
        }

        if let service = lastError as? ServiceError {
            throw service
        }
        if let urlError = lastError as? URLError {
            throw ServiceError.invalidResponse(urlError.localizedDescription)
        }
        throw ServiceError.invalidResponse(lastError.localizedDescription)
    }

    private func runSingleEstimateChatCompletions(prompt: String, apiKey: String) async throws -> Double {
        var lastError: Error = ServiceError.invalidResponse("Unbekannter Fehler")
        for model in [chatPrimaryModel, chatFallbackModel] {
            do {
                let body = makeChatRequestBody(apiModel: model, prompt: prompt)
                return try await executeChatRequest(body: body, prompt: prompt, apiKey: apiKey)
            } catch {
                lastError = error
                #if DEBUG
                print("[OpenAI] Chat model \(model) Fehler: \(error.localizedDescription)")
                #endif
                continue
            }
        }
        throw lastError
    }

    private func makeRequestBody(apiModel: String,
                                 prompt: String,
                                 includeWebSearch: Bool,
                                 toolType: String,
                                 forceToolChoice: Bool) -> [String: Any] {
        let systemMessage: [String: Any] = [
            "role": "system",
            "content": [
                ["type": "input_text", "text": "Du bist ein Fahrzeugbewerter. Antworte ausschließlich mit einer Zahl (Eurobetrag, ohne Zusatztext). Nutze keine Websuche." ]
            ]
        ]

        let userMessage: [String: Any] = [
            "role": "user",
            "content": [
                ["type": "input_text", "text": prompt]
            ]
        ]

        var body: [String: Any] = [
            "model": apiModel,
            "input": [systemMessage, userMessage]
        ]
        if includeWebSearch {
            body["tools"] = [["type": toolType]]
            if forceToolChoice {
                // neuere Doku-Form: tool_choice = { type: "web_search_preview" }
                body["tool_choice"] = ["type": toolType]
            }
        }
        if apiModel.lowercased().hasPrefix("gpt-5") {
            body["reasoning"] = ["effort": "medium"]
            body["text"] = [
                "format": ["type": "text"],
                "verbosity": "low"
            ]
        }
        return body
    }

    private func makeChatRequestBody(apiModel: String, prompt: String) -> [String: Any] {
        return [
            "model": apiModel,
            "messages": [
                ["role": "user", "content": prompt + "\nAntworte ausschließlich als Zahl (z. B. 9500). Du darfst nicht das Netz durchsuchen." ]
            ],
            
        ]
    }

    private func buildPromptVariants(brand: String,
                                     model: String,
                                     engineVariant: String?,
                                     horsepower: String?,
                                     mileageKm: Int,
                                     firstRegistrationYear: Int,
                                     trimline: String?) -> [String] {
        let cleanBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let vehicleName = [cleanBrand, cleanModel].filter { !$0.isEmpty }.joined(separator: " ")
        let year = max(1900, firstRegistrationYear)
        let mileageFormatted = format(number: max(0, mileageKm))
        let engineText = engineVariant?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hpText = sanitizeHorsepower(horsepower)
        let enginePart: String = {
            if let e = engineText, !e.isEmpty, let hp = hpText { return "einem \(e) Motor mit \(hp)" }
            if let e = engineText, !e.isEmpty { return "einem \(e) Motor" }
            if let hp = hpText { return "einem Motor mit \(hp)" }
            return "einem Motor"
        }()
        let trimPart: String = {
            if let t = trimline?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t }
            return "normaler Ausstattung"
        }()
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "dd.MM.yyyy"
        let today = dateFormatter.string(from: Date())

        let basePrompt = "Was ist ein \(vehicleName) Erstzulassung \(year) mit \(mileageFormatted) Kilometern runter, \(enginePart), \(trimPart), Stand heute \(today) wert. Zustand ist altersentsprechend.\nAntworte nur mit dem vollen Eurobetrag. Keine Erklärungen und keine Preisspanne.\nDu darfst nicht das Netz durchsuchen. Nur inneres Wissen plus potentielle Abschreibung aufgrund des Knowledge cutoffs."

        let count = runsPerEstimate
        return Array(repeating: basePrompt, count: count)
    }

    private func engineDescription(from engineVariant: String?) -> String? {
        guard let trimmed = engineVariant?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return "einem \(trimmed) Motor"
    }

    private func sanitizeHorsepower(_ horsepower: String?) -> String? {
        guard let raw = horsepower?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let digits = raw.filter { $0.isNumber }
        guard !digits.isEmpty, let value = Int(digits) else {
            return nil
        }
        return "\(value) PS"
    }

    private func equipmentDescription(from trimline: String?) -> String {
        guard let trimmed = trimline?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return "Standardausstattung"
        }
        return "Ausstattung \(trimmed)"
    }

    // Keine Bounds mehr nötig; wir nutzen die exakten Eingaben

    private func format(number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "."
        formatter.maximumFractionDigits = 0
        formatter.minimumFractionDigits = 0
        formatter.locale = Locale(identifier: "de_DE")
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    private func performRequest(body: [String: Any], prompt: String, apiKey: String) async throws -> Double {
        var attempt = 0
        var lastError: Error?
        while attempt <= maxTimeoutRetries {
            do {
                return try await executeRequest(body: body, prompt: prompt, apiKey: apiKey)
            } catch {
                lastError = error
                if shouldRetry(error: error, attempt: attempt) {
                    attempt += 1
                    let delay = baseRetryDelay * pow(2.0, Double(attempt - 1))
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000.0))
                    continue
                }
                if let serviceError = error as? ServiceError {
                    throw serviceError
                }
                if let urlError = error as? URLError {
                    throw ServiceError.invalidResponse(urlError.localizedDescription)
                }
                throw error
            }
        }
        if let serviceError = lastError as? ServiceError {
            throw serviceError
        }
        if let urlError = lastError as? URLError {
            throw ServiceError.invalidResponse(urlError.localizedDescription)
        }
        throw lastError ?? ServiceError.invalidResponse("Unbekannter Fehler")
    }

    private func executeRequest(body: [String: Any], prompt: String, apiKey: String) async throws -> Double {
        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/responses")!)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = requestTimeout
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.invalidResponse("keine HTTP-Antwort")
        }
        let raw = String(data: data, encoding: .utf8) ?? ""
        if !(200..<300).contains(http.statusCode) {
            let message = raw.isEmpty ? "status \(http.statusCode)" : raw
            throw ServiceError.invalidResponse(message)
        }
        if let price = parsePrice(from: data, excluding: [prompt]) {
            return price
        }
        #if DEBUG
        if !raw.isEmpty {
            let preview = raw.count > 2000 ? String(raw.prefix(2000)) + "…" : raw
            print("[OpenAI] Parsing schlug fehl. Response-Vorschau:\n\(preview)")
        }
        #endif
        throw ServiceError.decodingFailed
    }


    private func executeChatRequest(body: [String: Any], prompt: String, apiKey: String) async throws -> Double {
        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = requestTimeout
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.invalidResponse("keine HTTP-Antwort")
        }
        let raw = String(data: data, encoding: .utf8) ?? ""
        if !(200..<300).contains(http.statusCode) {
            let message = raw.isEmpty ? "status \(http.statusCode)" : raw
            throw ServiceError.invalidResponse(message)
        }

        if let price = parseChatPrice(from: data, excluding: [prompt]) {
            return price
        }
        #if DEBUG
        if !raw.isEmpty {
            let preview = raw.count > 2000 ? String(raw.prefix(2000)) + "…" : raw
            print("[OpenAI] Chat Parsing schlug fehl. Response-Vorschau:\n\(preview)")
        }
        #endif
        throw ServiceError.decodingFailed
    }

    //

    private func shouldRetry(error: Error, attempt: Int) -> Bool {
        guard attempt < maxTimeoutRetries else { return false }
        if let urlError = error as? URLError {
            return urlError.code == .timedOut ||
                   urlError.code == .cannotConnectToHost ||
                   urlError.code == .networkConnectionLost
        }
        if case ServiceError.invalidResponse(let message) = error {
            return message.lowercased().contains("timed out")
        }
        return false
    }

    private func webSearchUnsupported(in error: Error) -> Bool {
        if case ServiceError.invalidResponse(let message) = error {
            let lower = message.lowercased()
            if lower.contains("web_search") && (lower.contains("unknown parameter") || lower.contains("not supported")) {
                return true
            }
            if lower.contains("tools") && lower.contains("web_search") && lower.contains("unknown") {
                return true
            }
        }
        return false
    }

    private func toolChoiceUnsupported(in error: Error) -> Bool {
        if case ServiceError.invalidResponse(let message) = error {
            let lower = message.lowercased()
            return lower.contains("tool_choice") && lower.contains("unknown parameter")
        }
        return false
    }

    private func toolChoiceNotAllowedForModel(in error: Error) -> Bool {
        if case ServiceError.invalidResponse(let message) = error {
            let lower = message.lowercased()
            // e.g. "Tool choices other than 'auto' are not supported ... for model 'gpt-5' ... 'web_search_preview'"
            return lower.contains("tool choices other than 'auto'") ||
                   (lower.contains("tool choices") && lower.contains("not supported"))
        }
        return false
    }

    private func webSearchPreviewUnsupported(in error: Error, triedType: String) -> Bool {
        if case ServiceError.invalidResponse(let message) = error {
            let lower = message.lowercased()
            // unknown or unsupported tool type
            if lower.contains("unknown") || lower.contains("unsupported") {
                if lower.contains("web_search_preview") && triedType == "web_search_preview" { return true }
                if lower.contains("web_search") && triedType == "web_search" { return true }
            }
        }
        return false
    }

    private func parsePrice(from data: Data, excluding: [String]) -> Double? {
        if let json = try? JSONSerialization.jsonObject(with: data, options: []) {
            // 1) Direct top-level helpers
            if let dict = json as? [String: Any] {
                // output_text
                if let s = dict["output_text"] as? String, let v = extractPrice(from: s) { return v }
                // content: [ { type: output_text, text: "..." }, ... ]
                if let content = dict["content"] as? [Any] {
                    if let v = extractPriceFromContentArray(content) { return v }
                }
                // output: [ { role: assistant, content: [...] }, ... ]
                if let output = dict["output"] as? [Any] {
                    for item in output {
                        if let msg = item as? [String: Any], let content = msg["content"] as? [Any] {
                            if let v = extractPriceFromContentArray(content) { return v }
                        }
                    }
                }
                // choices -> message -> content
                if let choices = dict["choices"] as? [Any] {
                    for choice in choices {
                        if let c = choice as? [String: Any] {
                            if let message = c["message"] as? [String: Any], let content = message["content"] as? [Any] {
                                if let v = extractPriceFromContentArray(content) { return v }
                            }
                            if let delta = c["delta"] as? [String: Any], let content = delta["content"] as? [Any] {
                                if let v = extractPriceFromContentArray(content) { return v }
                            }
                            if let text = c["text"] as? String, let v = extractPrice(from: text) { return v }
                        }
                    }
                }
            }

            // 2) Generic crawl over assistant-only text
            let texts = extractTexts(from: json, excluding: excluding)
            if let price = findPrice(in: texts) {
                return price
            }
        }
        if let string = String(data: data, encoding: .utf8) {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            if excluding.contains(trimmed) || excluding.contains(where: { $0.contains(trimmed) }) || excluding.contains(where: { trimmed.contains($0) }) {
                return nil
            }
            if let v = extractPrice(from: trimmed), isPlausiblePrice(v) { return v }
            return nil
        }
        return nil
    }

    //

    private func extractPriceFromContentArray(_ content: [Any]) -> Double? {
        for part in content {
            if let d = part as? [String: Any] {
                if let t = d["type"] as? String, t.lowercased().contains("output_text"),
                   let s = d["text"] as? String, let v = extractPrice(from: s) {
                    return v
                }
                if let s = d["text"] as? String, let v = extractPrice(from: s) { return v }
            } else if let s = part as? String, let v = extractPrice(from: s) {
                return v
            }
        }
        return nil
    }

    private func parseChatPrice(from data: Data, excluding: [String]) -> Double? {
        // Try the usual chat.completions shape
        if let dict = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
           let choices = dict["choices"] as? [Any],
           let first = choices.first as? [String: Any] {
            if let msg = first["message"] as? [String: Any] {
                if let content = msg["content"] as? String {
                    if let v = extractPrice(from: content), isPlausiblePrice(v) { return v }
                }
                if let contentArr = msg["content"] as? [Any] {
                    if let v = extractPriceFromContentArray(contentArr) { return v }
                }
            }
        }
        // Fallback to generic
        return extractPrice(from: String(data: data, encoding: .utf8) ?? "")
    }

    //

    //

    //

    private func extractTexts(from value: Any, excluding: [String], isAssistantContext: Bool = false) -> [String] {
        if let str = value as? String {
            guard isAssistantContext else { return [] }
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if excluding.contains(trimmed) { return [] }
            if excluding.contains(where: { $0.contains(trimmed) }) { return [] }
            if excluding.contains(where: { trimmed.contains($0) }) { return [] }
            return [trimmed]
        }
        if let dict = value as? [String: Any] {
            if let role = (dict["role"] as? String)?.lowercased(), role == "user" {
                return []
            }
            if let type = (dict["type"] as? String)?.lowercased(), type.contains("input"), !type.contains("output") {
                return []
            }
            var nextIsAssistant = isAssistantContext
            if let role = (dict["role"] as? String)?.lowercased(), role == "assistant" {
                nextIsAssistant = true
            }
            if let type = (dict["type"] as? String)?.lowercased(), type.contains("output") || type.contains("assistant") {
                nextIsAssistant = true
            }
            if let name = (dict["name"] as? String)?.lowercased(), name.contains("assistant") {
                nextIsAssistant = true
            }
            var collected: [String] = []
            let preferredKeys = ["output", "response", "choices", "messages", "content", "text", "delta", "result"]
            let assistantKeys: Set<String> = ["output", "response", "choices", "content", "delta", "result"]
            for key in preferredKeys {
                if key == "input" { continue }
                if let child = dict[key] {
                    let childIsAssistant = nextIsAssistant || assistantKeys.contains(key)
                    collected.append(contentsOf: extractTexts(from: child, excluding: excluding, isAssistantContext: childIsAssistant))
                }
            }
            for (key, child) in dict where !preferredKeys.contains(key) && key != "input" {
                collected.append(contentsOf: extractTexts(from: child, excluding: excluding, isAssistantContext: nextIsAssistant))
            }
            return collected
        }
        if let array = value as? [Any] {
            return array.flatMap { element in
                extractTexts(from: element, excluding: excluding, isAssistantContext: isAssistantContext)
            }
        }
        return []
    }

    private func findPrice(in texts: [String]) -> Double? {
        let preferred = texts.filter { containsCurrencyHint(in: $0) }
        for text in preferred {
            if let price = extractPrice(from: text), isPlausiblePrice(price) {
                return price
            }
        }
        for text in texts {
            if let price = extractPrice(from: text), isPlausiblePrice(price) {
                return price
            }
        }
        return nil
    }

    private func containsCurrencyHint(in text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("€") || lower.contains("eur") || lower.contains("euro")
    }

    private func extractPrice(from text: String) -> Double? {
        let range = NSRange(text.startIndex..., in: text)
        if let match = Self.numberBeforeCurrencyRegex.firstMatch(in: text, options: [], range: range),
           let valueRange = Range(match.range(at: 1), in: text) {
            return parseEuroAmount(String(text[valueRange]))
        }
        if let match = Self.numberAfterCurrencyRegex.firstMatch(in: text, options: [], range: range),
           let valueRange = Range(match.range(at: 1), in: text) {
            return parseEuroAmount(String(text[valueRange]))
        }
        if let match = Self.standaloneNumberRegex.firstMatch(in: text, options: [], range: range),
           let valueRange = Range(match.range(at: 0), in: text) {
            return parseEuroAmount(String(text[valueRange]))
        }
        return nil
    }

    private func parseEuroAmount(_ string: String) -> Double? {
        var sanitized = string.replacingOccurrences(of: "[^0-9,\\.]", with: "", options: .regularExpression)
        guard !sanitized.isEmpty else { return nil }
        if sanitized.contains(",") && sanitized.contains(".") {
            sanitized = sanitized.replacingOccurrences(of: ".", with: "")
            sanitized = sanitized.replacingOccurrences(of: ",", with: ".")
        } else if sanitized.contains(",") {
            let components = sanitized.split(separator: ",")
            if components.count == 2, components[1].count == 3 {
                sanitized = sanitized.replacingOccurrences(of: ",", with: "")
            } else {
                sanitized = sanitized.replacingOccurrences(of: ",", with: ".")
            }
        } else if sanitized.contains(".") {
            let components = sanitized.split(separator: ".")
            if components.count > 1, components.last?.count == 3 {
                sanitized = sanitized.replacingOccurrences(of: ".", with: "")
            }
        }
        return Double(sanitized)
    }

    private static let numberBeforeCurrencyRegex: NSRegularExpression = {
        let pattern = #"(?i)(\d+(?:[.\s]\d{3})*(?:[,.]\d+)?)(?:\s*(?:€|eur|euro))"#
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    private static let numberAfterCurrencyRegex: NSRegularExpression = {
        let pattern = #"(?i)(?:€|eur|euro)\s*(\d+(?:[.\s]\d{3})*(?:[,.]\d+)?)"#
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    private static let standaloneNumberRegex: NSRegularExpression = {
        let pattern = #"(?i)^\s*\d+(?:[.,]\d+)?\s*$"#
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    private func isPlausiblePrice(_ v: Double) -> Bool {
        return v >= 100 && v <= 300_000
    }
}
