package com.local.routepilot.domain

import java.util.Calendar

data class EarningsSummary(
  val todayDelivered: Int,
  val todayCommission: Double,
  val todayCod: Double,
  val monthCommission: Double,
  val monthCod: Double,
)

object EarningsCalculator {
  fun summary(stops: List<Stop>, ratePerParcel: Double, nowMillis: Long): EarningsSummary {
    val now = Calendar.getInstance().apply { timeInMillis = nowMillis }
    val today = Calendar.getInstance().apply {
      timeInMillis = nowMillis
      set(Calendar.HOUR_OF_DAY, 0)
      set(Calendar.MINUTE, 0)
      set(Calendar.SECOND, 0)
      set(Calendar.MILLISECOND, 0)
    }.timeInMillis
    val monthStart = Calendar.getInstance().apply {
      timeInMillis = nowMillis
      set(Calendar.DAY_OF_MONTH, 1)
      set(Calendar.HOUR_OF_DAY, 0)
      set(Calendar.MINUTE, 0)
      set(Calendar.SECOND, 0)
      set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    val done = stops.filter { it.status == StopStatus.DONE }
    var todayCount = 0
    var todayComm = 0.0
    var todayCod = 0.0
    var monthComm = 0.0
    var monthCod = 0.0
    done.forEach { stop ->
      val at = stop.completedAt ?: return@forEach
      if (at >= today) {
        todayCount++
        todayComm += ratePerParcel
        todayCod += stop.codAmount
      }
      if (at >= monthStart) {
        monthComm += ratePerParcel
        monthCod += stop.codAmount
      }
    }
    return EarningsSummary(todayCount, todayComm, todayCod, monthComm, monthCod)
  }
}
