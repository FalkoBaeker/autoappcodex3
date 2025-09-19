import Foundation
import UIKit

/// Very simple stub that derives plausible defects from given images.
/// Deterministic-ish using data length modulo to keep results stable per image.
final class ImageAnalyzer {
    func analyze(images: [UIImage]) -> [Defect] {
        var defects: [Defect] = []

        for img in images {
            guard let data = img.jpegData(compressionQuality: 0.8) else { continue }
            let m = data.count % 7

            if m == 0 || m == 1 {
                defects.append(makeDefect(type: .scratch, seed: m))
            }
            if m == 2 || m == 5 {
                defects.append(makeDefect(type: .dent, seed: m))
            }
            if m == 3 {
                defects.append(makeDefect(type: .tireWear, seed: m))
            }
            if m == 4 {
                defects.append(makeDefect(type: .paintFade, seed: m))
            }
            if m == 6 {
                defects.append(makeDefect(type: .windshieldCrack, seed: m))
            }
        }

        // Keep reasonable number
        return Array(defects.prefix(8))
    }

    private func makeDefect(type: DefectType, seed: Int) -> Defect {
        let severity = 1 + (seed % 5)
        let range = DefectCatalog.typicalCostRange(for: type)
        let desc = "Automatisch erkannt: \(type.displayName)."
        return Defect(type: type, severity: severity, description: desc, typicalCostRange: range, origin: .detected)
    }
}

