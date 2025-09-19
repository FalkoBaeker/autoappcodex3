import Foundation
import UIKit

struct LLMImageAnalysisResult: Decodable {
    let positives: [String]
    let negatives: [String]
    let inconsistencies: [String]
}

final class LLMImageAnalysisService {
    enum ServiceError: Error, LocalizedError {
        case missingApiKey
        case invalidRequest(String)
        case decodingFailed

        var errorDescription: String? {
            switch self {
            case .missingApiKey: return "Kein OpenAI API-Key gesetzt."
            case .invalidRequest(let s): return "Ungültige Bildanalyse-Antwort: \(s)"
            case .decodingFailed: return "Bildanalyse konnte nicht gelesen werden."
            }
        }
    }

    private let urlSession: URLSession
    private let requestTimeout: TimeInterval = 120
    private let resourceTimeout: TimeInterval = 240
    private let maxTimeoutRetries = 1
    private let baseRetryDelay: TimeInterval = 2
    private let maxImagesPerRequest = 2
    private let maxConcurrentRequests = 3
    private let maxHighDetailImages = 2
    private let maxImageDimension: CGFloat = 512
    private let jpegQuality: CGFloat = 0.5
    private let maxTotalImageBytes = 900_000
    private let fallbackImageDimension: CGFloat = 384
    private let fallbackJpegQuality: CGFloat = 0.45

    private struct ImageCandidate {
        let originalIndex: Int
        let data: Data
        let base64: String
        let originalSize: CGSize
        let scaledSize: CGSize
    }

    private struct PreparedImage {
        let originalIndex: Int
        let data: Data
        let base64: String
        let byteCount: Int
        let detail: String
    }

    private struct AnalysisTaskResult {
        let indices: [Int]
        let result: Result<LLMImageAnalysisResult, Error>
    }

    private struct DownsampledImage {
        let data: Data
        let originalSize: CGSize
        let scaledSize: CGSize
    }

    init(session: URLSession? = nil) {
        if let session {
            self.urlSession = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = requestTimeout
            configuration.timeoutIntervalForResource = resourceTimeout
            configuration.waitsForConnectivity = true
            if #unavailable(iOS 18.4) {
                configuration.httpShouldUsePipelining = true
            }
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.urlSession = URLSession(configuration: configuration)
        }
    }

    func analyze(vehicle: Vehicle, images: [UIImage], notedDefects: [Defect]) async throws -> ImageAnalysisSummary {
        guard let apiKey = UserDefaults.standard.string(forKey: "openai_api_key"), !apiKey.isEmpty else {
            throw ServiceError.missingApiKey
        }
        guard !images.isEmpty else { return ImageAnalysisSummary() }

        let preparedImages = prepareImages(images)
        guard !preparedImages.isEmpty else { return ImageAnalysisSummary() }
        let batches = chunk(preparedImages: preparedImages, size: maxImagesPerRequest)
        guard !batches.isEmpty else { return ImageAnalysisSummary() }

        let (rawPositives, rawNegatives, rawInconsistencies) = await analyze(batches: batches,
                                                                            vehicle: vehicle,
                                                                            defects: notedDefects,
                                                                            apiKey: apiKey)

        let cleanedPositives = filterPoints(rawPositives,
                                            limit: 5,
                                            dropNegationStatements: true,
                                            defaultMessage: "Keine kaufrelevanten positiven Merkmale ersichtlich.")
        let cleanedNegatives = filterPoints(rawNegatives,
                                            limit: 5,
                                            dropNegationStatements: true,
                                            defaultMessage: "Keine kaufrelevanten Mängel ersichtlich.")
        let cleanedInconsistencies = filterPoints(rawInconsistencies,
                                                  limit: 3,
                                                  dropNegationStatements: true,
                                                  defaultMessage: nil)

        return ImageAnalysisSummary(
            positives: cleanedPositives,
            negatives: cleanedNegatives,
            inconsistencies: cleanedInconsistencies
        )
    }

    private func analyze(batches: [[PreparedImage]],
                         vehicle: Vehicle,
                         defects: [Defect],
                         apiKey: String) async -> ([String], [String], [String]) {
        await withTaskGroup(of: AnalysisTaskResult.self, returning: ([String], [String], [String]).self) { group in
            var positives: [String] = []
            var negatives: [String] = []
            var inconsistencies: [String] = []

            let indexMap = batches
                .flatMap { $0 }
                .reduce(into: [Int: PreparedImage]()) { dict, prepared in
                    dict[prepared.originalIndex] = prepared
                }

            var fallbackIndices = Set<Int>()
            var failureMessages: [Int: String] = [:]

            var iterator = batches.makeIterator()
            let initial = max(1, min(maxConcurrentRequests, batches.count))

            func schedule(_ batch: [PreparedImage]) {
                group.addTask {
                    do {
                        try Task.checkCancellation()
                        let body = try self.makeRequestBody(vehicle: vehicle,
                                                             preparedImages: batch,
                                                             defects: defects)
                        let result = try await self.performRequest(body: body, apiKey: apiKey)
                        return AnalysisTaskResult(indices: batch.map { $0.originalIndex }, result: .success(result))
                    } catch {
                        return AnalysisTaskResult(indices: batch.map { $0.originalIndex }, result: .failure(error))
                    }
                }
            }

            for _ in 0..<initial {
                if let next = iterator.next() {
                    schedule(next)
                }
            }

            while let outcome = await group.next() {
                switch outcome.result {
                case .success(let result):
                    appendUnique(result.positives, to: &positives)
                    appendUnique(result.negatives, to: &negatives)
                    appendUnique(result.inconsistencies, to: &inconsistencies)
                case .failure(let error):
                    let message = errorMessage(from: error)
                    for index in outcome.indices {
                        fallbackIndices.insert(index)
                        failureMessages[index] = message
                    }
                }

                if let next = iterator.next() {
                    schedule(next)
                }
            }

            if !fallbackIndices.isEmpty {
                let fallbackImages = fallbackIndices
                    .compactMap { indexMap[$0] }
                    .sorted { $0.originalIndex < $1.originalIndex }
                let fallback = await retryIndividually(fallbackImages,
                                                       vehicle: vehicle,
                                                       defects: defects,
                                                       apiKey: apiKey)
                appendUnique(fallback.positives, to: &positives)
                appendUnique(fallback.negatives, to: &negatives)
                appendUnique(fallback.inconsistencies, to: &inconsistencies)

                for index in fallback.succeeded {
                    failureMessages.removeValue(forKey: index)
                }
                for (index, message) in fallback.failed {
                    failureMessages[index] = message
                }
            }

            for (index, message) in failureMessages.sorted(by: { $0.key < $1.key }) {
                appendUnique(["Bild \(index + 1): Analyse nicht möglich (\(message))."], to: &negatives)
            }

            return (positives, negatives, inconsistencies)
        }
    }

    private func prepareImages(_ images: [UIImage]) -> [PreparedImage] {
        var candidates: [ImageCandidate] = []
        candidates.reserveCapacity(images.count)

        for (index, image) in images.enumerated() {
            guard let downsampled = downsampledImage(image) else { continue }
            let base64 = downsampled.data.base64EncodedString()
            let candidate = ImageCandidate(
                originalIndex: index,
                data: downsampled.data,
                base64: base64,
                originalSize: downsampled.originalSize,
                scaledSize: downsampled.scaledSize
            )
            candidates.append(candidate)
        }

        guard !candidates.isEmpty else { return [] }
        let highDetail = selectHighDetailIndices(for: candidates, limit: maxHighDetailImages)

        return candidates.map { candidate in
            let detail = highDetail.contains(candidate.originalIndex) ? "high" : "low"
            return PreparedImage(
                originalIndex: candidate.originalIndex,
                data: candidate.data,
                base64: candidate.base64,
                byteCount: candidate.data.count,
                detail: detail
            )
        }
    }

    private func retryIndividually(_ images: [PreparedImage],
                                   vehicle: Vehicle,
                                   defects: [Defect],
                                   apiKey: String) async -> (positives: [String],
                                                            negatives: [String],
                                                            inconsistencies: [String],
                                                            succeeded: Set<Int>,
                                                            failed: [Int: String]) {
        var positives: [String] = []
        var negatives: [String] = []
        var inconsistencies: [String] = []
        var succeeded = Set<Int>()
        var failed: [Int: String] = [:]

        for prepared in images {
            do {
                try Task.checkCancellation()
                guard let fallbackPrepared = fallbackPreparedImage(from: prepared) else {
                    failed[prepared.originalIndex] = "Fallback-Downsampling fehlgeschlagen"
                    continue
                }
                let body = try makeRequestBody(vehicle: vehicle,
                                               preparedImages: [fallbackPrepared],
                                               defects: defects,
                                               reasoningEffort: "low")
                let result = try await performRequest(body: body, apiKey: apiKey)
                appendUnique(result.positives, to: &positives)
                appendUnique(result.negatives, to: &negatives)
                appendUnique(result.inconsistencies, to: &inconsistencies)
                succeeded.insert(prepared.originalIndex)
            } catch {
                failed[prepared.originalIndex] = errorMessage(from: error)
            }
        }

        return (positives, negatives, inconsistencies, succeeded, failed)
    }

    private func fallbackPreparedImage(from prepared: PreparedImage) -> PreparedImage? {
        guard let image = UIImage(data: prepared.data) ?? (Data(base64Encoded: prepared.base64).flatMap { UIImage(data: $0) }) else {
            return nil
        }
        guard let downsampled = downsampledImage(image,
                                                 maxDimension: fallbackImageDimension,
                                                 quality: fallbackJpegQuality) else {
            return nil
        }
        let base64 = downsampled.data.base64EncodedString()
        return PreparedImage(originalIndex: prepared.originalIndex,
                             data: downsampled.data,
                             base64: base64,
                             byteCount: downsampled.data.count,
                             detail: "low")
    }

    private func errorMessage(from error: Error) -> String {
        if let localized = (error as? LocalizedError)?.errorDescription, !localized.isEmpty {
            return localized
        }
        if let urlError = error as? URLError {
            return urlError.localizedDescription
        }
        if case ServiceError.invalidRequest(let message) = error, !message.isEmpty {
            return message
        }
        return error.localizedDescription
    }


    private func selectHighDetailIndices(for candidates: [ImageCandidate], limit: Int) -> Set<Int> {
        guard limit > 0 else { return [] }
        let sorted = candidates.sorted { lhs, rhs in
            if lhs.originalIndex == 0 { return true }
            if rhs.originalIndex == 0 { return false }
            return detailPriority(for: lhs) < detailPriority(for: rhs)
        }

        var result = Set<Int>()
        for candidate in sorted where result.count < limit {
            result.insert(candidate.originalIndex)
        }
        return result
    }

    private func detailPriority(for candidate: ImageCandidate) -> Double {
        let area = candidate.scaledSize.width * candidate.scaledSize.height
        let minSide = min(candidate.scaledSize.width, candidate.scaledSize.height)
        return area + (minSide * 0.5)
    }

    private func makeRequestBody(vehicle: Vehicle,
                                 preparedImages: [PreparedImage],
                                 defects: [Defect],
                                 reasoningEffort: String = "medium") throws -> [String: Any] {
        let schema: [String: Any] = [
            "type": "object",
            "properties": [
                "positives": [
                    "type": "array",
                    "items": ["type": "string"],
                    "minItems": 1
                ],
                "negatives": [
                    "type": "array",
                    "items": ["type": "string"],
                    "minItems": 1
                ],
                "inconsistencies": [
                    "type": "array",
                    "items": ["type": "string"],
                    "minItems": 1
                ]
            ],
            "required": ["positives", "negatives", "inconsistencies"],
            "additionalProperties": false
        ]

        let trimmedNotes: String
        if let notes = vehicle.notes, !notes.isEmpty {
            let limit = 280
            trimmedNotes = notes.count > limit ? String(notes.prefix(limit)) + "…" : notes
        } else {
            trimmedNotes = "Keine zusätzlichen Angaben"
        }

        let defectSummary: String
        if defects.isEmpty {
            defectSummary = "Keine"
        } else {
            let joined = defects.map { $0.description }.joined(separator: "; ")
            defectSummary = joined.count > 280 ? String(joined.prefix(280)) + "…" : joined
        }

        let vehicleText = """
        Fahrzeugdaten (vom Nutzer angegeben):
        - Marke: \(vehicle.make)
        - Modell: \(vehicle.model)
        - Baujahr: \(vehicle.year)
        - Kilometerstand: \(vehicle.mileage) km
        - Notizen: \(trimmedNotes)
        - Bekannte Defekte: \(defectSummary)
        """

        let systemPrompt = """
        Du bist ein erfahrener Kfz-Gutachter. Analysiere jedes hochgeladene Bild.
        Für jedes Bild:
        - Ordne den Haupteindruck entweder den Positiven ODER den Negativen zu (nicht beides). Nenne nur kaufrelevante Punkte. Selbstverständlichkeiten oder reine Abwesenheiten (z. B. "keine Mängel sichtbar") sind zu vermeiden.
        - Wenn das Bild nichts Entscheidendes zeigt, vermerke "Keine kaufrelevanten Merkmale ersichtlich." im passenden Bereich.
        - Fasse ähnliche Aussagen aus mehreren Bildern zu einem Punkt zusammen, damit sich nichts wiederholt.
        Unstimmigkeiten: nur nennen, wenn es echte Widersprüche zu den Fahrzeugdaten gibt; ansonsten kein Eintrag.
        Antworte strikt als JSON gemäß Schema.
        """

        var contentImages: [[String: Any]] = []
        var totalBytes = 0
        for payload in preparedImages {
            if totalBytes + payload.byteCount > maxTotalImageBytes { break }
            var entry: [String: Any] = [
                "type": "input_image",
                "image_url": "data:image/jpeg;base64,\(payload.base64)"
            ]
            entry["detail"] = payload.detail
            contentImages.append(entry)
            totalBytes += payload.byteCount
        }
        guard !contentImages.isEmpty else {
            throw ServiceError.invalidRequest("Keine verwertbaren Bilder für die Analyse verfügbar.")
        }

        let body: [String: Any] = [
            "model": "gpt-5",
            "reasoning": ["effort": reasoningEffort],
            "input": [
                [
                    "role": "system",
                    "content": [
                        ["type": "input_text", "text": systemPrompt]
                    ]
                ],
                [
                    "role": "user",
                    "content": [["type": "input_text", "text": vehicleText]] + contentImages
                ]
            ],
            "text": [
                "format": [
                    "type": "json_schema",
                    "name": "image_analysis",
                    "strict": true,
                    "schema": schema
                ]
            ]
        ]
        return body
    }

    private func chunk(preparedImages: [PreparedImage], size: Int) -> [[PreparedImage]] {
        guard size > 0 else { return [preparedImages] }
        var groups: [[PreparedImage]] = []
        var index = 0
        while index < preparedImages.count {
            let end = min(index + size, preparedImages.count)
            groups.append(Array(preparedImages[index..<end]))
            index = end
        }
        return groups
    }

    private func appendUnique(_ newItems: [String], to array: inout [String]) {
        for item in newItems {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let normalized = normalizeForComparison(trimmed)
            guard !normalized.isEmpty else { continue }
            if array.contains(where: { normalizeForComparison($0) == normalized }) { continue }
            array.append(trimmed)
        }
    }

    private func downsampledImage(_ image: UIImage) -> DownsampledImage? {
        return downsampledImage(image, maxDimension: maxImageDimension, quality: jpegQuality)
    }

    private func downsampledImage(_ image: UIImage,
                                  maxDimension: CGFloat,
                                  quality: CGFloat) -> DownsampledImage? {
        let originalSize = image.size
        guard originalSize.width > 0, originalSize.height > 0 else {
            guard let data = image.jpegData(compressionQuality: quality) else { return nil }
            return DownsampledImage(data: data, originalSize: originalSize, scaledSize: originalSize)
        }

        let maxSide = max(originalSize.width, originalSize.height)
        let scale = min(1.0, maxDimension / maxSide)
        let width = max(16.0, (originalSize.width * scale).rounded())
        let height = max(16.0, (originalSize.height * scale).rounded())
        let targetSize = CGSize(width: width, height: height)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let scaledImage = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }

        guard let data = scaledImage.jpegData(compressionQuality: quality) else { return nil }
        return DownsampledImage(data: data, originalSize: originalSize, scaledSize: targetSize)
    }

    private func filterPoints(_ points: [String],
                              limit: Int,
                              dropNegationStatements: Bool,
                              defaultMessage: String?) -> [String] {
        var comparisonSet = Set<String>()
        var result: [String] = []

        for raw in points {
            guard let text = cleanPoint(raw, dropNegationStatements: dropNegationStatements) else { continue }
            let normalized = normalizeForComparison(text)
            guard !normalized.isEmpty else { continue }
            if comparisonSet.contains(normalized) { continue }
            if result.contains(where: { areSemanticallyClose($0, text) }) { continue }
            comparisonSet.insert(normalized)
            result.append(text)
            if result.count == limit { break }
        }

        if result.isEmpty, let fallback = defaultMessage {
            return [fallback]
        }
        return result
    }

    private func areSemanticallyClose(_ lhs: String, _ rhs: String) -> Bool {
        let tokensA = tokenSet(from: lhs)
        let tokensB = tokenSet(from: rhs)
        guard !tokensA.isEmpty, !tokensB.isEmpty else { return false }
        let intersection = tokensA.intersection(tokensB)
        let similarity = Double(intersection.count) / Double(min(tokensA.count, tokensB.count))
        return similarity >= 0.7
    }

    private func tokenSet(from string: String) -> Set<String> {
        let separators = CharacterSet.alphanumerics.inverted
        let tokens = string.lowercased()
            .components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 3 }
        return Set(tokens)
    }

    private func normalizeForComparison(_ string: String) -> String {
        let lower = string.lowercased()
        let allowed = CharacterSet.alphanumerics.union(.whitespaces)
        let scalars = lower.unicodeScalars.filter { allowed.contains($0) }
        return String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func cleanPoint(_ raw: String, dropNegationStatements: Bool) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "•-–·"))
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        if text.localizedCaseInsensitiveContains("placeholder") { return nil }
        if dropNegationStatements {
            let lowered = text.lowercased()
            let negationPhrases = [
                "kein",
                "keine",
                "keinen",
                "keinem",
                "keines",
                "nicht erkennbar",
                "nicht sichtbar",
                "nicht beurteilbar",
                "nicht vorhanden"
            ]
            if negationPhrases.contains(where: { lowered.contains($0) }) {
                return nil
            }
        }
        let scalars = text.unicodeScalars
        if scalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) == false }) {
            return nil
        }
        return text
    }

    private func performRequest(body: [String: Any], apiKey: String) async throws -> LLMImageAnalysisResult {
        var attempt = 0
        var lastError: Error?
        while attempt <= maxTimeoutRetries {
            do {
                return try await executeRequest(body: body, apiKey: apiKey)
            } catch {
                lastError = error
                if shouldRetry(error: error, attempt: attempt) {
                    attempt += 1
                    let delay = baseRetryDelay * pow(2.0, Double(attempt - 1))
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000.0))
                    continue
                }
                if let service = error as? ServiceError { throw service }
                if let urlError = error as? URLError { throw ServiceError.invalidRequest(urlError.localizedDescription) }
                throw error
            }
        }
        if let service = lastError as? ServiceError { throw service }
        if let urlError = lastError as? URLError { throw ServiceError.invalidRequest(urlError.localizedDescription) }
        throw lastError ?? ServiceError.invalidRequest("Unbekannter Fehler")
    }

    private func executeRequest(body: [String: Any], apiKey: String) async throws -> LLMImageAnalysisResult {
        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/responses")!)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = requestTimeout
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ServiceError.invalidRequest("keine HTTP-Antwort")
        }
        guard (200..<300).contains(http.statusCode) else {
            let s = String(data: data, encoding: .utf8) ?? "status \(http.statusCode)"
            throw ServiceError.invalidRequest(s)
        }
        if let parsed = try parseResponsesJSON(data: data) {
            return parsed
        }
        throw ServiceError.decodingFailed
    }

    private func shouldRetry(error: Error, attempt: Int) -> Bool {
        guard attempt < maxTimeoutRetries else { return false }
        if let urlError = error as? URLError {
            return urlError.code == .timedOut || urlError.code == .networkConnectionLost
        }
        if case ServiceError.invalidRequest(let message) = error {
            return message.lowercased().contains("timed out")
        }
        return false
    }

    private func parseResponsesJSON(data: Data) throws -> LLMImageAnalysisResult? {
        let any = try JSONSerialization.jsonObject(with: data, options: [])
        guard let dict = any as? [String: Any] else { return nil }

        if let outputText = dict["output_text"] as? String {
            if let obj = outputText.data(using: .utf8) {
                return try? JSONDecoder().decode(LLMImageAnalysisResult.self, from: obj)
            }
        }

        if let outputs = dict["output"] as? [[String: Any]] {
            for out in outputs {
                if let content = out["content"] as? [[String: Any]] {
                    if let parsed = try parseContentArray(content) { return parsed }
                }
                if let message = out["message"] as? [String: Any], let content = message["content"] as? [[String: Any]] {
                    if let parsed = try parseContentArray(content) { return parsed }
                }
            }
        }

        if let s = String(data: data, encoding: .utf8) {
            if let rangeStart = s.firstIndex(of: "{") , let rangeEnd = s.lastIndex(of: "}") {
                let jsonSlice = s[rangeStart...rangeEnd]
                if let d = String(jsonSlice).data(using: .utf8) {
                    if let parsed = try? JSONDecoder().decode(LLMImageAnalysisResult.self, from: d) {
                        return parsed
                    }
                }
            }
        }
        return nil
    }

    private func parseContentArray(_ content: [[String: Any]]) throws -> LLMImageAnalysisResult? {
        for item in content {
            guard let t = item["type"] as? String else { continue }
            if t == "output_json" {
                if let jsonObj = item["json"] {
                    let jd = try JSONSerialization.data(withJSONObject: jsonObj, options: [])
                    if let parsed = try? JSONDecoder().decode(LLMImageAnalysisResult.self, from: jd) {
                        return parsed
                    }
                }
            } else if t == "output_text" || t == "text" {
                if let text = item["text"] as? String, let d = text.data(using: .utf8) {
                    if let parsed = try? JSONDecoder().decode(LLMImageAnalysisResult.self, from: d) {
                        return parsed
                    }
                }
            }
        }
        return nil
    }
}
