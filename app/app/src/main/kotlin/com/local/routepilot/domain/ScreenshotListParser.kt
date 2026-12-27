package com.local.routepilot.domain

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive

@Serializable
data class ScreenshotStop(
  val name: String = "",
  val address: String = "",
  val postcode: String = "",
  val trackingId: String = "",
)

object ScreenshotListParser {
  private val json = Json { ignoreUnknownKeys = true; isLenient = true }
  private val awbPattern = Regex("(?i)\\b(?:SPXMY|MY)[A-Z0-9]{8,}\\b")

  fun isValidAwb(value: String): Boolean = awbPattern.containsMatchIn(value)

  fun parse(raw: String): List<ScreenshotStop> {
    val start = raw.indexOf('[')
    val end = raw.lastIndexOf(']')
    val slice = if (start >= 0 && end > start) {
      raw.substring(start, end + 1)
    } else {
      val objectStart = raw.indexOf('{')
      val objectEnd = raw.lastIndexOf('}')
      if (objectStart < 0 || objectEnd <= objectStart) return emptyList()
      val wrapper = runCatching {
        json.parseToJsonElement(raw.substring(objectStart, objectEnd + 1)).toString()
      }.getOrNull() ?: return emptyList()
      val arrayStart = wrapper.indexOf('[')
      val arrayEnd = wrapper.lastIndexOf(']')
      if (arrayStart < 0 || arrayEnd <= arrayStart) return emptyList()
      wrapper.substring(arrayStart, arrayEnd + 1)
    }
    val array = runCatching { json.parseToJsonElement(slice).jsonArray }.getOrNull() ?: return emptyList()
    return array.mapNotNull { element ->
      val obj = element as? JsonObject ?: return@mapNotNull null
      fun field(key: String): String {
        val value = runCatching { obj[key]?.jsonPrimitive?.content }.getOrNull().orEmpty().trim()
        return if (value.equals("null", ignoreCase = true)) "" else value
      }
      ScreenshotStop(
        name = field("name"),
        address = field("address"),
        postcode = field("postcode"),
        trackingId = field("trackingId"),
      )
    }.filter { it.name.isNotBlank() || it.address.isNotBlank() }
  }
}
