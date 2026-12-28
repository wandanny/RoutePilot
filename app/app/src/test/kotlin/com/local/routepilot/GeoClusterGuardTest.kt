package com.local.routepilot

import com.local.routepilot.domain.GeoClusterGuard
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class GeoClusterGuardTest {
  @Test
  fun flagsStopsFarFromTaipingCluster() {
    val points = mapOf(
      1L to (4.8352 to 100.7312),
      2L to (4.8192 to 100.7417),
      3L to (4.8101 to 100.7436),
      4L to (4.8343 to 100.7512),
      5L to (2.8788 to 101.4954), // Jenjarom
      6L to (2.4961 to 102.4769), // Tampin
    )
    val outliers = GeoClusterGuard.outlierIds(points)
    assertEquals(setOf(5L, 6L), outliers)
  }

  @Test
  fun doesNotApplyWithFewerThanThreeStops() {
    val points = mapOf(1L to (4.8352 to 100.7312), 2L to (2.8788 to 101.4954))
    assertTrue(GeoClusterGuard.outlierIds(points).isEmpty())
  }
}
