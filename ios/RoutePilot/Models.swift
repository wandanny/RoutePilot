import Foundation
import SwiftData

enum StopStatus: String, Codable, CaseIterable {
  case pending, done, failed
}

enum FailureReason: String, Codable, CaseIterable {
  case notHome = "Not home"
  case refused = "Refused delivery"
  case closed = "Business closed"
  case wrongAddress = "Wrong address"
  case other = "Other"
}

enum StopSource {
  static let options: [String] = ["share", "geo", "scan", "csv", "manual", "lucif"]
  static let share = "share"
  static let geo = "geo"
  static let manual = "manual"
  static let scan = "scan"
  static let csv = "csv"
  static let lucif = "lucif"
}

protocol TrackingIdentifiable {
  var trackingId: String { get }
}

enum DuplicateDetection {
  // Exact match on non-blank tracking IDs; callers pass stored IDs as-is.
  static func isDuplicate(_ trackingId: String, matching candidate: String) -> Bool {
    let needle = trackingId.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !needle.isEmpty else { return false }
    return candidate == needle
  }

  static func existing<T: TrackingIdentifiable>(for trackingId: String, in stops: [T]) -> T? {
    return stops.first { isDuplicate(trackingId, matching: $0.trackingId) }
  }
}

enum RetentionPolicy {
  static let window: TimeInterval = 7 * 24 * 60 * 60
  // Date arithmetic can round by a fraction of a millisecond; keep the 7-day boundary inclusive.
  private static let boundaryTolerance: TimeInterval = 0.001

  static func isExpired(_ archivedAt: Date?, now: Date = Date()) -> Bool {
    guard let archivedAt else { return false }
    return now.timeIntervalSince(archivedAt) >= window - boundaryTolerance
  }
}

@Model
final class RouteRecord {
  var id: String
  var name: String
  var date: String
  var active: Bool
  var locked: Bool = false
  @Relationship(deleteRule: .cascade, inverse: \StopRecord.route)
  var stops: [StopRecord] = []

  init(id: String = UUID().uuidString, name: String, date: String, active: Bool, locked: Bool = false) {
    self.id = id
    self.name = name
    self.date = date
    self.active = active
    self.locked = locked
  }
}

@Model
final class StopRecord {
  var id: String
  var route: RouteRecord?
  var address: String
  var label: String
  var recipient: String
  var phone: String
  var notes: String
  var priority: Int
  var windowStart: String
  var windowEnd: String
  var latitude: Double?
  var longitude: Double?
  var orderIndex: Int
  var pinned: Bool
  var status: StopStatus
  var failureReason: FailureReason?
  var failureNote: String
  var retryAt: String
  var trackingId: String
  var estimatedCoordinates: Bool
  var archivedAt: Date? = nil
  var source: String = "manual"
  var rawText: String = ""
  var zone: String = ""
  var codAmount: Double = 0.0
  var podPath: String = ""
  var completedAt: Date? = nil

  init(
    id: String = UUID().uuidString,
    route: RouteRecord? = nil,
    address: String,
    label: String = "",
    recipient: String = "",
    phone: String = "",
    notes: String = "",
    priority: Int = 0,
    windowStart: String = "",
    windowEnd: String = "",
    latitude: Double? = nil,
    longitude: Double? = nil,
    orderIndex: Int = 0,
    pinned: Bool = false,
    status: StopStatus = .pending,
    failureReason: FailureReason? = nil,
    failureNote: String = "",
    retryAt: String = "",
    trackingId: String = "",
    estimatedCoordinates: Bool = false,
    archivedAt: Date? = nil,
    source: String = StopSource.manual,
    rawText: String = "",
    zone: String = "",
    codAmount: Double = 0.0,
    podPath: String = "",
    completedAt: Date? = nil
  ) {
    self.id = id
    self.route = route
    self.address = address
    self.label = label
    self.recipient = recipient
    self.phone = phone
    self.notes = notes
    self.priority = priority
    self.windowStart = windowStart
    self.windowEnd = windowEnd
    self.latitude = latitude
    self.longitude = longitude
    self.orderIndex = orderIndex
    self.pinned = pinned
    self.status = status
    self.failureReason = failureReason
    self.failureNote = failureNote
    self.retryAt = retryAt
    self.trackingId = trackingId
    self.estimatedCoordinates = estimatedCoordinates
    self.archivedAt = archivedAt
    self.source = source
    self.rawText = rawText
    self.zone = zone
    self.codAmount = codAmount
    self.podPath = podPath
    self.completedAt = completedAt
  }
}

extension RouteRecord: Identifiable {}
extension StopRecord: Identifiable {}
extension StopRecord: TrackingIdentifiable {}

@Model
final class GeocodeCacheEntry {
  var key: String
  var latitude: Double
  var longitude: Double
  var source: String
  var createdAt: Date

  init(key: String, latitude: Double, longitude: Double, source: String, createdAt: Date = Date()) {
    self.key = key
    self.latitude = latitude
    self.longitude = longitude
    self.source = source
    self.createdAt = createdAt
  }
}

struct AddressEntry: Codable {
  var a: String
  var n: String
  var p: String
  var y: Double
  var x: Double
}

struct BackupPayload: Codable {
  var routes: [RouteDTO]
  var stops: [StopDTO]
}

struct RouteDTO: Codable {
  var name: String
  var date: String
  var active: Bool
}

struct StopDTO: Codable {
  var id: String = ""
  var address: String = ""
  var label: String = ""
  var recipient: String = ""
  var phone: String = ""
  var notes: String = ""
  var priority: Int = 0
  var windowStart: String = ""
  var windowEnd: String = ""
  var latitude: Double?
  var longitude: Double?
  var orderIndex: Int = 0
  var pinned: Bool = false
  var status: StopStatus = .pending
  var failureReason: FailureReason?
  var failureNote: String = ""
  var retryAt: String = ""
  var trackingId: String = ""
  var estimatedCoordinates: Bool = false
  var archivedAt: Date?
  var source: String = StopSource.manual
  var rawText: String = ""
  var zone: String = ""
  var codAmount: Double = 0.0
  var podPath: String = ""
  var completedAt: Date? = nil

  enum CodingKeys: String, CodingKey {
    case id, address, label, recipient, phone, notes, priority
    case windowStart, windowEnd, latitude, longitude, orderIndex, pinned
    case status, failureReason, failureNote, retryAt, trackingId, estimatedCoordinates
    case archivedAt, source, rawText, zone, codAmount, podPath, completedAt
  }

  init(
    id: String = "",
    address: String = "",
    label: String = "",
    recipient: String = "",
    phone: String = "",
    notes: String = "",
    priority: Int = 0,
    windowStart: String = "",
    windowEnd: String = "",
    latitude: Double? = nil,
    longitude: Double? = nil,
    orderIndex: Int = 0,
    pinned: Bool = false,
    status: StopStatus = .pending,
    failureReason: FailureReason? = nil,
    failureNote: String = "",
    retryAt: String = "",
    trackingId: String = "",
    estimatedCoordinates: Bool = false,
    archivedAt: Date? = nil,
    source: String = StopSource.manual,
    rawText: String = "",
    zone: String = "",
    codAmount: Double = 0.0,
    podPath: String = "",
    completedAt: Date? = nil
  ) {
    self.id = id
    self.address = address
    self.label = label
    self.recipient = recipient
    self.phone = phone
    self.notes = notes
    self.priority = priority
    self.windowStart = windowStart
    self.windowEnd = windowEnd
    self.latitude = latitude
    self.longitude = longitude
    self.orderIndex = orderIndex
    self.pinned = pinned
    self.status = status
    self.failureReason = failureReason
    self.failureNote = failureNote
    self.retryAt = retryAt
    self.trackingId = trackingId
    self.estimatedCoordinates = estimatedCoordinates
    self.archivedAt = archivedAt
    self.source = source
    self.rawText = rawText
    self.zone = zone
    self.codAmount = codAmount
    self.podPath = podPath
    self.completedAt = completedAt
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
    address = try container.decodeIfPresent(String.self, forKey: .address) ?? ""
    label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
    recipient = try container.decodeIfPresent(String.self, forKey: .recipient) ?? ""
    phone = try container.decodeIfPresent(String.self, forKey: .phone) ?? ""
    notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
    priority = try container.decodeIfPresent(Int.self, forKey: .priority) ?? 0
    windowStart = try container.decodeIfPresent(String.self, forKey: .windowStart) ?? ""
    windowEnd = try container.decodeIfPresent(String.self, forKey: .windowEnd) ?? ""
    latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
    longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
    orderIndex = try container.decodeIfPresent(Int.self, forKey: .orderIndex) ?? 0
    pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
    status = try container.decodeIfPresent(StopStatus.self, forKey: .status) ?? .pending
    failureReason = try container.decodeIfPresent(FailureReason.self, forKey: .failureReason)
    failureNote = try container.decodeIfPresent(String.self, forKey: .failureNote) ?? ""
    retryAt = try container.decodeIfPresent(String.self, forKey: .retryAt) ?? ""
    trackingId = try container.decodeIfPresent(String.self, forKey: .trackingId) ?? ""
    estimatedCoordinates = try container.decodeIfPresent(Bool.self, forKey: .estimatedCoordinates) ?? false
    archivedAt = try container.decodeIfPresent(Date.self, forKey: .archivedAt)
    source = try container.decodeIfPresent(String.self, forKey: .source) ?? StopSource.manual
    rawText = try container.decodeIfPresent(String.self, forKey: .rawText) ?? ""
    zone = try container.decodeIfPresent(String.self, forKey: .zone) ?? ""
    codAmount = try container.decodeIfPresent(Double.self, forKey: .codAmount) ?? 0.0
    podPath = try container.decodeIfPresent(String.self, forKey: .podPath) ?? ""
    completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
  }
}
