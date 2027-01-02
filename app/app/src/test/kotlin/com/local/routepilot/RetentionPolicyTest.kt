package com.local.routepilot

import com.local.routepilot.domain.FailureReason
import com.local.routepilot.domain.RetentionPolicy
import com.local.routepilot.domain.Stop
import com.local.routepilot.domain.StopSource
import com.local.routepilot.domain.StopStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RetentionPolicyTest {
  private val now = 1_800_000_000_000L

  @Test
  fun missingTimestampIsNotExpired() {
    assertFalse(RetentionPolicy.isExpired(null, now))
  }

  @Test
  fun sixDayOldStopIsNotExpired() {
    assertFalse(RetentionPolicy.isExpired(now - 6L * 24L * 60L * 60L * 1000L, now))
  }

  @Test
  fun sevenDayOldStopIsExpired() {
    assertTrue(RetentionPolicy.isExpired(now - RetentionPolicy.WINDOW_MS, now))
  }

  @Test
  fun eightDayOldStopIsExpired() {
    assertTrue(RetentionPolicy.isExpired(now - 8L * 24L * 60L * 60L * 1000L, now))
  }

  @Test
  fun scrubKeepsLocationAndIdentity() {
    val stop = Stop(
      id = 7,
      routeId = 3,
      address = "12 Jalan Kota",
      label = "Ah Kow",
      recipient = "Ah Kow",
      phone = "0123456789",
      notes = "Leave at gate",
      windowStart = "09:00",
      windowEnd = "10:00",
      latitude = 3.5,
      longitude = 101.7,
      orderIndex = 4,
      status = StopStatus.FAILED,
      failureReason = FailureReason.NOT_HOME,
      failureNote = "No answer",
      retryAt = "08:00",
      trackingId = "SPMYX065668704488",
      source = StopSource.SCAN,
      rawText = "raw label text",
      archivedAt = now,
      podPath = "/data/user/0/com.local.routepilot/files/pod/7.jpg",
    )
    val scrubbed = RetentionPolicy.scrub(stop)
    assertEquals("12 Jalan Kota", scrubbed.address)
    assertEquals(3.5, scrubbed.latitude ?: 0.0, 0.0001)
    assertEquals(101.7, scrubbed.longitude ?: 0.0, 0.0001)
    assertEquals("SPMYX065668704488", scrubbed.trackingId)
    assertEquals(StopStatus.FAILED, scrubbed.status)
    assertEquals(FailureReason.NOT_HOME, scrubbed.failureReason)
    assertEquals(4, scrubbed.orderIndex)
    assertEquals(now, scrubbed.archivedAt)
    assertEquals("", scrubbed.recipient)
    assertEquals("", scrubbed.label)
    assertEquals("", scrubbed.phone)
    assertEquals("", scrubbed.notes)
    assertEquals("", scrubbed.rawText)
    assertEquals("", scrubbed.windowStart)
    assertEquals("", scrubbed.windowEnd)
    assertEquals("", scrubbed.podPath)
  }
}
