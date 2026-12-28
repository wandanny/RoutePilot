package com.local.routepilot.domain

object RouteOrderingPolicy {
  private const val DWELL_MINUTES = 2.0
  private const val LATE_PENALTY_PER_MINUTE = 3.0
  private const val LATE_BASE_PENALTY = 120.0
  private const val EARLY_WAIT_PENALTY_PER_MINUTE = 0.3
  private const val PRIORITY_BONUS = 10.0

  fun minuteOfDay(value: String): Int? {
    val parts = value.trim().split(":")
    if (parts.size != 2) return null
    val hour = parts[0].toIntOrNull() ?: return null
    val minute = parts[1].toIntOrNull() ?: return null
    if (hour !in 0..23 || minute !in 0..59) return null
    return hour * 60 + minute
  }

  fun reorderedIndicesWithWindows(
    matrix: List<List<Double>>,
    stops: List<Stop>,
    locked: Boolean,
    startMinute: Int,
  ): List<Int>? {
    if (locked || stops.isEmpty()) return null
    val count = stops.size
    fun travelMinutes(from: Int, to: Int): Double {
      val raw = matrix.getOrNull(from)?.getOrNull(to) ?: return 600.0
      return (raw / 60.0).coerceIn(0.0, 600.0)
    }
    fun penalty(arrival: Int, stop: Stop): Double {
      val start = minuteOfDay(stop.windowStart) ?: return 0.0
      val end = minuteOfDay(stop.windowEnd) ?: (start + 60)
      return when {
        arrival < start -> (start - arrival) * EARLY_WAIT_PENALTY_PER_MINUTE
        arrival > end -> LATE_BASE_PENALTY + (arrival - end) * LATE_PENALTY_PER_MINUTE
        else -> 0.0
      }
    }

    var best: List<Int> = emptyList()
    var bestCost = Double.MAX_VALUE
    for (last in 1..count) {
      val remaining = (1..count).filter { it != last }.toMutableList()
      val order = mutableListOf<Int>()
      var at = 0
      var clock = startMinute.toDouble()
      var cost = 0.0
      while (remaining.isNotEmpty()) {
        val next = remaining.minByOrNull { candidate ->
          val leg = travelMinutes(at, candidate)
          val arrival = (clock + leg).toInt()
          val bonus = (stops[candidate - 1].priority * PRIORITY_BONUS).coerceAtMost(60.0)
          leg + penalty(arrival, stops[candidate - 1]) - bonus
        } ?: break
        val leg = travelMinutes(at, next)
        val bonus = (stops[next - 1].priority * PRIORITY_BONUS).coerceAtMost(60.0)
        cost += leg + penalty((clock + leg).toInt(), stops[next - 1]) - bonus
        clock += leg + DWELL_MINUTES
        order.add(next)
        remaining.remove(next)
        at = next
      }
      val lastLeg = travelMinutes(at, last)
      cost += lastLeg + penalty((clock + lastLeg).toInt(), stops[last - 1])
      order.add(last)
      if (cost < bestCost) {
        bestCost = cost
        best = order
      }
    }
    return best
  }

  fun reorderedIndices(matrix: List<List<Double>>, stopCount: Int, locked: Boolean): List<Int>? {
    if (locked || stopCount <= 0) return null

    fun cost(from: Int, to: Int): Double {
      if (from !in matrix.indices || to !in matrix[from].indices) return Double.MAX_VALUE / 4
      return matrix[from][to]
    }

    var best: List<Int> = emptyList()
    var bestCost = Double.MAX_VALUE
    for (last in 1..stopCount) {
      val remaining = (1..stopCount).filter { it != last }.toMutableList()
      val order = mutableListOf<Int>()
      var current = 0
      while (remaining.isNotEmpty()) {
        val next = remaining.minByOrNull { cost(current, it) } ?: break
        order.add(next)
        remaining.remove(next)
        current = next
      }
      order.add(last)

      var total = 0.0
      var at = 0
      for (next in order) {
        total += cost(at, next)
        at = next
      }
      if (total < bestCost) {
        bestCost = total
        best = order
      }
    }
    return best
  }
}
