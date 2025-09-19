import SwiftUI

struct DefectDetailView: View {
    @Binding var defect: Defect

    var body: some View {
        Form {
            Section(header: Text("Art des Defekts")) {
                Text(defect.type.displayName)
            }

            Section(header: Text("Schweregrad")) {
                Stepper(value: $defect.severity, in: 1...5) {
                    Text("Stufe: \(defect.severity)")
                }
            }

            Section(header: Text("Reparaturoption")) {
                Picker("Option", selection: $defect.selectedRepairOption) {
                    ForEach(RepairOption.allCases) { opt in
                        Text(opt.rawValue).tag(opt)
                    }
                }.pickerStyle(.segmented)
            }

            Section(header: Text("Typische Kosten")) {
                let range = defect.typicalCostRange
                HStack { Text("Spanne"); Spacer(); Text("\(format(range.min))–\(format(range.max)) €") }
                HStack { Text("Aktuelle Schätzung"); Spacer(); Text("\(format(defect.estimatedRepairCost)) €") }
            }

            Section(header: Text("Hinweis")) {
                Text(DefectCatalog.repairAdvice(for: defect.type, option: defect.selectedRepairOption))
            }
        }
        .navigationTitle("Defekt")
    }

    private func format(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = 0
        return nf.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

struct DefectDetailView_Previews: PreviewProvider {
    @State static var defect = Defect(type: .scratch, severity: 2, description: "Kleine Stelle am Kotflügel", typicalCostRange: DefectCatalog.typicalCostRange(for: .scratch))

    static var previews: some View {
        NavigationStack { DefectDetailView(defect: $defect) }
    }
}

