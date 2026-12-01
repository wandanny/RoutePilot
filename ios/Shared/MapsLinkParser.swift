import Foundation

// Pure Swift: compiled into both the host app and the share extension.
// Mirrors app/app/src/main/kotlin/com/local/routepilot/domain/MapsLinkParser.kt.

struct StopDraft: Sendable {
  var address: String = ""
  var label: String = ""
  var latitude: Double?
  var longitude: Double?
  var trackingId: String = ""
  var source: String = "manual"
  var rawText: String = ""
  var failureReason: String = ""
  // Original goo.gl URL handed back to the host app for an online retry.
  var shortURL: String = ""
}

enum ShareParseResult {
  case ready(StopDraft)
  case needsResolution(url: String, rawText: String)
  case failed(reason: String, rawText: String)
}

enum MapsLinkParser {
  private static let coordinatePair = #"^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$"#
  private static let atCoordinates = #"@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?),"#
  private static let dataCoordinates = #"!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)"#
  private static let trackingNumberOnly = #"^[A-Z]{2,}[A-Z0-9]{8,}$"#

  static func isCoordinateLike(_ text: String) -> Bool {
    return captures(coordinatePair, in: text) != nil
  }

  static func parse(_ text: String) -> ShareParseResult {
    let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !raw.isEmpty else {
      return .failed(reason: "Nothing was shared", rawText: raw)
    }
    if raw.lowercased().hasPrefix("geo:") {
      return parseGeo(raw)
    }
    if raw.contains("maps.app.goo.gl/") {
      return .needsResolution(url: raw, rawText: raw)
    }
    let lower = raw.lowercased()
    if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
      return parseHTTP(raw)
    }
    if let pair = captures(coordinatePair, in: raw),
       let latitude = Double(pair[1]), let longitude = Double(pair[2]) {
      return .ready(StopDraft(
        latitude: latitude,
        longitude: longitude,
        source: "share",
        rawText: raw
      ))
    }
    if matches(trackingNumberOnly, in: raw) {
      return .failed(
        reason: "A tracking number alone cannot give us an address",
        rawText: raw
      )
    }
    return .failed(reason: "Only Google Maps links or coordinates are supported", rawText: raw)
  }

  private static func parseGeo(_ raw: String) -> ShareParseResult {
    let body = String(raw.dropFirst(4))
    let beforeQuery: String
    let query: String
    if let mark = body.firstIndex(of: "?") {
      beforeQuery = String(body[body.startIndex..<mark])
      query = String(body[body.index(after: mark)...])
    } else {
      beforeQuery = body
      query = ""
    }
    let params = queryParams(query)
    let label = decode(params["q"] ?? "")
    let parts = beforeQuery.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
    if parts.count >= 2,
       let latitude = Double(parts[0]), let longitude = Double(parts[1]),
       latitude != 0 || longitude != 0 {
      return .ready(StopDraft(
        address: label,
        label: label,
        latitude: latitude,
        longitude: longitude,
        source: "geo",
        rawText: raw
      ))
    }
    if !label.isEmpty {
      return .ready(StopDraft(
        address: label,
        label: label,
        source: "geo",
        rawText: raw
      ))
    }
    return .failed(reason: "This geo link has no readable location", rawText: raw)
  }

  private static func parseHTTP(_ raw: String) -> ShareParseResult {
    guard let components = URLComponents(string: raw),
          let host = components.host?.lowercased() else {
      return .failed(reason: "That link could not be read", rawText: raw)
    }
    let mapsHosts = ["www.google.com", "google.com", "maps.google.com", "maps.app.goo.gl"]
    guard mapsHosts.contains(host), host.contains("google") else {
      return .failed(reason: "Only Google Maps links are supported", rawText: raw)
    }

    let beforeQuery: String
    let query: String
    if let mark = raw.firstIndex(of: "?") {
      beforeQuery = String(raw[raw.startIndex..<mark])
      query = String(raw[raw.index(after: mark)...])
    } else {
      beforeQuery = raw
      query = ""
    }
    let params = queryParams(query)
    let destination = decode(params["destination"] ?? params["q"] ?? "")
    let pair = captures(coordinatePair, in: destination)
    let at = captures(atCoordinates, in: beforeQuery)
    let data = captures(dataCoordinates, in: beforeQuery)

    var latitude: Double?
    var longitude: Double?
    if let pair {
      latitude = Double(pair[1])
      longitude = Double(pair[2])
    } else if let at {
      latitude = Double(at[1])
      longitude = Double(at[2])
    } else if let data {
      latitude = Double(data[1])
      longitude = Double(data[2])
    }

    var pathLabel = ""
    if let place = beforeQuery.range(of: "/place/") {
      let tail = beforeQuery[place.upperBound...]
      pathLabel = String(tail.prefix { $0 != "/" }).replacingOccurrences(of: "+", with: " ")
    }
    let decodedPathLabel = decode(pathLabel)
    let label = decodedPathLabel.isEmpty ? destination : decodedPathLabel
    let address = (pair == nil && at == nil && data == nil) ? destination : label

    guard let latitude, let longitude else {
      if address.isEmpty {
        return .failed(reason: "That Maps link has no readable destination", rawText: raw)
      }
      return .ready(StopDraft(address: address, label: label, source: "share", rawText: raw))
    }
    return .ready(StopDraft(
      address: address,
      label: label,
      latitude: latitude,
      longitude: longitude,
      source: "share",
      rawText: raw
    ))
  }

  private static func queryParams(_ query: String) -> [String: String] {
    guard !query.isEmpty else { return [:] }
    var result: [String: String] = [:]
    for part in query.split(separator: "&", omittingEmptySubsequences: false) {
      guard let index = part.firstIndex(of: "="), index > part.startIndex else { continue }
      let key = String(part[part.startIndex..<index])
      let value = String(part[part.index(after: index)...])
      result[key] = value
    }
    return result
  }

  private static func decode(_ value: String) -> String {
    let plusAsSpace = value.replacingOccurrences(of: "+", with: " ")
    return (plusAsSpace.removingPercentEncoding ?? plusAsSpace)
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func captures(_ pattern: String, in text: String) -> [String]? {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let range = NSRange(text.startIndex..., in: text)
    guard let match = regex.firstMatch(in: text, range: range) else { return nil }
    var result: [String] = []
    for index in 0..<match.numberOfRanges {
      guard let found = Range(match.range(at: index), in: text) else { return nil }
      result.append(String(text[found]))
    }
    return result
  }

  private static func matches(_ pattern: String, in text: String) -> Bool {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
    let range = NSRange(text.startIndex..., in: text)
    return regex.firstMatch(in: text, range: range) != nil
  }
}

// Handoff uses a custom URL scheme and percent-encoded query items: no App Groups,
// no keychain access groups, so a free Apple ID / AltStore signature is enough.
enum DraftHandoff {
  static let scheme = "routepilot"
  static let host = "draft"

  private enum Key {
    static let address = "address"
    static let label = "label"
    static let latitude = "latitude"
    static let longitude = "longitude"
    static let trackingId = "trackingId"
    static let source = "source"
    static let rawText = "rawText"
    static let failureReason = "failureReason"
    static let shortURL = "shortURL"
  }

  static func capped(_ text: String) -> String {
    return String(text.prefix(1000))
  }

  static func url(from draft: StopDraft) -> URL? {
    var components = URLComponents()
    components.scheme = scheme
    components.host = host
    var items: [URLQueryItem] = [
      URLQueryItem(name: Key.address, value: capped(draft.address)),
      URLQueryItem(name: Key.label, value: capped(draft.label)),
      URLQueryItem(name: Key.trackingId, value: capped(draft.trackingId)),
      URLQueryItem(name: Key.source, value: capped(draft.source)),
      URLQueryItem(name: Key.rawText, value: capped(draft.rawText)),
      URLQueryItem(name: Key.failureReason, value: capped(draft.failureReason)),
      URLQueryItem(name: Key.shortURL, value: capped(draft.shortURL)),
    ]
    if let latitude = draft.latitude {
      items.append(URLQueryItem(name: Key.latitude, value: String(latitude)))
    }
    if let longitude = draft.longitude {
      items.append(URLQueryItem(name: Key.longitude, value: String(longitude)))
    }
    components.queryItems = items
    return components.url
  }

  static func draft(from url: URL) -> StopDraft? {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          components.scheme?.lowercased() == scheme,
          components.host?.lowercased() == host else { return nil }
    var values: [String: String] = [:]
    for item in components.queryItems ?? [] {
      values[item.name] = item.value ?? ""
    }
    var draft = StopDraft()
    draft.address = values[Key.address] ?? ""
    draft.label = values[Key.label] ?? ""
    draft.trackingId = values[Key.trackingId] ?? ""
    draft.source = values[Key.source] ?? "share"
    draft.rawText = capped(values[Key.rawText] ?? "")
    draft.failureReason = values[Key.failureReason] ?? ""
    draft.shortURL = values[Key.shortURL] ?? ""
    draft.latitude = values[Key.latitude].flatMap { Double($0) }
    draft.longitude = values[Key.longitude].flatMap { Double($0) }
    return draft
  }
}
