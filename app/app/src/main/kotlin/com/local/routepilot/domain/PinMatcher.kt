package com.local.routepilot.domain

import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

object PinMatcher {
  const val DEFAULT_MAX_METERS: Double = 400.0

  fun distanceMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
    val earthRadius = 6_371_000.0
    val dLat = Math.toRadians(lat2 - lat1)
    val dLon = Math.toRadians(lon2 - lon1)
    val a = sin(dLat / 2).pow(2) +
      cos(Math.toRadians(lat1)) * cos(Math.toRadians(lat2)) * sin(dLon / 2).pow(2)
    return earthRadius * 2 * atan2(sqrt(a), sqrt(1 - a))
  }

  fun nearestStop(
    stops: List<Stop>,
    latitude: Double,
    longitude: Double,
    maxMeters: Double = DEFAULT_MAX_METERS,
  ): Stop? {
    val located = stops.filter { it.latitude != null && it.longitude != null }
    if (located.isEmpty()) return null
    return located.minByOrNull { stop ->
      distanceMeters(latitude, longitude, stop.latitude!!, stop.longitude!!)
    }?.takeIf { stop ->
      distanceMeters(latitude, longitude, stop.latitude!!, stop.longitude!!) <= maxMeters
    }
  }
}
