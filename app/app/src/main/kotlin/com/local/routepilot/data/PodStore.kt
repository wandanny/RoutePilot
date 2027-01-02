package com.local.routepilot.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileOutputStream

object PodStore {
  fun captureUri(context: Context, stopId: Long): Uri {
    val dir = File(context.filesDir, "pod").apply { mkdirs() }
    val file = File(dir, "capture-$stopId-${System.currentTimeMillis()}.jpg")
    return FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
  }

  fun save(context: Context, source: Uri, stopId: Long): String? {
    val bitmap = runCatching {
      context.contentResolver.openInputStream(source)?.use { BitmapFactory.decodeStream(it) }
    }.getOrNull() ?: return null
    return save(context, bitmap, stopId)
  }

  fun save(context: Context, bitmap: Bitmap, stopId: Long): String? {
    val dir = File(context.filesDir, "pod").apply { mkdirs() }
    val file = File(dir, "$stopId.jpg")
    val maxSide = 1280
    val scale = minOf(1f, maxSide.toFloat() / maxOf(bitmap.width, bitmap.height).coerceAtLeast(1))
    val sized = if (scale < 1f) {
      Bitmap.createScaledBitmap(
        bitmap,
        (bitmap.width * scale).toInt().coerceAtLeast(1),
        (bitmap.height * scale).toInt().coerceAtLeast(1),
        true,
      )
    } else {
      bitmap
    }
    return runCatching {
      FileOutputStream(file).use { out ->
        sized.compress(Bitmap.CompressFormat.JPEG, 70, out)
      }
      file.absolutePath
    }.getOrNull()
  }

  fun load(path: String): Bitmap? =
    path.takeIf { it.isNotBlank() }?.let { runCatching { BitmapFactory.decodeFile(it) }.getOrNull() }

  fun deleteTempCaptures(context: Context, stopId: Long) {
    val dir = File(context.filesDir, "pod")
    dir.listFiles { file -> file.name.startsWith("capture-$stopId-") }?.forEach { it.delete() }
  }
}
