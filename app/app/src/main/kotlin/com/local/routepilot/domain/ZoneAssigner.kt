package com.local.routepilot.domain

object ZoneAssigner {
  private val areaKeywords = Regex("(?i)\\b(?:taman|kampung|kg\\.?|perumahan|bandar|desa|papan)\\s+([a-z0-9/]+(?:\\s+[a-z0-9/]+)?)")

  fun areaName(address: String): String {
    val match = areaKeywords.find(address) ?: return ""
    val raw = match.groupValues[1].lowercase()
    return raw.split(' ').take(3).joinToString(" ")
  }

  fun assign(stops: List<Stop>): Map<Long, String> {
    val letters = ('A'..'Z').toList()
    val known = LinkedHashMap<String, String>()
    stops.forEach { stop ->
      if (stop.zone.isNotBlank()) {
        known.putIfAbsent(areaName(stop.address).ifBlank { stop.zone }, stop.zone.trim().uppercase())
      }
      val area = areaName(stop.address)
      if (area.isNotEmpty()) known.putIfAbsent(area, letters[known.size % letters.size].toString())
    }
    return stops.associate { stop ->
      val area = areaName(stop.address)
      stop.id to (stop.zone.trim().uppercase().ifBlank { known[area].orEmpty() })
    }
  }

  fun letterForZone(index: Int): String {
    val letters = ('A'..'Z').toList()
    return letters[index % letters.size].toString()
  }
}
