package com.local.routepilot

import com.local.routepilot.domain.ScreenshotListParser
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ScreenshotListParserTest {
  @Test
  fun parsesJsonArray() {
    val raw = "Here you go: [{\"name\":\"Jack Lim\",\"address\":\"Plot 92, Tupai\",\"postcode\":\"34000\",\"trackingId\":\"SPXMY06453868501C\"}]"
    val rows = ScreenshotListParser.parse(raw)
    assertEquals(1, rows.size)
    assertEquals("Jack Lim", rows[0].name)
    assertEquals("34000", rows[0].postcode)
    assertEquals("SPXMY06453868501C", rows[0].trackingId)
  }

  @Test
  fun parsesWrappedObject() {
    val raw = "{\"stops\":[{\"name\":\"Margaret\",\"address\":\"225 Jalan 8\",\"postcode\":34000}]}"
    val rows = ScreenshotListParser.parse(raw)
    assertEquals(1, rows.size)
    assertEquals("Margaret", rows[0].name)
    assertEquals("34000", rows[0].postcode)
  }

  @Test
  fun ignoresRowsWithoutNameOrAddress() {
    val rows = ScreenshotListParser.parse("[{\"name\":null,\"address\":null},{\"name\":\"A\",\"address\":\"B\"}]")
    assertEquals(1, rows.size)
  }

  @Test
  fun recognisesValidAwbs() {
    org.junit.Assert.assertTrue(ScreenshotListParser.isValidAwb("SPXMY06702991163C"))
    org.junit.Assert.assertTrue(ScreenshotListParser.isValidAwb("MY06836155404C"))
    org.junit.Assert.assertFalse(ScreenshotListParser.isValidAwb(""))
    org.junit.Assert.assertFalse(ScreenshotListParser.isValidAwb("Taman Assam Maju"))
  }

  @Test
  fun returnsEmptyOnPlainText() {
    assertTrue(ScreenshotListParser.parse("I could not read that screenshot").isEmpty())
  }
}
