import SwiftUI

struct EvaluationDetailView: View {
    let evaluation: Evaluation
    let currency: String

    var body: some View {
        List {
            Section(header: Text("Ergebnis")) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Basiswert: \(money(evaluation.estimatedPrice))\(currency)")
                        .font(.title3).bold()
                }
                .padding(.vertical, 4)
            }

            if let analysis = evaluation.imageAnalysis,
               !(analysis.positives.isEmpty && analysis.negatives.isEmpty && analysis.inconsistencies.isEmpty) {
                Section(header: Text("Auswertung Bildanalyse")) {
                    if !analysis.positives.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Positives").font(.headline)
                            ForEach(analysis.positives, id: \.self) { item in
                                Text("• \(item)")
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    if !analysis.negatives.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Negatives").font(.headline)
                            ForEach(analysis.negatives, id: \.self) { item in
                                Text("• \(item)")
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    if !analysis.inconsistencies.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Unstimmigkeiten").font(.headline)
                            ForEach(analysis.inconsistencies, id: \.self) { item in
                                Text("• \(item)")
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            if let note = evaluation.notes, !note.isEmpty {
                Section(header: Text("Hinweis")) {
                    Text(note).font(.footnote).foregroundColor(.secondary)
                }
            }

            Section(header: Text("Breakdown")) {
                PriceBreakdownView(breakdown: evaluation.breakdown, currency: currency)
            }

            Section(header: Text("Defekte")) {
                if evaluation.defects.isEmpty {
                    Text("Keine Defekte erfasst.")
                } else {
                    ForEach(evaluation.defects) { defect in
                        NavigationLink(destination: DefectInfoView(defect: defect)) {
                            HStack {
                                Text(defect.type.displayName)
                                Spacer()
                                Text("~ \(money(defect.estimatedRepairCost))\(currency)")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Report")
    }

    private func money(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = 0
        return nf.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

struct EvaluationDetailView_Previews: PreviewProvider {
    static var previews: some View {
        let v = Vehicle(make: "BMW", model: "320i", year: 2016, mileage: 120_000)
        let d = Defect(type: .scratch, severity: 2, description: "Kratzer", typicalCostRange: DefectCatalog.typicalCostRange(for: .scratch))
        let b = PriceBreakdown(brandFactor: 1.1, basePrice: 18000, agePenalty: 9000, mileagePenalty: 2500, conditionAdjustment: -500, defectsDeduction: 250)
        let summary = ImageAnalysisSummary(
            positives: ["Karosserie wirkt gepflegt", "Innenraum sauber"],
            negatives: ["Kratzer an der Fahrertür"],
            inconsistencies: ["Kennzeichen entspricht nicht deutschem Format"]
        )
        let e = Evaluation(vehicle: v, defects: [d], breakdown: b, estimatedPrice: 14500, lowEstimate: 13400, highEstimate: 15600, notes: "Basiswert durch LLM berechnet", imageAnalysis: summary)
        NavigationStack { EvaluationDetailView(evaluation: e, currency: "€") }
    }
}
