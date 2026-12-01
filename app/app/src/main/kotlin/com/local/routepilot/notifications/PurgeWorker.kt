package com.local.routepilot.notifications

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.local.routepilot.data.RouteRepository

class PurgeWorker(
  context: Context,
  params: WorkerParameters,
) : CoroutineWorker(context, params) {
  override suspend fun doWork(): Result = try {
    RouteRepository(applicationContext).purgeExpiredPII()
    Result.success()
  } catch (_: Exception) {
    Result.failure()
  }
}
