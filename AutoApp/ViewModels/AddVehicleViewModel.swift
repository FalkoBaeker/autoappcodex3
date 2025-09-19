import Foundation
import SwiftUI
import PhotosUI
import UIKit
import CryptoKit

@MainActor
final class AddVehicleViewModel: ObservableObject {
    @Published var vehicle: Vehicle = Vehicle()
    @Published var importedImages: [UIImage] = []
    @Published var defects: [Defect] = []
    @Published var evaluation: Evaluation?
    private var imageDigests: [String] = []

    private let imageStore: ImageStore
    private let estimator: PriceEstimator
    private let analyzer: ImageAnalyzer
    private let imageInsights: LLMImageAnalysisService

    init(imageStore: ImageStore = ImageStore(),
         estimator: PriceEstimator = PriceEstimator(),
         analyzer: ImageAnalyzer = ImageAnalyzer(),
         imageInsights: LLMImageAnalysisService = LLMImageAnalysisService()) {
        self.imageStore = imageStore
        self.estimator = estimator
        self.analyzer = analyzer
        self.imageInsights = imageInsights
    }

    func load(items: [PhotosPickerItem]) async {
        var appendedAny = false
        let maxTotal = 10
        var remaining = max(0, maxTotal - importedImages.count)
        guard remaining > 0 else { return }
        for item in items {
            if remaining <= 0 { break }
            if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                let digest = Self.sha256Hex(data)
                if !imageDigests.contains(digest) {
                    importedImages.append(img)
                    imageDigests.append(digest)
                    appendedAny = true
                    remaining -= 1
                }
            }
        }
        if appendedAny { objectWillChange.send() }
    }

    func analyzeImages() {
        defects = analyzer.analyze(images: importedImages)
    }

    func calculateEstimate() {
        // Beibehaltung der alten synchronen API (Fallback auf lokalen Estimator)
        var stored: [StoredImage] = []
        for img in importedImages { if let s = imageStore.save(image: img) { stored.append(s) } }
        vehicle.images = stored
        if !stored.isEmpty {
            for i in defects.indices { let img = stored[i % stored.count]; defects[i].attachedImageIDs = [img.id] }
        }
        evaluation = estimator.estimate(vehicle: vehicle, defects: defects)
    }

    /// Neue asynchrone Variante: nutzt LLM‑Basispreis, fällt bei Fehler auf lokalen Estimator zurück.
    func calculateEstimateLLM(engineVariant: String?, horsepower: String?, trimline: String?) async {
        // 1) Bilder persistieren und an Defekte linken
        var stored: [StoredImage] = []
        for img in importedImages { if let s = imageStore.save(image: img) { stored.append(s) } }
        vehicle.images = stored
        if !stored.isEmpty {
            for i in defects.indices { let img = stored[i % stored.count]; defects[i].attachedImageIDs = [img.id] }
        }

        // 2) LLM anfragen
        let llm = LLMBasisPriceService()
        let visionService = imageInsights
        do {
            let basis = try await llm.fetchFinalBasisPrice(
                brand: vehicle.make,
                model: vehicle.model,
                engineVariant: engineVariant,
                horsepower: horsepower,
                mileageKm: vehicle.mileage,
                firstRegistrationYear: vehicle.year,
                trimline: (trimline?.isEmpty == false ? trimline : nil)
            )

            var analysisSummary: ImageAnalysisSummary? = nil
            if !importedImages.isEmpty {
                do {
                    analysisSummary = try await visionService.analyze(vehicle: vehicle, images: importedImages, notedDefects: defects)
                } catch {
                    #if DEBUG
                    print("[OpenAI] Bildanalyse Fehler: \(error.localizedDescription)")
                    #endif
                    analysisSummary = ImageAnalysisSummary(
                        positives: ["Bildanalyse konnte nicht durchgeführt werden."],
                        negatives: ["Fehlermeldung: \(error.localizedDescription)"],
                        inconsistencies: ["Keine weiteren Hinweise verfügbar."]
                    )
                }
            }

            // 3) Einfaches Breakdown über lokalen Estimator generieren (nur zur Anzeige),
            //    aber den Endpreis durch den LLM‑Basiswert ersetzen.
            let fallback = estimator.estimate(vehicle: vehicle, defects: defects)
            let eval = Evaluation(
                vehicle: vehicle,
                defects: defects,
                breakdown: fallback.breakdown,
                estimatedPrice: basis, // Nur EIN Basiswert
                lowEstimate: basis,
                highEstimate: basis,
                notes: "Basiswert durch LLM berechnet",
                imageAnalysis: analysisSummary
            )
            self.evaluation = eval
        } catch {
            // 4) Fallback: lokaler Estimator, mit Hinweis
            var fallback = estimator.estimate(vehicle: vehicle, defects: defects)
            fallback.notes = "LLM‑Preis nicht verfügbar (\(error.localizedDescription)). Lokale Schätzung verwendet."
            if !importedImages.isEmpty {
                if let analysis = try? await imageInsights.analyze(vehicle: vehicle, images: importedImages, notedDefects: defects) {
                    fallback.imageAnalysis = analysis
                } else {
                    fallback.imageAnalysis = ImageAnalysisSummary(
                        positives: ["Bildanalyse konnte nicht durchgeführt werden."],
                        negatives: ["Keine weiteren Informationen."],
                        inconsistencies: ["Fehler während der Analyse."]
                    )
                }
            }
            self.evaluation = fallback
        }
    }

    func saveCurrentEvaluation(into store: DataStore) {
        guard let eval = evaluation else { return }
        store.add(eval)
    }

    func resetForm() {
        vehicle = Vehicle()
        importedImages = []
        imageDigests = []
        defects = []
        evaluation = nil
    }

    func removeImage(at index: Int) {
        guard importedImages.indices.contains(index) else { return }
        importedImages.remove(at: index)
        imageDigests.remove(at: index)
    }

    private static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }
}
