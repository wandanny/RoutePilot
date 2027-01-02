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
    val repository = RouteRepository(applicationContext)
    repository.expiredPodPaths(System.currentTimeMillis()).forEach { path ->
      runCatching { java.io.File(path).delete() }
    }
    repository.purgeExpiredPII()
    Result.success()
  } catch (_: Exception) {
    Result.failure()
  }
}
