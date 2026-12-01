package com.local.routepilot.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.util.concurrent.TimeUnit

class MapsLinkResolver {
  private val client = OkHttpClient.Builder()
    .followRedirects(true)
    .followSslRedirects(true)
    .connectTimeout(10, TimeUnit.SECONDS)
    .readTimeout(10, TimeUnit.SECONDS)
    .build()

  suspend fun resolve(url: String): String = withContext(Dispatchers.IO) {
    val request = Request.Builder()
      .url(url)
      .get()
      .header("User-Agent", "RoutePilot/2.1")
      .build()
    client.newCall(request).execute().use { response -> response.request.url.toString() }
  }
}
