import SwiftUI

struct DefectInfoView: View {
    let defect: Defect
    @AppStorage("currency") private var currency: String = "€"

    var body: some View {
        Form {
            Section(header: Text("Defekt")) {
                LabeledContent("Art", value: defect.type.displayName)
                LabeledContent("Schweregrad", value: "\(defect.severity)")
                LabeledContent("Quelle", value: defect.origin == .detected ? "Automatisch" : "Manuell")
            }

            if let imgs = loadImages(), !imgs.isEmpty {
                Section(header: Text("Bild(er)")) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(imgs.enumerated()), id: \.offset) { _, ui in
                                Image(uiImage: ui)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 140, height: 90)
                                    .clipped()
                                    .cornerRadius(8)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            Section(header: Text("Kosten")) {
                let range = defect.typicalCostRange
                HStack { Text("Typische Spanne"); Spacer(); Text("\(money(range.min))–\(money(range.max))\(currency)") }
                HStack { Text("Schätzung aktuell"); Spacer(); Text("~ \(money(defect.estimatedRepairCost))\(currency)") }
            }

            Section(header: Text("Reparaturhinweis")) {
                Text(DefectCatalog.repairAdvice(for: defect.type, option: defect.selectedRepairOption))
            }
        }
        .navigationTitle(defect.type.displayName)
    }

    private func money(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.maximumFractionDigits = 0
        return nf.string(from: NSNumber(value: value)) ?? "\(value)"
    }
    private func loadImages() -> [UIImage]? {
        guard !defect.attachedImageIDs.isEmpty else { return nil }
        let urls = try? FileManager.default.contentsOfDirectory(at: ImageStore.imagesDirectory(), includingPropertiesForKeys: nil)
        let byId: [UUID: URL] = urls?.reduce(into: [:], { dict, url in
            let name = url.lastPathComponent
            let base = name.replacingOccurrences(of: ".jpg", with: "")
            if let uuid = UUID(uuidString: base) { dict[uuid] = url }
        }) ?? [:]
        var images: [UIImage] = []
        for id in defect.attachedImageIDs {
            if let url = byId[id], let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                images.append(img)
            }
        }
        return images
    }
}
