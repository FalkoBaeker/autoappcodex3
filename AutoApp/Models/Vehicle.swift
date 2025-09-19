import Foundation

public struct StoredImage: Codable, Identifiable, Hashable {
    public let id: UUID
    public let filename: String
    public let creationDate: Date

    public init(id: UUID = UUID(), filename: String, creationDate: Date = Date()) {
        self.id = id
        self.filename = filename
        self.creationDate = creationDate
    }
}

public enum FuelType: String, Codable, CaseIterable, Identifiable {
    case petrol = "Benzin"
    case diesel = "Diesel"
    case hybrid = "Hybrid"
    case electric = "Elektro"
    case other = "Sonstig"

    public var id: String { rawValue }
}

public enum Transmission: String, Codable, CaseIterable, Identifiable {
    case manual = "Manuell"
    case automatic = "Automatik"
    case cvt = "CVT"
    case other = "Sonstig"

    public var id: String { rawValue }
}

public enum VehicleCondition: String, Codable, CaseIterable, Identifiable {
    case excellent = "Sehr gut"
    case good = "Gut"
    case fair = "In Ordnung"
    case poor = "Mangelhaft"

    public var id: String { rawValue }
}

public struct Vehicle: Codable, Identifiable, Equatable {
    public let id: UUID
    public var make: String
    public var model: String
    public var year: Int
    public var mileage: Int
    public var fuelType: FuelType
    public var transmission: Transmission
    public var condition: VehicleCondition
    public var notes: String?
    public var images: [StoredImage]

    public init(
        id: UUID = UUID(),
        make: String = "",
        model: String = "",
        year: Int = Calendar.current.component(.year, from: Date()),
        mileage: Int = 0,
        fuelType: FuelType = .petrol,
        transmission: Transmission = .manual,
        condition: VehicleCondition = .good,
        notes: String? = nil,
        images: [StoredImage] = []
    ) {
        self.id = id
        self.make = make
        self.model = model
        self.year = year
        self.mileage = mileage
        self.fuelType = fuelType
        self.transmission = transmission
        self.condition = condition
        self.notes = notes
        self.images = images
    }
}

