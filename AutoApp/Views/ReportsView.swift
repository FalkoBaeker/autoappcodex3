import SwiftUI

struct ReportsView: View {
    @EnvironmentObject private var store: DataStore
    @AppStorage("currency") private var currency: String = "€"

    var body: some View {
        List {
            if store.evaluations.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Keine Reports vorhanden.")
                        .foregroundColor(.secondary)
                    Text("Erstelle einen unter \"Auto hinzufügen\".")
                        .foregroundColor(.secondary)
                }
            } else {
                ForEach(store.evaluations) { eval in
                    NavigationLink(destination: EvaluationDetailView(evaluation: eval, currency: currency)) {
                        VStack(alignment: .leading) {
                            Text("\(eval.vehicle.make) \(eval.vehicle.model) • \(eval.vehicle.year)")
                                .font(.headline)
                            HStack {
                                Text("\(money(eval.estimatedPrice))\(currency)")
                                Spacer()
                                Text(eval.date, style: .date)
                                    .foregroundColor(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                }
                .onDelete(perform: delete)
            }
        }
        .navigationTitle("Reports")
        .toolbar { EditButton() }
    }

    private func delete(at offsets: IndexSet) {
        store.evaluations.remove(atOffsets: offsets)
    }

    private func money(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = 0
        return nf.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

struct ReportsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { ReportsView().environmentObject(DataStore()) }
    }
}

