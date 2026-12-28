package com.local.routepilot.domain

object GeoClusterGuard {
  const val MAX_CLUSTER_DISTANCE_M: Double = 50_000.0

  fun outlierIds(points: Map<Long, Pair<Double, Double>>, maxDistanceM: Double = MAX_CLUSTER_DISTANCE_M): Set<Long> {
    if (points.size < 3) return emptySet()
    val latitudes = points.values.map { it.first }.sorted()
    val longitudes = points.values.map { it.second }.sorted()
    val mid = latitudes.size / 2
    val centre = latitudes[mid] to longitudes[mid]
    return points.filter { (_, point) -> distanceMeters(centre, point) > maxDistanceM }.keys
  }

  fun distanceMeters(a: Pair<Double, Double>, b: Pair<Double, Double>): Double {
    val lat1 = Math.toRadians(a.first)
    val lat2 = Math.toRadians(b.first)
    val dLat = lat2 - lat1
    val dLon = Math.toRadians(b.second - a.second)
    val h = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLon / 2) * Math.sin(dLon / 2)
    return 12_742_000.0 * Math.asin(Math.min(1.0, Math.sqrt(h)))
  }
}
