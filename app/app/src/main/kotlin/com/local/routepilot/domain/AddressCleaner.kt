package com.local.routepilot.domain

object AddressCleaner {
  private val awb = Regex("(?i)\\b(?:SPXMY|MY)[A-Z0-9]{8,}\\b")
  private val sectionHeaders = Regex("(?i)\\b(?:buyer|seller|order|recipient)\\s+details\\s*(?:\\([^)]*\\))?")
  private val malayHeaders = Regex("(?i)\\b(?:penerima|pengirim)\\b")
  private val labelledPostcode = Regex("(?i)\\bpostc(?:ode|ade|od)\\s*[:.]?\\s*\\d{5}\\b")
  private val strayMarkers = Regex("(?i)(?<!\\w)(?:M\\s*-\\s*M|COD|NSS)(?!\\w)")
  private val fiveDigits = Regex("\\b\\d{5}\\b")
  private val lotContext = Regex("(?i)(?:lot|plot|no\\.?|jln|jalan)\\s*\\D{0,3}$")

  fun clean(address: String, recipientPostcode: String): String {
    var text = address
    text = awb.replace(text, "")
    text = sectionHeaders.replace(text, "")
    text = malayHeaders.replace(text, "")
    text = labelledPostcode.replace(text, "")
    text = strayMarkers.replace(text, "")
    text = fiveDigits.replace(text) { match ->
      if (match.value == recipientPostcode) {
        match.value
      } else {
        val before = text.substring(0, match.range.first).takeLast(16)
        if (lotContext.containsMatchIn(before)) match.value else ""
      }
    }
    repeat(3) { text = text.replace(Regex(",\\s*,"), ",") }
    text = text.replace(Regex("\\s{2,}"), " ")
    return text.trim().trim(',', ' ')
  }
}
