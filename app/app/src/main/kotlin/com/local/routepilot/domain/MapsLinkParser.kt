package com.local.routepilot.domain

import java.net.URLDecoder

object MapsLinkParser {
  private val coordinatePair = Regex("^\\s*(-?\\d+(?:\\.\\d+)?)\\s*,\\s*(-?\\d+(?:\\.\\d+)?)\\s*$")
  private val atCoordinates = Regex("@(-?\\d+(?:\\.\\d+)?),(-?\\d+(?:\\.\\d+)?),")
  private val dataCoordinates = Regex("!3d(-?\\d+(?:\\.\\d+)?)!4d(-?\\d+(?:\\.\\d+)?)")

  fun parse(text: String): ShareParseResult {
    val raw = text.trim()
    if (raw.isBlank()) return ShareParseResult.Failed("Nothing was shared", raw)

    if (raw.startsWith("geo:", ignoreCase = true)) return parseGeo(raw)
    if (raw.contains("maps.app.goo.gl/")) {
      return ShareParseResult.NeedsResolution(raw, raw)
    }
    if (raw.startsWith("http://", ignoreCase = true) || raw.startsWith("https://", ignoreCase = true)) {
      return parseHttp(raw)
    }

    val pair = coordinatePair.matchEntire(raw)
    if (pair != null) {
      return ShareParseResult.Ready(
        StopDraft(
          latitude = pair.groupValues[1].toDoubleOrNull(),
          longitude = pair.groupValues[2].toDoubleOrNull(),
          source = StopSource.SHARE,
          rawText = raw,
        ),
      )
    }
    if (Regex("^[A-Z]{2,}[A-Z0-9]{8,}$").matches(raw)) {
      return ShareParseResult.Failed("A tracking number alone cannot give us an address", raw)
    }
    return ShareParseResult.Failed("Only Google Maps links or coordinates are supported", raw)
  }

  private fun parseGeo(raw: String): ShareParseResult {
    val body = raw.substringAfter(":")
    val beforeQuery = body.substringBefore("?")
    val query = if (body.contains('?')) body.substringAfter("?") else ""
    val params = queryParams(query)
    val label = decode(params["q"] ?: "")
    val parts = beforeQuery.split(",")

    if (parts.size >= 2) {
      val lat = parts[0].toDoubleOrNull()
      val lon = parts[1].toDoubleOrNull()
      if (lat != null && lon != null && (lat != 0.0 || lon != 0.0)) {
        return ShareParseResult.Ready(
          StopDraft(latitude = lat, longitude = lon, label = label, address = label, source = StopSource.GEO, rawText = raw),
        )
      }
    }
    if (label.isNotBlank()) {
      return ShareParseResult.Ready(
        StopDraft(address = label, label = label, source = StopSource.GEO, rawText = raw),
      )
    }
    return ShareParseResult.Failed("This geo link has no readable location", raw)
  }

  private fun parseHttp(raw: String): ShareParseResult {
    val host = runCatching { java.net.URL(raw).host.lowercase() }.getOrElse {
      return ShareParseResult.Failed("That link could not be read", raw)
    }
    val mapsHost = host == "www.google.com" || host == "google.com" || host == "maps.google.com" || host == "maps.app.goo.gl"
    if (!mapsHost || !host.contains("google")) {
      return ShareParseResult.Failed("Only Google Maps links are supported", raw)
    }

    val beforeQuery = raw.substringBefore("?")
    val params = queryParams(raw.substringAfter("?", ""))
    val destination = decode(params["destination"] ?: params["q"] ?: "")
    val pair = coordinatePair.matchEntire(destination)
    val extracted = atCoordinates.find(beforeQuery) ?: dataCoordinates.find(beforeQuery)

    val lat: Double?
    val lon: Double?
    if (pair != null) {
      lat = pair.groupValues[1].toDoubleOrNull()
      lon = pair.groupValues[2].toDoubleOrNull()
    } else if (extracted != null) {
      lat = extracted.groupValues[1].toDoubleOrNull()
      lon = extracted.groupValues[2].toDoubleOrNull()
    } else {
      lat = null
      lon = null
    }

    val pathLabel = beforeQuery.substringAfter("/place/", "").substringBefore("/").replace('+', ' ')
    val label = decode(pathLabel).let { if (it.isBlank()) destination else it }
    val address = if (pair == null && extracted == null) destination else label

    if (lat == null || lon == null) {
      if (address.isBlank()) return ShareParseResult.Failed("That Maps link has no readable destination", raw)
      return ShareParseResult.Ready(
        StopDraft(address = address, label = label, source = StopSource.SHARE, rawText = raw),
      )
    }
    return ShareParseResult.Ready(
      StopDraft(latitude = lat, longitude = lon, label = label, address = address, source = StopSource.SHARE, rawText = raw),
    )
  }

  private fun queryParams(query: String): Map<String, String> {
    if (query.isBlank()) return emptyMap()
    return query.split('&').mapNotNull { part ->
      val index = part.indexOf('=')
      if (index <= 0) null else part.substring(0, index) to part.substring(index + 1)
    }.toMap()
  }

  private fun decode(value: String): String =
    runCatching { URLDecoder.decode(value, "UTF-8") }.getOrElse { value }.trim()
}
