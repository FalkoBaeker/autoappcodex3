import Foundation

public enum DefectType: String, Codable, CaseIterable, Identifiable {
    case scratch = "Kratzer"
    case dent = "Beule"
    case rust = "Rost"
    case windshieldCrack = "Frontscheibe Riss"
    case tireWear = "Reifenverschleiß"
    case interiorTear = "Innenraumriss"
    case paintFade = "Lackausbleichung"
    case other = "Sonstiger Defekt"

    public var id: String { rawValue }

    public var displayName: String { rawValue }
}

public enum RepairOption: String, Codable, CaseIterable, Identifiable {
    case diy = "Selbst reparieren"
    case professional = "Professionell reparieren"

    public var id: String { rawValue }
}

public enum DefectOrigin: String, Codable {
    case detected
    case manual
}

public struct CostRange: Codable, Equatable {
    public var min: Double
    public var max: Double

    public init(min: Double, max: Double) {
        self.min = min
        self.max = max
    }
}

public struct Defect: Codable, Identifiable, Equatable {
    public let id: UUID
    public var type: DefectType
    public var severity: Int // 1..5
    public var description: String
    public var typicalCostRange: CostRange
    public var attachedImageIDs: [UUID]
    public var origin: DefectOrigin
    public var selectedRepairOption: RepairOption

    public init(
        id: UUID = UUID(),
        type: DefectType,
        severity: Int,
        description: String,
        typicalCostRange: CostRange,
        attachedImageIDs: [UUID] = [],
        origin: DefectOrigin = .manual,
        selectedRepairOption: RepairOption = .professional
    ) {
        self.id = id
        self.type = type
        self.severity = max(1, min(5, severity))
        self.description = description
        self.typicalCostRange = typicalCostRange
        self.attachedImageIDs = attachedImageIDs
        self.origin = origin
        self.selectedRepairOption = selectedRepairOption
    }

    public var estimatedRepairCost: Double {
        // Midpoint of typical cost, scaled by severity and repair option.
        let mid = (typicalCostRange.min + typicalCostRange.max) / 2.0
        let severityFactor = 0.6 + (Double(severity) - 1.0) * 0.15 // 1 -> 0.6x, 5 -> 1.2x
        let optionFactor = (selectedRepairOption == .diy) ? 0.65 : 1.0
        return max(0.0, mid * severityFactor * optionFactor)
    }
}

public enum DefectCatalog {
    public static func typicalCostRange(for type: DefectType) -> CostRange {
        switch type {
        case .scratch: return .init(min: 80, max: 350)
        case .dent: return .init(min: 120, max: 600)
        case .rust: return .init(min: 200, max: 1200)
        case .windshieldCrack: return .init(min: 250, max: 900)
        case .tireWear: return .init(min: 200, max: 800)
        case .interiorTear: return .init(min: 100, max: 700)
        case .paintFade: return .init(min: 150, max: 900)
        case .other: return .init(min: 50, max: 500)
        }
    }

    public static func repairAdvice(for type: DefectType, option: RepairOption) -> String {
        switch (type, option) {
        case (.scratch, .diy):
            return "Feinpolitur, Lackstift; vorher reinigen und abkleben."
        case (.scratch, .professional):
            return "Smart Repair oder Spot Repair beim Lackierer."
        case (.dent, .diy):
            return "Ausbeulwerkzeug/PDR‑Kit; vorsichtig von innen drücken."
        case (.dent, .professional):
            return "Beulendoktor/PDR, ggf. Spachteln + Lackieren."
        case (.rust, .diy):
            return "Rost entfernen, Rostumwandler, Grundierung, Lack."
        case (.rust, .professional):
            return "Roststellen ausschneiden/schweißen, fachgerechte Versiegelung."
        case (.windshieldCrack, .diy):
            return "Nur bei kleinem Steinschlag: Reparaturharz‑Set."
        case (.windshieldCrack, .professional):
            return "Scheibenreparatur oder Austausch beim Fachbetrieb."
        case (.tireWear, .diy):
            return "Reifen tauschen und Achsgeometrie prüfen."
        case (.tireWear, .professional):
            return "Reifenservice inkl. Auswuchten/Spur einstellen."
        case (.interiorTear, .diy):
            return "Leder/Vinyl‑Reparaturset; Kleben, Färben."
        case (.interiorTear, .professional):
            return "Sattlerarbeit; ggf. Teilersatz."
        case (.paintFade, .diy):
            return "Polieren, Versiegeln; ggf. Lackaufbereitung."
        case (.paintFade, .professional):
            return "Professionelle Lackaufbereitung bis ggf. Neulack."
        case (.other, .diy):
            return "Kleinteilige DIY‑Prüfung und Reparatur."
        case (.other, .professional):
            return "Werkstattdiagnose und fachgerechte Reparatur."
        }
    }
}

