package com.local.routepilot

import com.local.routepilot.domain.RouteOrderingPolicy
import com.local.routepilot.domain.Stop
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RouteOrderingPolicyWindowTest {
  private fun stop(id: Long, start: String = "", end: String = "", priority: Int = 0) = Stop(
    id = id, routeId = 1, address = "Stop $id", windowStart = start, windowEnd = end, priority = priority,
  )

  @Test
  fun prioritisesHigherPriorityStopWithEqualTravel() {
    val matrix = listOf(
      listOf(0.0, 600.0, 600.0),
      listOf(600.0, 0.0, 600.0),
      listOf(600.0, 600.0, 0.0),
    )
    val stops = listOf(stop(1, priority = 3), stop(2, priority = 0))
    val order = RouteOrderingPolicy.reorderedIndicesWithWindows(matrix, stops, locked = false, startMinute = 9 * 60)
    assertTrue(order != null && order.isNotEmpty())
    assertTrue(order!!.indexOf(1) < order.indexOf(2))
  }

  @Test
  fun visitsSoonClosingWindowBeforeLaterWindow() {
    val matrix = listOf(
      listOf(0.0, 600.0, 600.0),
      listOf(600.0, 0.0, 600.0),
      listOf(600.0, 600.0, 0.0),
    )
    // At 09:00 with 10-minute legs, stop 1 closes at 09:05 while stop 2 opens at 09:30.
    val stops = listOf(stop(1, "09:00", "09:05"), stop(2, "09:30", "09:40"))
    val order = RouteOrderingPolicy.reorderedIndicesWithWindows(matrix, stops, locked = false, startMinute = 9 * 60)
    assertTrue(order != null && order.isNotEmpty())
    assertTrue(order!!.indexOf(1) < order.indexOf(2))
  }

  @Test
  fun respectsLockAndEmptyStops() {
    assertNull(RouteOrderingPolicy.reorderedIndicesWithWindows(emptyList(), emptyList(), locked = false, startMinute = 0))
    assertNull(RouteOrderingPolicy.reorderedIndicesWithWindows(emptyList(), listOf(stop(1)), locked = true, startMinute = 0))
  }

  @Test
  fun parsesMinutesOfDay() {
    assertEquals(9 * 60 + 5, RouteOrderingPolicy.minuteOfDay("09:05"))
    assertNull(RouteOrderingPolicy.minuteOfDay("bad"))
  }
}
