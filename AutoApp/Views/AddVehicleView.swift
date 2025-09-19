import SwiftUI
import PhotosUI

struct AddVehicleView: View {
    @EnvironmentObject private var store: DataStore
    @StateObject private var vm = AddVehicleViewModel()
    @Environment(\.dismiss) private var dismiss

    @State private var photoItems: [PhotosPickerItem] = []
    @AppStorage("currency") private var currency: String = "€"
    @State private var showEvaluationSheet: Bool = false

    // Textfield Strings für Zahlenfelder im neuen Layout
    @State private var yearText: String = ""
    @State private var mileageText: String = ""
    // UI-only Felder für das gewünschte Layout
    @State private var motorText: String = ""
    @State private var powerText: String = ""
    @State private var tuvText: String = ""
    @State private var showTuvPicker: Bool = false
    @State private var tuvMonth: Int = Calendar.current.component(.month, from: Date())
    @State private var tuvYear: Int = Calendar.current.component(.year, from: Date())
    @State private var sellerSelection: String = ""
    @State private var trimText: String = ""

    // keine Make/Model-Vorgaben – freie Eingabe

    var body: some View {
        ZStack {
            Color(hex: "111A22").ignoresSafeArea()

            VStack(spacing: 0) {
                header

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        vehicleInfoSection
                        imagesSection
                        notesSection
                        submitSection

                        if !vm.defects.isEmpty { defectsSection }
                    }
                    .padding(16)
                }
            }
        }
        .onAppear(perform: syncTextFields)
        .sheet(isPresented: $showEvaluationSheet) {
            if let eval = vm.evaluation {
                NavigationStack {
                    EvaluationDetailView(evaluation: eval, currency: currency)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Speichern") {
                                    vm.saveCurrentEvaluation(into: store)
                                    showEvaluationSheet = false
                                    vm.resetForm()
                                    resetTextFields()
                                }
                            }
                        }
                }
            } else {
                Text("Keine Auswertung verfügbar.").padding()
            }
        }
        .navigationBarHidden(true)
    }

    // MARK: - Header
    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .foregroundColor(.white)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            Spacer()
            Text("Fahrzeugdaten")
                .foregroundColor(.white)
                .font(.system(size: 18, weight: .bold))
            Spacer()
            Spacer().frame(width: 44)
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Color(hex: "111A22").opacity(0.9).blur(radius: 0))
    }

    // MARK: - Sections
    private var vehicleInfoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Vehicle Information")
                .foregroundColor(.white)
                .font(.system(size: 18, weight: .semibold))

            // 2-Spalten Grid
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    styledField(label: "Marke", text: $vm.vehicle.make, placeholder: "z. B. Audi")
                    styledField(label: "Modell", text: $vm.vehicle.model, placeholder: "z. B. A4")
                }
                HStack(spacing: 12) {
                    styledNumberField(label: "Baujahr", text: $yearText, placeholder: "z. B. 2023")
                    styledNumberField(label: "Kilometerstand", text: $mileageText, placeholder: "z. B. 15.000")
                }
                styledField(label: "Motor", text: $motorText, placeholder: "z. B. 2.0L TDI")
                HStack(spacing: 12) {
                    styledFieldWithSuffix(label: "Leistung", text: $powerText, placeholder: "z. B. 150", suffix: "PS")
                    tuvWheelField(label: "TÜV BIS",
                                  month: $tuvMonth,
                                  year: $tuvYear,
                                  text: $tuvText,
                                  showPicker: $showTuvPicker)
                }
                HStack(spacing: 12) {
                    menuPicker(label: "Getriebe", selection: $vm.vehicle.transmission, options: Transmission.allCases.map { ($0, $0.rawValue) })
                    menuField(label: "Verkauf durch", selection: $sellerSelection, options: ["Dealer", "Private"], placeholder: "Select Seller")
                }
                styledField(label: "Ausstattungslinie", text: $trimText, placeholder: "z. B. Sport Line")
            }
        }
    }

    private var imagesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fahrzeugbilder (maximal 10)")
                .foregroundColor(.white)
                .font(.system(size: 18, weight: .semibold))

            let cols = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(Array(vm.importedImages.enumerated()), id: \.offset) { idx, img in
                    let ratio = max(0.1, img.size.width / max(img.size.height, 1.0))
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(ratio, contentMode: .fit) // Originalformat beibehalten
                            .frame(maxWidth: .infinity)
                            .cornerRadius(10)

                        Button {
                            vm.removeImage(at: idx)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.white)
                                .background(Circle().fill(Color.black.opacity(0.35)))
                        }
                        .padding(6)
                        .accessibilityLabel("Bild entfernen")
                    }
                }
                let remaining = max(0, 10 - vm.importedImages.count)
                PhotosPicker(selection: $photoItems, maxSelectionCount: remaining == 0 ? 1 : remaining, matching: .images) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color(hex: "4A5F76"), style: StrokeStyle(lineWidth: 2, dash: [6]))
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: "233648").opacity(remaining == 0 ? 0.5 : 1)))
                        if remaining == 0 {
                            Text("Limit erreicht")
                                .foregroundColor(Color(hex: "92ADC9"))
                                .font(.system(size: 12, weight: .medium))
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(Color(hex: "92ADC9"))
                        }
                    }
                    .frame(height: 96)
                }
                .disabled(remaining == 0)
                .onChange(of: photoItems.count) { _ in
                    let items = photoItems
                    Task {
                        await vm.load(items: items)
                        await MainActor.run { photoItems.removeAll() }
                    }
                }
            }

            // Analyse-Button entfernt
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Notizen")
                .foregroundColor(.white)
                .font(.system(size: 18, weight: .semibold))

            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(hex: "233648"))
                    TextEditor(text: Binding($vm.vehicle.notes, replacingNilWith: ""))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 120)
                        .foregroundColor(.white)
                        .tint(Color(hex: "1172D4"))
                        .padding(8)
                }
            }
        }
    }

    private var submitSection: some View {
        let canEstimate = isFormComplete()
        return Button {
            applyTextFields()
            Task {
                await vm.calculateEstimateLLM(engineVariant: motorText,
                                              horsepower: powerText,
                                              trimline: trimText)
                await MainActor.run {
                    showEvaluationSheet = vm.evaluation != nil
                }
            }
        } label: {
            Text("Preis berechnen")
                .font(.system(size: 17, weight: .bold))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
        }
        .buttonStyle(ShinyWideButtonStyle())
        .disabled(!canEstimate)
        .opacity(canEstimate ? 1 : 0.55)
    }

    private var defectsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Erkannte/ausgewählte Defekte")
                .foregroundColor(.white)
                .font(.system(size: 18, weight: .semibold))
            ForEach(vm.defects) { defect in
                NavigationLink(destination: DefectDetailView(defect: binding(for: defect))) {
                    HStack {
                        Text(defect.type.displayName)
                            .foregroundColor(.white)
                        Spacer()
                        Text("Stufe \(defect.severity)")
                            .foregroundColor(.white.opacity(0.6))
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "233648")))
                }
            }
        }
    }

    // MARK: - Helpers
    private func styledField(label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .foregroundColor(Color(hex: "92ADC9"))
                .font(.system(size: 13, weight: .medium))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12).fill(Color(hex: "233648"))
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .foregroundColor(Color(hex: "92ADC9"))
                        .padding(.horizontal, 12)
                }
                TextField("", text: text)
                    .textInputAutocapitalization(.words)
                    .disableAutocorrection(true)
                    .padding(12)
                    .foregroundColor(.white)
            }
        }
    }

    private func styledNumberField(label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .foregroundColor(Color(hex: "92ADC9"))
                .font(.system(size: 13, weight: .medium))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12).fill(Color(hex: "233648"))
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .foregroundColor(Color(hex: "92ADC9"))
                        .padding(.horizontal, 12)
                }
                TextField("", text: text)
                    .keyboardType(.numberPad)
                    .padding(12)
                    .foregroundColor(.white)
            }
        }
    }

    // TÜV BIS – Auswahl über Wheel-Picker für Monat/Jahr
    private func tuvWheelField(label: String, month: Binding<Int>, year: Binding<Int>, text: Binding<String>, showPicker: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .foregroundColor(Color(hex: "92ADC9"))
                .font(.system(size: 13, weight: .medium))
            Button {
                showPicker.wrappedValue = true
            } label: {
                HStack {
                    Text(text.wrappedValue.isEmpty ? "MM/JJJJ" : text.wrappedValue)
                        .foregroundColor(text.wrappedValue.isEmpty ? Color(hex: "92ADC9") : .white)
                    Spacer()
                    Image(systemName: "chevron.down").foregroundColor(Color(hex: "92ADC9"))
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "233648")))
            }
            .sheet(isPresented: showPicker) {
                NavigationStack {
                    VStack {
                        HStack(spacing: 0) {
                            Picker("Monat", selection: month) {
                                ForEach(1...12, id: \.self) { m in
                                    Text(String(format: "%02d", m)).tag(m)
                                }
                            }
                            .pickerStyle(.wheel)
                            .frame(maxWidth: .infinity)

                            let currentYear = Calendar.current.component(.year, from: Date())
                            Picker("Jahr", selection: year) {
                                ForEach(currentYear...(currentYear + 12), id: \.self) { y in
                                    Text("\(y)").tag(y)
                                }
                            }
                            .pickerStyle(.wheel)
                            .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal)
                    }
                    .navigationTitle("TÜV BIS")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Fertig") {
                                text.wrappedValue = String(format: "%02d/%04d", month.wrappedValue, year.wrappedValue)
                                showPicker.wrappedValue = false
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Abbrechen") { showPicker.wrappedValue = false }
                        }
                    }
                }
                .presentationDetents([.height(300), .medium])
            }
        }
    }

    private func styledFieldWithSuffix(label: String, text: Binding<String>, placeholder: String, suffix: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .foregroundColor(Color(hex: "92ADC9"))
                .font(.system(size: 13, weight: .medium))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12).fill(Color(hex: "233648"))
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .foregroundColor(Color(hex: "92ADC9"))
                        .padding(.leading, 12)
                }
                HStack(spacing: 8) {
                    TextField("", text: text)
                        .keyboardType(.numberPad)
                        .foregroundColor(.white)
                        .padding(.vertical, 12)
                        .padding(.leading, 12)
                    Spacer(minLength: 8)
                    Text(suffix)
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.trailing, 12)
                }
            }
        }
    }

    private func styledPicker<T: Hashable & Identifiable>(label: String, selection: Binding<T>, options: [(T, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .foregroundColor(Color(hex: "92ADC9"))
                .font(.system(size: 13, weight: .medium))
            HStack {
                Picker("", selection: selection) {
                    ForEach(0..<options.count, id: \.self) { idx in
                        let pair = options[idx]
                        Text(pair.1).tag(pair.0)
                    }
                }
                .pickerStyle(.menu)
                .tint(.white)
                Spacer()
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "233648")))
        }
    }

    // Styled dropdown equivalent for String selections
    private func menuField(label: String, selection: Binding<String>, options: [String], placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .foregroundColor(Color(hex: "92ADC9"))
                .font(.system(size: 13, weight: .medium))
            Menu {
                ForEach(options, id: \.self) { opt in
                    Button(opt) { selection.wrappedValue = opt }
                }
            } label: {
                HStack {
                    Text(selection.wrappedValue.isEmpty ? placeholder : selection.wrappedValue)
                        .foregroundColor(.white)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .foregroundColor(Color(hex: "92ADC9"))
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "233648")))
            }
        }
    }

    // Styled dropdown for Identifiable options binding to enums
    private func menuPicker<T: Hashable & Identifiable>(label: String, selection: Binding<T>, options: [(T, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .foregroundColor(Color(hex: "92ADC9"))
                .font(.system(size: 13, weight: .medium))
            Menu {
                ForEach(0..<options.count, id: \.self) { idx in
                    let pair = options[idx]
                    Button(pair.1) { selection.wrappedValue = pair.0 }
                }
            } label: {
                HStack {
                    let title = options.first(where: { $0.0.id == selection.wrappedValue.id })?.1
                    Text(title ?? "Select")
                        .foregroundColor(.white)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .foregroundColor(Color(hex: "92ADC9"))
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "233648")))
            }
        }
    }

    private func binding(for defect: Defect) -> Binding<Defect> {
        guard let idx = vm.defects.firstIndex(where: { $0.id == defect.id }) else { return .constant(defect) }
        return $vm.defects[idx]
    }

    private func syncTextFields() {
        // Baujahr bewusst leer lassen, damit der Placeholder sichtbar ist
        // yearText bleibt "" bis der User einen Wert eingibt
        if mileageText.isEmpty { mileageText = vm.vehicle.mileage == 0 ? "" : String(vm.vehicle.mileage) }
        // Übernehme evtl. vorhandene Werte (Make/Model sind direkte Textfelder)
        // TÜV von Text parsen, falls vorhanden
        if !tuvText.isEmpty {
            let comps = tuvText.split(separator: "/")
            if comps.count == 2, let m = Int(comps[0]), let y = Int(comps[1]) {
                if (1...12).contains(m) { tuvMonth = m }
                if (1900...3000).contains(y) { tuvYear = y }
            }
        } else {
            // init mit aktuellem Monat/Jahr, Anzeige leer lassen bis Auswahl bestätigt wird
            let now = Date()
            tuvMonth = Calendar.current.component(.month, from: now)
            tuvYear = Calendar.current.component(.year, from: now)
        }
    }

    private func applyTextFields() {
        if let y = Int(yearText.trimmingCharacters(in: .whitespaces)) {
            vm.vehicle.year = y
        }
        if let km = Int(mileageText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "").replacingOccurrences(of: ".", with: "")) {
            vm.vehicle.mileage = km
        }
        // Make/Model kommen direkt aus den Textfeldern
    }

    private func resetTextFields() {
        yearText = ""
        mileageText = ""
    }

    private func isFormComplete() -> Bool {
        let makeOk = !vm.vehicle.make.trimmingCharacters(in: .whitespaces).isEmpty
        let modelOk = !vm.vehicle.model.trimmingCharacters(in: .whitespaces).isEmpty
        let yearOk = Int(yearText.trimmingCharacters(in: .whitespaces)) != nil
        let kmSanitized = mileageText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "").replacingOccurrences(of: ".", with: "")
        let kmOk = Int(kmSanitized) != nil
        let powerOk = !powerText.trimmingCharacters(in: .whitespaces).isEmpty
        let tuvOk = !tuvText.trimmingCharacters(in: .whitespaces).isEmpty
        let sellerOk = !sellerSelection.trimmingCharacters(in: .whitespaces).isEmpty
        let imagesOk = !vm.importedImages.isEmpty
        return makeOk && modelOk && yearOk && kmOk && powerOk && tuvOk && sellerOk && imagesOk
    }
}

private extension Binding where Value == String {
    init(_ source: Binding<String?>, replacingNilWith placeholder: String) {
        self.init(
            get: { source.wrappedValue ?? placeholder },
            set: { source.wrappedValue = $0.isEmpty ? nil : $0 }
        )
    }
}

struct AddVehicleView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { AddVehicleView().environmentObject(DataStore()) }
    }
}
