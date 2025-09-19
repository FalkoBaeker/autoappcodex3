import Foundation

final class PriceEstimator {
    func estimate(vehicle: Vehicle, defects: [Defect]) -> Evaluation {
        let brandFactor = self.brandFactor(for: vehicle.make)
        let newPriceBase: Double = 35000.0 * brandFactor

        let currentYear = Calendar.current.component(.year, from: Date())
        let age = max(0, currentYear - vehicle.year)

        // Depreciation: 18% first year equivalent (approx by 0.82^age)
        let depreciationFactor = pow(0.82, Double(age))
        let ageAdjustedBase = newPriceBase * depreciationFactor

        // Mileage penalty
        let mileagePenalty = Double(vehicle.mileage) / 1000.0 * 22.0

        // Defects deduction (sum repair cost)
        let defectsDeduction = defects.reduce(0.0) { $0 + $1.estimatedRepairCost }

        // Condition adjustment
        let conditionAdjRate: Double
        switch vehicle.condition {
        case .excellent: conditionAdjRate = 0.05
        case .good: conditionAdjRate = 0.0
        case .fair: conditionAdjRate = -0.08
        case .poor: conditionAdjRate = -0.15
        }

        let basePrice = max(0.0, ageAdjustedBase)
        let preCondition = max(0.0, basePrice - mileagePenalty - defectsDeduction)
        let conditionAdjustment = preCondition * conditionAdjRate
        var estimated = preCondition + conditionAdjustment
        estimated = max(900.0, estimated.rounded())

        let band = max(350.0, estimated * 0.075)
        let low = max(500.0, (estimated - band).rounded())
        let high = (estimated + band).rounded()

        let breakdown = PriceBreakdown(
            brandFactor: brandFactor,
            basePrice: basePrice,
            agePenalty: max(0.0, newPriceBase - ageAdjustedBase),
            mileagePenalty: mileagePenalty,
            conditionAdjustment: conditionAdjustment,
            defectsDeduction: defectsDeduction
        )

        return Evaluation(
            vehicle: vehicle,
            defects: defects,
            breakdown: breakdown,
            estimatedPrice: estimated,
            lowEstimate: low,
            highEstimate: high,
            notes: nil,
            imageAnalysis: nil
        )
    }

    private func brandFactor(for make: String) -> Double {
        let m = make.lowercased()
        let pairs: [(String, Double)] = [
            ("bmw", 1.10), ("mercedes", 1.10), ("amg", 1.12), ("audi", 1.07), ("vw", 1.02), ("volkswagen", 1.02),
            ("porsche", 1.45), ("toyota", 1.00), ("lexus", 1.10), ("honda", 0.98), ("mazda", 0.96),
            ("ford", 0.95), ("opel", 0.92), ("renault", 0.92), ("peugeot", 0.92), ("skoda", 0.96)
        ]
        for (key, factor) in pairs where m.contains(key) { return factor }
        return 1.0
    }
}
