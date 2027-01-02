package com.local.routepilot.domain

object RetentionPolicy {
  const val WINDOW_MS: Long = 7L * 24L * 60L * 60L * 1000L

  fun isExpired(archivedAt: Long?, nowMillis: Long): Boolean =
    archivedAt != null && nowMillis - archivedAt >= WINDOW_MS

  fun scrub(stop: Stop): Stop = stop.copy(
    recipient = "",
    label = "",
    phone = "",
    notes = "",
    failureNote = "",
    retryAt = "",
    windowStart = "",
    windowEnd = "",
    rawText = "",
    podPath = "",
  )
}
