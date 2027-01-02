import Foundation
import UIKit
import Security
import Vision
import UserNotifications
import CoreLocation

// MARK: - Zones, earnings and shared-pin matching

enum ZoneAssigner {
  private static let areaKeywords = try! NSRegularExpression(
    pattern: "(?i)\\b(?:taman|kampung|kg\\.?|perumahan|bandar|desa|papan)\\s+([a-z0-9/]+(?:\\s+[a-z0-9/]+)?)"
  )

  static func areaName(_ address: String) -> String {
    let range = NSRange(address.startIndex..., in: address)
    guard let match = areaKeywords.firstMatch(in: address, range: range),
          match.numberOfRanges > 1,
          let group = Range(match.range(at: 1), in: address) else { return "" }
    return String(address[group]).lowercased()
      .split(separator: " ").prefix(3).joined(separator: " ")
  }

  static func assign(_ stops: [StopRecord]) -> [String: String] {
    let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    var known: [String: String] = [:]
    for stop in stops {
      if !stop.zone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        let key = areaName(stop.address).isEmpty ? stop.zone : areaName(stop.address)
        if known[key] == nil {
          known[key] = stop.zone.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        }
      }
      let area = areaName(stop.address)
      if !area.isEmpty && known[area] == nil {
        known[area] = String(letters[known.count % letters.count])
      }
    }
    var result: [String: String] = [:]
    for stop in stops {
      let manual = stop.zone.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
      result[stop.id] = manual.isEmpty ? (known[areaName(stop.address)] ?? "") : manual
    }
    return result
  }
}

struct EarningsSummary {
  var todayDelivered: Int = 0
  var todayCommission: Double = 0.0
  var todayCod: Double = 0.0
  var monthCommission: Double = 0.0
  var monthCod: Double = 0.0
}

enum EarningsCalculator {
  static func summary(_ stops: [StopRecord], ratePerParcel: Double, now: Date = Date()) -> EarningsSummary {
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: now)
    let monthStart = calendar.date(from: DateComponents(
      year: calendar.component(.year, from: now),
      month: calendar.component(.month, from: now),
      day: 1,
    )) ?? today
    var result = EarningsSummary()
    for stop in stops where stop.status == .done {
      guard let at = stop.completedAt else { continue }
      if at >= today {
        result.todayDelivered += 1
        result.todayCommission += ratePerParcel
        result.todayCod += stop.codAmount
      }
      if at >= monthStart {
        result.monthCommission += ratePerParcel
        result.monthCod += stop.codAmount
      }
    }
    return result
  }
}

enum PinMatcher {
  static let defaultMaxMeters: Double = 400.0

  static func distanceMeters(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
    let earthRadius = 6_371_000.0
    let dLat = (lat2 - lat1) * .pi / 180.0
    let dLon = (lon2 - lon1) * .pi / 180.0
    let a = pow(sin(dLat / 2), 2) +
      cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * pow(sin(dLon / 2), 2)
    return earthRadius * 2 * atan2(sqrt(a), sqrt(1 - a))
  }

  static func nearestStop(_ stops: [StopRecord], latitude: Double, longitude: Double,
                          maxMeters: Double = defaultMaxMeters) -> StopRecord? {
    let located = stops.filter { $0.latitude != nil && $0.longitude != nil }
    guard !located.isEmpty else { return nil }
    let sorted = located.sorted { a, b in
      distanceMeters(latitude, longitude, a.latitude!, a.longitude!) <
        distanceMeters(latitude, longitude, b.latitude!, b.longitude!)
    }
    guard let best = sorted.first else { return nil }
    return distanceMeters(latitude, longitude, best.latitude!, best.longitude!) <= maxMeters ? best : nil
  }
}

enum PodStore {
  private static func directory() -> URL {
    let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
      ?? FileManager.default.temporaryDirectory
    let dir = base.appendingPathComponent("pod", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  static func save(_ image: UIImage, stopId: String) -> String? {
    let maxSide: CGFloat = 1280
    let longest = max(image.size.width, image.size.height)
    let scale = min(1, maxSide / (longest > 0 ? longest : 1))
    let sized: UIImage
    if scale < 1 {
      let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
      sized = UIGraphicsImageRenderer(size: target).image { _ in
        image.draw(in: CGRect(origin: .zero, size: target))
      }
    } else {
      sized = image
    }
    guard let data = sized.jpegData(compressionQuality: 0.7) else { return nil }
    let url = directory().appendingPathComponent("\(stopId).jpg")
    do {
      try data.write(to: url, options: .atomic)
      return url.path
    } catch { return nil }
  }

  static func load(_ path: String) -> UIImage? {
    guard !path.isEmpty else { return nil }
    return UIImage(contentsOfFile: path)
  }

  static func delete(_ path: String) {
    guard !path.isEmpty else { return }
    try? FileManager.default.removeItem(atPath: path)
  }
}

// MARK: - Secure settings

enum CloudConsent {
  private static let key = "routepilot.cloud_consent"

  static var granted: Bool {
    // Versions before 2.1.0 treated a saved lucif key as consent. Preserve that
    // behaviour for existing installs so share-text rescue keeps working.
    if UserDefaults.standard.object(forKey: key) == nil,
       !KeychainStore.read(key: "lucif_api_key").isEmpty {
      grant()
    }
    return UserDefaults.standard.bool(forKey: key)
  }

  static func grant() {
    UserDefaults.standard.set(true, forKey: key)
  }
}

struct ScreenshotStop: Codable, Equatable {
  var name: String = ""
  var address: String = ""
  var postcode: String = ""
  var trackingId: String = ""
}

enum ScreenshotListParser {
  private static let awbPattern = try? NSRegularExpression(pattern: #"(?i)\b(?:SPXMY|MY)[A-Z0-9]{8,}\b"#)

  static func isValidAwb(_ value: String) -> Bool {
    guard let awbPattern else { return false }
    return awbPattern.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil
  }

  static func parse(_ raw: String) -> [ScreenshotStop] {
    let start = raw.firstIndex(of: "[")
    let end = raw.lastIndex(of: "]")
    var slice: String
    if let start, let end, end > start {
      slice = String(raw[start...end])
    } else {
      guard let objectStart = raw.firstIndex(of: "{"),
            let objectEnd = raw.lastIndex(of: "}"),
            objectEnd > objectStart else { return [] }
      let wrapper = String(raw[objectStart...objectEnd])
      guard let data = wrapper.data(using: .utf8),
            let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [String: Any],
            let array = obj["stops"] as? [Any] else { return [] }
      slice = (try? JSONSerialization.data(withJSONObject: array, options: [])).flatMap {
        String(data: $0, encoding: .utf8)
      } ?? ""
    }
    guard let data = slice.data(using: .utf8),
          let array = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [Any] else {
      return []
    }
    return array.compactMap { item -> ScreenshotStop? in
      guard let dict = item as? [String: Any] else { return nil }
      let stop = ScreenshotStop(
        name: text(dict["name"]),
        address: text(dict["address"]),
        postcode: text(dict["postcode"]),
        trackingId: text(dict["trackingId"])
      )
      return stop.name.isEmpty && stop.address.isEmpty ? nil : stop
    }
  }

  private static func text(_ value: Any?) -> String {
    guard let value, !(value is NSNull) else { return "" }
    if let string = value as? String {
      return string.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    if let number = value as? NSNumber { return number.stringValue }
    return ""
  }
}

enum GeoClusterGuard {
  static let maxDistance: CLLocationDistance = 50_000

  static func outlierIDs(_ points: [String: (Double, Double)]) -> Set<String> {
    guard points.count >= 3 else { return [] }
    let latitudes = points.values.map(\.0).sorted()
    let longitudes = points.values.map(\.1).sorted()
    let mid = latitudes.count / 2
    let centre = CLLocation(latitude: latitudes[mid], longitude: longitudes[mid])
    return Set(points.compactMap { id, point in
      let candidate = CLLocation(latitude: point.0, longitude: point.1)
      return candidate.distance(from: centre) > maxDistance ? id : nil
    })
  }
}

enum AddressCleaner {
  static func clean(_ address: String, recipientPostcode: String) -> String {
    var text = address
    text = replace(text, #"(?i)\b(?:SPXMY|MY)[A-Z0-9]{8,}\b"#, "")
    text = replace(text, #"(?i)\b(?:buyer|seller|order|recipient)\s+details\s*(?:\([^)]*\))?"#, "")
    text = replace(text, #"(?i)\b(?:penerima|pengirim)\b"#, "")
    text = replace(text, #"(?i)\bpostc(?:ode|ade|od)\s*[:.]?\s*\d{5}\b"#, "")
    text = replace(text, #"(?i)(?<!\w)(?:M\s*-\s*M|COD|NSS)(?!\w)"#, "")
    stripStrayPostcodes(&text, recipientPostcode: recipientPostcode)
    for _ in 0..<3 { text = replace(text, #",\s*,"#, ",") }
    text = replace(text, #"\s{2,}"#, " ")
    return text.trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
  }

  private static func stripStrayPostcodes(_ text: inout String, recipientPostcode: String) {
    guard let regex = try? NSRegularExpression(pattern: #"\b\d{5}\b"#) else { return }
    let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed()
    let lotContext = try? NSRegularExpression(pattern: #"(?i)(?:lot|plot|no\.?|jln|jalan)\s*\D{0,3}$"#)
    for match in matches {
      guard let range = Range(match.range, in: text) else { continue }
      let value = String(text[range])
      if value == recipientPostcode { continue }
      let before = String(String(text[..<range.lowerBound]).suffix(16))
      if let lotContext, lotContext.firstMatch(in: before, range: NSRange(before.startIndex..., in: before)) != nil {
        continue
      }
      text.removeSubrange(range)
    }
  }

  private static func replace(_ text: String, _ pattern: String, _ template: String) -> String {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
    return regex.stringByReplacingMatches(
      in: text,
      range: NSRange(text.startIndex..., in: text),
      withTemplate: template
    )
  }
}

enum ReadingOrder {
  static let onDevice = "on_device"
  static let ai = "ai"
  private static let key = "routepilot.reading_mode"

  static var mode: String {
    return UserDefaults.standard.string(forKey: key) ?? ai
  }

  static func save(_ mode: String) {
    UserDefaults.standard.set(mode, forKey: key)
  }

  static func useCloudFirst(_ mode: String) -> Bool {
    return mode == ai
  }
}

enum KeychainStore {
  static func save(_ value: String, key: String) {
    guard let data = value.data(using: .utf8) else { return }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: key,
      kSecValueData as String: data,
    ]
    SecItemDelete(query as CFDictionary)
    SecItemAdd(query as CFDictionary, nil)
  }

  static func read(key: String) -> String {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: key,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
          let data = item as? Data,
          let value = String(data: data, encoding: .utf8) else { return "" }
    return value
  }
}

// MARK: - Parsers

enum LabelParser {
  struct Result {
    var name: String = ""
    var address: String = ""
    var postcode: String = ""
    var phone: String = ""
    var warnings: [String] = []
  }

  static func parse(_ text: String) -> Result {
    let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    let recipientIndex = lines.firstIndex {
      $0.localizedCaseInsensitiveContains("Recipient") || $0.localizedCaseInsensitiveContains("Penerima")
    }
    let start = recipientIndex.map { $0 + 1 }
      ?? lines.firstIndex { $0.hasPrefix("Address:") }
      ?? lines.endIndex
    var result = Result()
    var i = start
    while i < lines.count {
      let line = lines[i]
      if result.name.isEmpty, line.hasPrefix("Name:") {
        result.name = String(line.dropFirst("Name:".count)).trimmingCharacters(in: .whitespaces)
      }
      if result.address.isEmpty, line.hasPrefix("Address:") {
        var parts = [String(line.dropFirst("Address:".count)).trimmingCharacters(in: .whitespaces)]
        var j = i + 1
        while j < lines.count, !lines[j].hasPrefix("Postcode:"), !lines[j].hasPrefix("Name:"),
              !lines[j].localizedCaseInsensitiveContains("Details") {
          parts.append(lines[j])
          j += 1
        }
        result.address = parts.joined(separator: ", ")
        if j < lines.count, lines[j].hasPrefix("Postcode:") {
          result.postcode = digits(lines[j], length: 5)
        }
      }
      i += 1
    }
    if result.postcode.isEmpty {
      result.postcode = digits(text, length: 5)
      if !result.postcode.isEmpty { result.warnings.append("Postcode inferred") }
    }
    result.phone = phoneNumber(text)
    if result.address.isEmpty { result.warnings.append("No address found") }
    if result.name.isEmpty { result.warnings.append("No recipient name found") }
    return result
  }

  private static func digits(_ text: String, length: Int) -> String {
    let numbers = text.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { $0.count == length }
    return numbers.first ?? ""
  }

  private static func phoneNumber(_ text: String) -> String {
    let pattern = #"(?:\+?60)?0\d{1,2}[- ]?\d{3,4}[- ]?\d{3,4}"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return "" }
    let range = NSRange(text.startIndex..., in: text)
    guard let match = regex.firstMatch(in: text, range: range),
          let found = Range(match.range, in: text) else { return "" }
    return String(text[found])
  }
}

enum CsvParser {
  static func parse(_ text: String) -> [[String: String]] {
    let lines = text.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    guard let first = lines.first else { return [] }
    let delimiter: Character = first.filter { $0 == ";" }.count > first.filter { $0 == "," }.count ? ";" : ","
    let rows = lines.map { split($0, delimiter) }
    let headers = rows[0].map { $0.lowercased() }
    return rows.dropFirst().map { cells in
      Dictionary(uniqueKeysWithValues: zip(headers, cells))
    }
  }

  private static func split(_ line: String, _ delimiter: Character) -> [String] {
    var result: [String] = []
    var current = ""
    var quoted = false
    for ch in line {
      if ch == "\"" { quoted.toggle() }
      else if ch == delimiter && !quoted {
        result.append(current)
        current = ""
      } else { current.append(ch) }
    }
    result.append(current)
    return result
  }
}

// MARK: - Address normalization

enum AddressNormalizer {
  private static let ignored = Set(["no", "taiping", "kamunting", "simpang", "perak", "malaysia"])

  static func normalize(_ text: String) -> String {
    let lower = text.lowercased()
    let cleaned = lower.replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
    return cleaned.components(separatedBy: " ").filter { !$0.isEmpty }.joined(separator: " ")
  }

  static func key(_ text: String) -> String {
    let cleaned = normalize(text)
    let parts = cleaned.components(separatedBy: " ").filter { token in
      !ignored.contains(token) && !(token.count == 5 && token.allSatisfy { $0.isNumber })
    }
    return parts.joined(separator: " ")
  }

  static func postcode(_ text: String) -> String? {
    normalize(text).components(separatedBy: " ").first { $0.count == 5 && $0.allSatisfy { $0.isNumber } }
  }
}

// MARK: - On-device OCR

enum DeviceOCR {
  static func fields(from image: UIImage) async -> LabelParser.Result {
    guard let cgImage = image.cgImage else {
      return LabelParser.Result(warnings: ["Could not read the image"])
    }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
    do {
      try handler.perform([request])
      let observations = request.results ?? []
      let text = observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
      guard !text.isEmpty else { return LabelParser.Result(warnings: ["No text found on the label"]) }
      return LabelParser.parse(text)
    } catch {
      return LabelParser.Result(warnings: ["On-device reading failed — enter the address manually"])
    }
  }
}

// MARK: - Notifications

enum NotificationScheduler {
  static func requestPermission() async -> Bool {
    let center = UNUserNotificationCenter.current()
    let settings = await center.notificationSettings()
    if settings.authorizationStatus != .notDetermined {
      if settings.authorizationStatus == .authorized { configure() }
      return settings.authorizationStatus == .authorized
    }
    guard let granted = try? await center.requestAuthorization(options: [.alert, .sound, .badge]) else { return false }
    if granted { configure() }
    return granted
  }

  static func configure() {
    let category = UNNotificationCategory(
      identifier: "deliveryWindow", actions: [], intentIdentifiers: [], options: []
    )
    UNUserNotificationCenter.current().setNotificationCategories([category])
  }

  static func schedule(label: String, windowStart: String, stopID: String) {
    guard let time = parseTime(windowStart) else { return }
    let now = Date()
    guard let window = Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: now),
          let fireDate = Calendar.current.date(byAdding: .minute, value: -30, to: window) else { return }
    var fire = fireDate
    if fire <= now { fire = Calendar.current.date(byAdding: .day, value: 1, to: fire) ?? now }
    let trigger = UNCalendarNotificationTrigger(
      dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire),
      repeats: false
    )
    let content = UNMutableNotificationContent()
    content.title = "Delivery window"
    content.body = "\(label) opens at \(windowStart)."
    content.sound = .default
    content.categoryIdentifier = "deliveryWindow"
    let request = UNNotificationRequest(identifier: "window-\(stopID)", content: content, trigger: trigger)
    UNUserNotificationCenter.current().add(request)
  }

  static func cancel(stopID: String) {
    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["window-\(stopID)"])
  }

  private static func parseTime(_ value: String) -> (hour: Int, minute: Int)? {
    let parts = value.split(separator: ":").map { Int($0) }
    guard parts.count == 2, let hour = parts[0], let minute = parts[1],
          (0...23).contains(hour), (0...59).contains(minute) else { return nil }
    return (hour, minute)
  }
}

// MARK: - AI client

private struct ChatResponse: Decodable {
  struct Choice: Decodable { struct Message: Decodable { var content: String }; var message: Message }
  var choices: [Choice]
}

enum LucifClient {
  static let endpoint = URL(string: "https://lucif.ai/v1/chat/completions")!

  static func fields(fromShareText text: String) async throws -> LabelParser.Result {
    let key = KeychainStore.read(key: "lucif_api_key")
    guard !key.isEmpty else {
      throw NSError(domain: "RoutePilot", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Set an API key in AI settings"])
    }
    let prompt = "Read this shared parcel text. Return ONLY compact JSON: {\"name\":...,\"address\":...,\"postcode\":...,\"phone\":...} for the RECIPIENT, not the sender. Use null if unknown.\n\n" + text
    let body: [String: Any] = [
      "model": "lucif",
      "max_tokens": 250,
      "messages": [["role": "user", "content": prompt]],
    ]
    let content = try await chat(body, key: key)
    return decodeFields(content)
  }

  static func fields(from image: UIImage) async throws -> LabelParser.Result {
    let key = KeychainStore.read(key: "lucif_api_key")
    guard !key.isEmpty else {
      throw NSError(domain: "RoutePilot", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Set an API key in AI settings"])
    }
    guard let data = image.jpegData(compressionQuality: 0.8) else {
      throw NSError(domain: "RoutePilot", code: 2)
    }
    let base64 = data.base64EncodedString()
    let prompt = "Read this parcel label. Return ONLY compact JSON: {\"name\":...,\"address\":...,\"postcode\":...,\"phone\":...} for the RECIPIENT, not the sender. Use null if unknown."
    let body: [String: Any] = [
      "model": "lucif",
      "max_tokens": 250,
      "messages": [["role": "user", "content": [
        ["type": "text", "text": prompt],
        ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + base64]],
      ]]],
    ]
    let content = try await chat(body, key: key)
    return decodeFields(content)
  }

  static func stops(fromScreenshot image: UIImage) async throws -> [ScreenshotStop] {
    let key = KeychainStore.read(key: "lucif_api_key")
    guard !key.isEmpty else {
      throw NSError(domain: "RoutePilot", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Set an API key in AI settings"])
    }
    let scaled: UIImage
    if max(image.size.width, image.size.height) > 1280 {
      let ratio = 1280 / max(image.size.width, image.size.height)
      let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
      scaled = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    } else {
      scaled = image
    }
    guard let data = scaled.jpegData(compressionQuality: 0.82) else {
      throw NSError(domain: "RoutePilot", code: 2)
    }
    let prompt = "Read this courier delivery list screenshot. Return ONLY a compact JSON array, one object per delivery stop in reading order: [{\"name\":...,\"address\":...,\"postcode\":...,\"trackingId\":...}]. Use null for unknown fields. Do not include sender or warehouse addresses."
    let body: [String: Any] = [
      "model": "lucif",
      "max_tokens": 2000,
      "messages": [["role": "user", "content": [
        ["type": "text", "text": prompt],
        ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + data.base64EncodedString()]],
      ]]],
    ]
    let content = try await chat(body, key: key)
    return ScreenshotListParser.parse(content)
  }

  private static func chat(_ body: [String: Any], key: String) async throws -> String {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, _) = try await URLSession.shared.data(for: request)
    let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
    return decoded.choices.first?.message.content ?? ""
  }

  private static func decodeFields(_ raw: String) -> LabelParser.Result {
    guard let json = extractJSON(raw) else { return LabelParser.Result(warnings: ["No JSON in AI response"]) }
    return LabelParser.Result(
      name: json["name"] as? String ?? "",
      address: json["address"] as? String ?? "",
      postcode: json["postcode"] as? String ?? "",
      phone: json["phone"] as? String ?? "",
    )
  }

  private static func extractJSON(_ raw: String) -> [String: Any]? {
    guard let start = raw.firstIndex(of: "{"), let end = raw.lastIndex(of: "}") else { return nil }
    let slice = String(raw[start...end])
    guard let data = slice.data(using: .utf8) else { return nil }
    return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
  }
}

// MARK: - Geocoding and routing

enum AddressSupport {
  static let maxAreaDistance: CLLocationDistance = 50_000
  static let maxPostcodeDistance: CLLocationDistance = 15_000

  static func isPlausible(latitude: Double, longitude: Double, near origin: (Double, Double)?) -> Bool {
    guard let origin else { return true }
    let point = CLLocation(latitude: latitude, longitude: longitude)
    let centre = CLLocation(latitude: origin.0, longitude: origin.1)
    return point.distance(from: centre) <= maxAreaDistance
  }
}

enum AppleGeocoder {
  static func geocode(_ address: String) async -> (Double, Double)? {
    let geocoder = CLGeocoder()
    guard let placemark = try? await geocoder.geocodeAddressString(address),
          let location = placemark.first?.location else { return nil }
    return (location.coordinate.latitude, location.coordinate.longitude)
  }

  static func reverse(latitude: Double, longitude: Double) async -> String? {
    let location = CLLocation(latitude: latitude, longitude: longitude)
    let placemarks = try? await CLGeocoder().reverseGeocodeLocation(location)
    guard let placemark = placemarks?.first else { return nil }
    let parts = [placemark.name, placemark.locality, placemark.administrativeArea, placemark.country]
    let label = parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    return label.isEmpty ? nil : label
  }
}

enum ShortLinkResolver {
  static func resolve(_ urlString: String) async -> String? {
    guard let url = URL(string: urlString) else { return nil }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
    request.setValue("RoutePilot/2.1 (share handoff)", forHTTPHeaderField: "User-Agent")
    do {
      let (_, response) = try await URLSession.shared.data(for: request)
      return response.url?.absoluteString
    } catch {
      return nil
    }
  }
}

enum Nominatim {
  static func geocode(_ address: String, structured: Bool = false) async -> (Double, Double)? {
    var components = URLComponents(string: "https://nominatim.openstreetmap.org/search")!
    var items = [
      URLQueryItem(name: "format", value: "json"),
      URLQueryItem(name: "limit", value: "1"),
    ]
    if structured {
      items += [
        URLQueryItem(name: "street", value: address),
        URLQueryItem(name: "city", value: "Taiping"),
        URLQueryItem(name: "state", value: "Perak"),
        URLQueryItem(name: "country", value: "Malaysia"),
      ]
    } else {
      items.append(URLQueryItem(name: "q", value: address))
    }
    components.queryItems = items
    guard let url = components.url else { return nil }
    var request = URLRequest(url: url)
    request.setValue("RoutePilot/1.0 (courier route helper)", forHTTPHeaderField: "User-Agent")
    guard let (data, _) = try? await URLSession.shared.data(for: request),
          let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
          let first = array.first else { return nil }
    let lat = (first["lat"] as? String).flatMap { Double($0) }
    let lon = (first["lon"] as? String).flatMap { Double($0) }
    guard let lat, let lon else { return nil }
    return (lat, lon)
  }
}

enum Geocoder {
  static func acceptable(_ address: String, latitude: Double, longitude: Double, restrictToArea: Bool, origin: (Double, Double)?) -> Bool {
    if restrictToArea, !AddressSupport.isPlausible(latitude: latitude, longitude: longitude, near: origin) {
      return false
    }
    if let postcode = AddressNormalizer.postcode(address),
       let centroid = LocalAddressIndex.shared.postcodeCentroid(postcode) {
      let point = CLLocation(latitude: latitude, longitude: longitude)
      let centre = CLLocation(latitude: centroid.0, longitude: centroid.1)
      if point.distance(from: centre) > AddressSupport.maxPostcodeDistance { return false }
    }
    return true
  }

  static func resolve(_ address: String, restrictToArea: Bool, origin: (Double, Double)?) async -> (Double, Double)? {
    let acceptable: (Double, Double) -> Bool = { lat, lon in
      self.acceptable(address, latitude: lat, longitude: lon, restrictToArea: restrictToArea, origin: origin)
    }
    if let point = await TomTomClient.geocode(address, restrictToArea: restrictToArea, origin: origin),
       acceptable(point.0, point.1) { return point }
    if let point = await AppleGeocoder.geocode(address), acceptable(point.0, point.1) { return point }
    if let point = await Nominatim.geocode(address, structured: restrictToArea), acceptable(point.0, point.1) { return point }
    return nil
  }
}

enum TomTomClient {
  private static let pathAllowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~,:()&"))

  static var hasKey: Bool { !KeychainStore.read(key: "tomtom_api_key").isEmpty }

  static func geocode(_ address: String, restrictToArea: Bool, origin: (Double, Double)?) async -> (Double, Double)? {
    let key = KeychainStore.read(key: "tomtom_api_key")
    guard !key.isEmpty,
          let encoded = address.addingPercentEncoding(withAllowedCharacters: pathAllowed),
          var components = URLComponents(string: "https://api.tomtom.com/search/2/geocode/\(encoded).json") else { return nil }
    var items = [
      URLQueryItem(name: "key", value: key),
      URLQueryItem(name: "limit", value: "1"),
      URLQueryItem(name: "countrySet", value: "MY"),
    ]
    if restrictToArea, let origin {
      items += [
        URLQueryItem(name: "lat", value: String(origin.0)),
        URLQueryItem(name: "lon", value: String(origin.1)),
        URLQueryItem(name: "radius", value: "50000"),
      ]
    }
    components.queryItems = items
    guard let data = await fetch(components),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let results = json["results"] as? [[String: Any]],
          let first = results.first,
          let position = first["position"] as? [String: Any],
          let lat = position["lat"] as? Double,
          let lon = position["lon"] as? Double else { return nil }
    return (lat, lon)
  }

  static func table(origin: (Double, Double), stops: [(Double, Double)]) async -> [[Double]]? {
    let key = KeychainStore.read(key: "tomtom_api_key")
    guard !key.isEmpty, let url = URL(string: "https://api.tomtom.com/routing/1/matrix/json?key=\(key)") else { return nil }
    let points = ([origin] + stops).map { ["point": ["latitude": $0.0, "longitude": $0.1] as [String: Double]] }
    let body: [String: Any] = ["origins": points, "destinations": points]
    guard let payload = try? JSONSerialization.data(withJSONObject: body) else { return nil }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = payload
    guard let (data, _) = try? await URLSession.shared.data(for: request),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let matrix = json["matrix"] as? [[[String: Any]]],
          !matrix.isEmpty else { return nil }
    let durations = matrix.map { row in
      row.map { cell -> Double in
        guard let response = cell["response"] as? [String: Any],
              let summary = response["routeSummary"] as? [String: Any] else { return 0 }
        return summary["travelTimeInSeconds"] as? Double ?? 0
      }
    }
    return durations
  }

  static func route(origin: (Double, Double), stops: [(Double, Double)]) async -> RoutePath? {
    let key = KeychainStore.read(key: "tomtom_api_key")
    let coords = ([origin] + stops).map { "\($0.0),\($0.1)" }.joined(separator: ":")
    guard !key.isEmpty,
          let path = coords.addingPercentEncoding(withAllowedCharacters: pathAllowed),
          var components = URLComponents(string: "https://api.tomtom.com/routing/1/calculateRoute/\(path)/json") else { return nil }
    components.queryItems = [
      URLQueryItem(name: "key", value: key),
      URLQueryItem(name: "travelMode", value: "car"),
      URLQueryItem(name: "routeType", value: "fastest"),
    ]
    guard let data = await fetch(components),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let routes = json["routes"] as? [[String: Any]],
          let first = routes.first else { return nil }
    var points: [(Double, Double)] = []
    if let legs = first["legs"] as? [[String: Any]] {
      for leg in legs {
        if let coords = leg["points"] as? [[String: Any]] {
          for point in coords {
            if let lat = point["latitude"] as? Double, let lon = point["longitude"] as? Double {
              points.append((lat, lon))
            }
          }
        }
      }
    }
    let summary = first["summary"] as? [String: Any]
    return RoutePath(
      points: points,
      distanceKm: (summary?["lengthInMeters"] as? Double ?? 0) / 1000,
      durationMin: (summary?["travelTimeInSeconds"] as? Double ?? 0) / 60
    )
  }

  private static func fetch(_ components: URLComponents) async -> Data? {
    guard let url = components.url,
          let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url)) else { return nil }
    return data
  }
}

struct RoutePath {
  var points: [(Double, Double)] = []
  var distanceKm: Double = 0
  var durationMin: Double = 0
}

enum Osrm {
  static func route(origin: (Double, Double), stops: [(Double, Double)]) async -> RoutePath? {
    let coords = [origin] + stops
    let path = coords.map { "\($0.1),\($0.0)" }.joined(separator: ";")
    guard let url = URL(string: "https://router.project-osrm.org/route/v1/driving/\(path)?overview=full&geometries=geojson&steps=false"),
          let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url)),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let routes = json["routes"] as? [[String: Any]],
          let first = routes.first else { return nil }
    var points: [(Double, Double)] = []
    if let geometry = first["geometry"] as? [String: Any],
       let coordinates = geometry["coordinates"] as? [[Double]] {
      for pair in coordinates where pair.count >= 2 {
        points.append((pair[1], pair[0]))
      }
    }
    return RoutePath(
      points: points,
      distanceKm: (first["distance"] as? Double ?? 0) / 1000,
      durationMin: (first["duration"] as? Double ?? 0) / 60,
    )
  }

  static func table(origin: (Double, Double), stops: [(Double, Double)]) async -> [[Double]]? {
    let coords = [origin] + stops
    let path = coords.map { "\($0.1),\($0.0)" }.joined(separator: ";")
    guard let url = URL(string: "https://router.project-osrm.org/table/v1/driving/\(path)?annotations=duration"),
          let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url)),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let durations = json["durations"] as? [[Double]] else { return nil }
    return durations
  }
}

enum RouteOrderingPolicy {
  static func minuteOfDay(_ value: String) -> Int? {
    let parts = value.components(separatedBy: ":")
    guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
          (0...23).contains(hour), (0...59).contains(minute) else { return nil }
    return hour * 60 + minute
  }

  static func reorderedIndicesWithWindows(
    matrix: [[Double]],
    stops: [StopRecord],
    locked: Bool,
    startMinute: Int,
  ) -> [Int]? {
    guard !locked, !stops.isEmpty else { return nil }
    let count = stops.count
    func travelMinutes(_ from: Int, _ to: Int) -> Double {
      guard matrix.indices.contains(from), matrix[from].indices.contains(to) else { return 600 }
      return min(600, max(0, matrix[from][to] / 60.0))
    }
    func penalty(_ arrival: Int, _ stop: StopRecord) -> Double {
      guard let start = minuteOfDay(stop.windowStart) else { return 0 }
      let end = minuteOfDay(stop.windowEnd) ?? (start + 60)
      if arrival < start { return Double(start - arrival) * 0.3 }
      if arrival > end { return 120 + Double(arrival - end) * 3 }
      return 0
    }
    var best: [Int] = []
    var bestCost = Double.greatestFiniteMagnitude
    for last in 1...count {
      var remaining = Array(1...count).filter { $0 != last }
      var order: [Int] = []
      var at = 0
      var clock = Double(startMinute)
      var cost = 0.0
      while !remaining.isEmpty {
        guard let next = remaining.min(by: { a, b in
          let legA = travelMinutes(at, a)
          let legB = travelMinutes(at, b)
          let bonusA = min(60, Double(stops[a - 1].priority) * 10)
          let bonusB = min(60, Double(stops[b - 1].priority) * 10)
          return legA + penalty(Int(clock + legA), stops[a - 1]) - bonusA <
                 legB + penalty(Int(clock + legB), stops[b - 1]) - bonusB
        }) else { break }
        let leg = travelMinutes(at, next)
        let bonus = min(60, Double(stops[next - 1].priority) * 10)
        cost += leg + penalty(Int(clock + leg), stops[next - 1]) - bonus
        clock += leg + 2
        order.append(next)
        remaining.removeAll { $0 == next }
        at = next
      }
      let lastLeg = travelMinutes(at, last)
      cost += lastLeg + penalty(Int(clock + lastLeg), stops[last - 1])
      order.append(last)
      if cost < bestCost { bestCost = cost; best = order }
    }
    return best
  }

  static func reorderedIndices(matrix: [[Double]], stopCount: Int, locked: Bool) -> [Int]? {
    guard !locked, stopCount > 0 else { return nil }
    return RouteSolver.order(matrix: matrix, stopCount: stopCount)
  }
}

enum RouteSolver {
  static func order(matrix: [[Double]], stopCount: Int) -> [Int] {
    guard stopCount > 0 else { return [] }
    func cost(_ from: Int, _ to: Int) -> Double {
      guard matrix.indices.contains(from), matrix[from].indices.contains(to) else { return Double.greatestFiniteMagnitude / 4 }
      return matrix[from][to]
    }
    var best: [Int] = []
    var bestCost = Double.greatestFiniteMagnitude
    for last in 1...stopCount {
      var remaining = Array(1...stopCount).filter { $0 != last }
      var order: [Int] = []
      var current = 0
      while !remaining.isEmpty {
        guard let next = remaining.min(by: { cost(current, $0) < cost(current, $1) }) else { break }
        order.append(next)
        remaining.removeAll { $0 == next }
        current = next
      }
      order.append(last)
      var total = 0.0
      var at = 0
      for next in order {
        total += cost(at, next)
        at = next
      }
      if total < bestCost { bestCost = total; best = order }
    }
    return best
  }
}
