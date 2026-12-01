package com.local.routepilot.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.OkHttpClient
import okhttp3.Request
import java.util.concurrent.TimeUnit

class ReverseGeocoder(private val repository: RouteRepository) {
  private val client = OkHttpClient.Builder()
    .connectTimeout(10, TimeUnit.SECONDS)
    .readTimeout(15, TimeUnit.SECONDS)
    .build()

  suspend fun label(latitude: Double, longitude: Double): String = withContext(Dispatchers.IO) {
    val key = "reverse:${latitude},${longitude}"
    val cached = repository.cachedLabel(key)
    if (cached != null && cached.startsWith(PREFIX)) {
      return@withContext cached.removePrefix(PREFIX)
    }

    val url = "https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=18&addressdetails=0" +
      "&lat=$latitude&lon=$longitude"
    val request = Request.Builder()
      .url(url)
      .header("User-Agent", "RoutePilot/2.1 (offline-first courier helper)")
      .get()
      .build()
    val raw = client.newCall(request).execute().use { response ->
      if (!response.isSuccessful) return@withContext ""
      response.body?.string().orEmpty()
    }
    val label = runCatching {
      JSON.parseToJsonElement(raw).jsonObject["display_name"]?.jsonPrimitive?.content.orEmpty()
    }.getOrDefault("")

    if (label.isNotBlank()) repository.saveCache(key, latitude, longitude, "$PREFIX$label")
    label
  }

  companion object {
    private const val PREFIX = "nominatim-reverse|"
    private val JSON = Json { ignoreUnknownKeys = true }
  }
}
