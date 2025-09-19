import SwiftUI

struct PriceBreakdownView: View {
    let breakdown: PriceBreakdown
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            breakdownRow(title: "Markenfaktor", value: String(format: "%.2f×", breakdown.brandFactor))
            breakdownMoney(title: "Basispreis (neu*Faktor^Alter)", amount: breakdown.basePrice)
            breakdownMoney(title: "Abzug Alter", amount: breakdown.agePenalty)
            breakdownMoney(title: "Abzug Laufleistung", amount: breakdown.mileagePenalty)
            breakdownMoney(title: "Abzug Defekte", amount: breakdown.defectsDeduction)
            breakdownMoney(title: "Zuschlag/Abzug Zustand", amount: breakdown.conditionAdjustment)
        }
    }

    private func breakdownRow(title: String, value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).foregroundColor(.secondary) }
            .font(.subheadline)
    }

    private func breakdownMoney(title: String, amount: Double) -> some View {
        let sign = amount >= 0 ? "" : "-"
        let absAmount = abs(amount)
        return breakdownRow(title: title, value: "\(sign)\(format(absAmount))\(currency)")
    }

    private func format(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = 0
        return nf.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

