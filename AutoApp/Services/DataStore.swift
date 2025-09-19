import Foundation
import SwiftUI

final class DataStore: ObservableObject {
    @Published var evaluations: [Evaluation] = [] {
        didSet { save() }
    }

    private let fileName = "evaluations.json"

    init() {
        load()
    }

    private var fileURL: URL {
        let urls = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        let dir = urls[0]
        return dir.appendingPathComponent(fileName)
    }

    func load() {
        do {
            let url = fileURL
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([Evaluation].self, from: data)
            self.evaluations = decoded
        } catch {
            print("[DataStore] Load error: \(error)")
        }
    }

    func save() {
        do {
            let data = try JSONEncoder().encode(evaluations)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            print("[DataStore] Save error: \(error)")
        }
    }

    func add(_ evaluation: Evaluation) {
        evaluations.insert(evaluation, at: 0)
    }

    func update(_ evaluation: Evaluation) {
        if let idx = evaluations.firstIndex(where: { $0.id == evaluation.id }) {
            evaluations[idx] = evaluation
        }
    }
}

