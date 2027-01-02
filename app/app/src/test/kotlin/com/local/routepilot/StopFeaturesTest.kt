package com.local.routepilot

import com.local.routepilot.domain.EarningsCalculator
import com.local.routepilot.domain.PinMatcher
import com.local.routepilot.domain.Stop
import com.local.routepilot.domain.StopStatus
import com.local.routepilot.domain.ZoneAssigner
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.Calendar

class StopFeaturesTest {
  private fun stop(
    id: Long,
    address: String = "",
    lat: Double? = null,
    lon: Double? = null,
    status: StopStatus = StopStatus.PENDING,
    codAmount: Double = 0.0,
    completedAt: Long? = null,
    zone: String = "",
  ) = Stop(id = id, routeId = 1, address = address, latitude = lat, longitude = lon, status = status,
    codAmount = codAmount, completedAt = completedAt, zone = zone)

  @Test
  fun zoneAssignerGroupsByNeighbourhoodAndKeepsManualOverrides() {
    val stops = listOf(
      stop(1, "No 12, Jalan Kota, Taman Chin Hua, 34000 Taiping"),
      stop(2, "No 8, Jalan Ayer, Taman Chin Hua, 34000 Taiping"),
      stop(3, "No 3, Kampung Jelutong, 34000 Taiping"),
      stop(4, "No 5, Taman Bukit Indah, 34000 Taiping", zone = "Q"),
    )
    val zones = ZoneAssigner.assign(stops)
    assertEquals("A", zones[1])
    assertEquals("A", zones[2])
    assertEquals("B", zones[3])
    assertEquals("Q", zones[4])
  }

  @Test
  fun earningsIncludeTodayAndMonthCommissionPlusCod() {
    val now = Calendar.getInstance().apply {
      set(2027, Calendar.JANUARY, 3, 14, 0, 0)
      set(Calendar.MILLISECOND, 0)
    }.timeInMillis
    val yesterday = now - 24 * 60 * 60 * 1000L
    val stops = listOf(
      stop(1, status = StopStatus.DONE, codAmount = 45.5, completedAt = now - 60_000),
      stop(2, status = StopStatus.DONE, codAmount = 12.0, completedAt = now - 120_000),
      stop(3, status = StopStatus.DONE, codAmount = 99.0, completedAt = yesterday),
      stop(4, status = StopStatus.PENDING, codAmount = 20.0),
    )
    val summary = EarningsCalculator.summary(stops, 2.5, now)
    assertEquals(2, summary.todayDelivered)
    assertEquals(5.0, summary.todayCommission, 0.001)
    assertEquals(57.5, summary.todayCod, 0.001)
    assertEquals(7.5, summary.monthCommission, 0.001)
    assertEquals(156.5, summary.monthCod, 0.001)
  }

  @Test
  fun pinMatcherFindsNearbyStopOnlyWithinRadius() {
    val stops = listOf(
      stop(1, lat = 4.85, lon = 100.74),
      stop(2, lat = 3.50, lon = 101.76),
    )
    val near = PinMatcher.nearestStop(stops, 4.8508, 100.7408)
    assertEquals(1L, near?.id)
    assertEquals(0.0, PinMatcher.distanceMeters(4.85, 100.74, 4.85, 100.74), 0.001)
    assertNull(PinMatcher.nearestStop(stops, 4.9, 100.8))
  }
}
