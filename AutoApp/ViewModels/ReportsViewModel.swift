import Foundation
import SwiftUI

final class ReportsViewModel: ObservableObject {
    @Published var searchText: String = ""

    func filtered(_ evaluations: [Evaluation]) -> [Evaluation] {
        guard !searchText.isEmpty else { return evaluations }
        return evaluations.filter { eval in
            let s = searchText.lowercased()
            return eval.vehicle.make.lowercased().contains(s) ||
                eval.vehicle.model.lowercased().contains(s) ||
                String(eval.vehicle.year).contains(s)
        }
    }
}

