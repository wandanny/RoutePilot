package com.local.routepilot

import com.local.routepilot.domain.MapsLinkParser
import com.local.routepilot.domain.ShareParseResult
import com.local.routepilot.domain.StopSource
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MapsLinkParserTest {
  @Test
  fun parsesGeoLinkWithCoordinates() {
    val result = MapsLinkParser.parse("geo:3.5012,101.7623?q=12%20Jalan%20Kota")
    assertTrue(result is ShareParseResult.Ready)
    val draft = (result as ShareParseResult.Ready).draft
    assertEquals(3.5012, draft.latitude ?: 0.0, 0.0001)
    assertEquals(101.7623, draft.longitude ?: 0.0, 0.0001)
    assertEquals("12 Jalan Kota", draft.label)
    assertEquals(StopSource.GEO, draft.source)
  }

  @Test
  fun parsesGeoLinkWithAddressOnly() {
    val result = MapsLinkParser.parse("geo:0,0?q=No%204%20Jalan%20Taman")
    assertTrue(result is ShareParseResult.Ready)
    val draft = (result as ShareParseResult.Ready).draft
    assertEquals(null, draft.latitude)
    assertEquals("No 4 Jalan Taman", draft.address)
  }

  @Test
  fun parsesDirectionsDestinationCoordinates() {
    val url = "https://www.google.com/maps/dir/?api=1&origin=3.50,101.70&destination=3.51%2C101.77&travelmode=driving"
    val result = MapsLinkParser.parse(url)
    assertTrue(result is ShareParseResult.Ready)
    val draft = (result as ShareParseResult.Ready).draft
    assertEquals(3.51, draft.latitude ?: 0.0, 0.0001)
    assertEquals(101.77, draft.longitude ?: 0.0, 0.0001)
    assertEquals(StopSource.SHARE, draft.source)
  }

  @Test
  fun parsesDirectionsDestinationAddress() {
    val url = "https://www.google.com/maps/dir/?api=1&destination=No%2012%20Jalan%20Kota"
    val result = MapsLinkParser.parse(url)
    assertTrue(result is ShareParseResult.Ready)
    assertEquals("No 12 Jalan Kota", (result as ShareParseResult.Ready).draft.address)
  }

  @Test
  fun flagsShortLinkForResolution() {
    val result = MapsLinkParser.parse("https://maps.app.goo.gl/AbCdEf")
    assertTrue(result is ShareParseResult.NeedsResolution)
  }

  @Test
  fun parsesPlainCoordinatePair() {
    val result = MapsLinkParser.parse("3.5012, 101.7623")
    assertTrue(result is ShareParseResult.Ready)
    val draft = (result as ShareParseResult.Ready).draft
    assertEquals(3.5012, draft.latitude ?: 0.0, 0.0001)
    assertEquals(101.7623, draft.longitude ?: 0.0, 0.0001)
  }

  @Test
  fun rejectsTrackingNumberAlone() {
    val result = MapsLinkParser.parse("SPMYX065668704488")
    assertTrue(result is ShareParseResult.Failed)
    assertTrue((result as ShareParseResult.Failed).reason.contains("tracking"))
  }

  @Test
  fun rejectsArbitraryProse() {
    val result = MapsLinkParser.parse("deliver to the shop behind the market")
    assertTrue(result is ShareParseResult.Failed)
  }
}
