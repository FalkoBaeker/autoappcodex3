import Foundation

public struct PriceBreakdown: Codable, Equatable {
    public var brandFactor: Double
    public var basePrice: Double
    public var agePenalty: Double
    public var mileagePenalty: Double
    public var conditionAdjustment: Double
    public var defectsDeduction: Double
}

public struct Evaluation: Codable, Identifiable, Equatable {
    public let id: UUID
    public var date: Date
    public var vehicle: Vehicle
    public var defects: [Defect]
    public var breakdown: PriceBreakdown
    public var estimatedPrice: Double
    public var lowEstimate: Double
    public var highEstimate: Double
    public var notes: String?
    public var imageAnalysis: ImageAnalysisSummary?

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        vehicle: Vehicle,
        defects: [Defect],
        breakdown: PriceBreakdown,
        estimatedPrice: Double,
        lowEstimate: Double,
        highEstimate: Double,
        notes: String? = nil,
        imageAnalysis: ImageAnalysisSummary? = nil
    ) {
        self.id = id
        self.date = date
        self.vehicle = vehicle
        self.defects = defects
        self.breakdown = breakdown
        self.estimatedPrice = estimatedPrice
        self.lowEstimate = lowEstimate
        self.highEstimate = highEstimate
        self.notes = notes
        self.imageAnalysis = imageAnalysis
    }
}

public struct ImageAnalysisSummary: Codable, Equatable {
    public var positives: [String]
    public var negatives: [String]
    public var inconsistencies: [String]

    public init(positives: [String] = [], negatives: [String] = [], inconsistencies: [String] = []) {
        self.positives = positives
        self.negatives = negatives
        self.inconsistencies = inconsistencies
    }
}

//
