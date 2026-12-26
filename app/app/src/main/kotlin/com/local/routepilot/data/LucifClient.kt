package com.local.routepilot.data

import com.local.routepilot.domain.ScreenshotListParser
import com.local.routepilot.domain.ScreenshotStop
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.Base64
import java.util.concurrent.TimeUnit

@Serializable
data class CloudFields(
  val name: String? = null,
  val address: String? = null,
  val postcode: String? = null,
)

class LucifClient(private val settings: AiSettings) {
  private val client = OkHttpClient.Builder()
    .connectTimeout(15, TimeUnit.SECONDS)
    .readTimeout(60, TimeUnit.SECONDS)
    .build()

  suspend fun extract(jpeg: ByteArray): CloudFields = withContext(Dispatchers.IO) {
    val key = settings.apiKey()
    require(key.isNotBlank()) { "Set an API key in AI settings first" }

    val base64 = Base64.getEncoder().encodeToString(jpeg)
    val body = buildJsonObject {
      put("model", "lucif")
      put("max_tokens", 250)
      put(
        "messages",
        buildJsonArray {
          add(
            buildJsonObject {
              put("role", "user")
              put(
                "content",
                buildJsonArray {
                  add(buildJsonObject { put("type", "text"); put("text", PROMPT) })
                  add(
                    buildJsonObject {
                      put("type", "image_url")
                      put(
                        "image_url",
                        buildJsonObject { put("url", "data:image/jpeg;base64,$base64") },
                      )
                    },
                  )
                },
              )
            },
          )
        },
      )
    }.toString()

    val request = Request.Builder()
      .url(ENDPOINT)
      .addHeader("Authorization", "Bearer $key")
      .addHeader("Content-Type", "application/json")
      .post(body.toRequestBody(JSON_MEDIA))
      .build()

    val raw = client.newCall(request).execute().use { response ->
      val text = response.body?.string().orEmpty()
      if (!response.isSuccessful) error("Service returned ${response.code}: ${text.take(120)}")
      text
    }
    val root = JSON.parseToJsonElement(raw).jsonObject
    val content = root["choices"]?.jsonArray?.firstOrNull()?.jsonObject
      ?.get("message")?.jsonObject?.get("content")?.jsonPrimitive?.content
      ?: error("No content in response")
    parseFields(content)
  }

  suspend fun extractFromShare(rawText: String, latitude: Double?, longitude: Double?): CloudFields =
    withContext(Dispatchers.IO) {
      val key = settings.apiKey()
      require(key.isNotBlank()) { "Set an API key in AI settings first" }
      val locationHint = if (latitude != null && longitude != null) {
        " The share also contained coordinates $latitude, $longitude."
      } else {
        ""
      }
      val prompt = SHARE_PROMPT + locationHint
      val body = buildJsonObject {
        put("model", "lucif")
        put("max_tokens", 250)
        put(
          "messages",
          buildJsonArray {
            add(
              buildJsonObject {
                put("role", "user")
                put("content", prompt + "\n\n" + rawText.take(2000))
              },
            )
          },
        )
      }.toString()
      val request = Request.Builder()
        .url(ENDPOINT)
        .addHeader("Authorization", "Bearer $key")
        .addHeader("Content-Type", "application/json")
        .post(body.toRequestBody(JSON_MEDIA))
        .build()
      val raw = client.newCall(request).execute().use { response ->
        val text = response.body?.string().orEmpty()
        if (!response.isSuccessful) error("Service returned ${response.code}: ${text.take(120)}")
        text
      }
      val root = JSON.parseToJsonElement(raw).jsonObject
      val content = root["choices"]?.jsonArray?.firstOrNull()?.jsonObject
        ?.get("message")?.jsonObject?.get("content")?.jsonPrimitive?.content
        ?: error("No content in response")
      parseFields(content)
    }

  suspend fun extractList(jpeg: ByteArray): List<ScreenshotStop> = withContext(Dispatchers.IO) {
    val key = settings.apiKey()
    require(key.isNotBlank()) { "Set an API key in AI settings first" }
    val base64 = Base64.getEncoder().encodeToString(jpeg)
    val body = buildJsonObject {
      put("model", "lucif")
      put("max_tokens", 2000)
      put(
        "messages",
        buildJsonArray {
          add(
            buildJsonObject {
              put("role", "user")
              put(
                "content",
                buildJsonArray {
                  add(buildJsonObject { put("type", "text"); put("text", LIST_PROMPT) })
                  add(
                    buildJsonObject {
                      put("type", "image_url")
                      put("image_url", buildJsonObject { put("url", "data:image/jpeg;base64,$base64") })
                    },
                  )
                },
              )
            },
          )
        },
      )
    }.toString()
    val request = Request.Builder()
      .url(ENDPOINT)
      .addHeader("Authorization", "Bearer $key")
      .addHeader("Content-Type", "application/json")
      .addHeader("User-Agent", "okhttp/4.12.0")
      .post(body.toRequestBody(JSON_MEDIA))
      .build()
    val raw = client.newCall(request).execute().use { response ->
      val text = response.body?.string().orEmpty()
      if (!response.isSuccessful) error("Service returned ${response.code}: ${text.take(120)}")
      text
    }
    val content = JSON.parseToJsonElement(raw).jsonObject
      .get("choices")?.jsonArray?.firstOrNull()?.jsonObject
      ?.get("message")?.jsonObject?.get("content")?.jsonPrimitive?.content
      ?: error("No content in response")
    ScreenshotListParser.parse(content)
  }

  companion object {
    private const val ENDPOINT = "https://lucif.ai/v1/chat/completions"
    private val JSON_MEDIA = "application/json".toMediaType()
    private val JSON = Json { ignoreUnknownKeys = true }
    private const val PROMPT =
      "Read this parcel label. Return ONLY compact JSON: {\"name\":...,\"address\":...,\"postcode\":...} " +
        "for the RECIPIENT, not the sender. Use null if unknown."
    private const val LIST_PROMPT =
      "Read this courier delivery list screenshot. Return ONLY a compact JSON array, one object per " +
        "delivery stop in reading order: [{\"name\":...,\"address\":...,\"postcode\":...,\"trackingId\":...}]. " +
        "Use null for unknown fields. Do not include sender or warehouse addresses."
    private const val SHARE_PROMPT =
      "Read this shared delivery text and return ONLY compact JSON: " +
        "{\"name\":...,\"address\":...,\"postcode\":...} for the recipient. " +
        "Never return coordinates. Use null if unknown."

    fun parseFields(raw: String): CloudFields {
      val start = raw.indexOf('{')
      val end = raw.lastIndexOf('}')
      require(start >= 0 && end > start) { "No JSON object in response" }
      return JSON.decodeFromString<CloudFields>(raw.substring(start, end + 1))
    }
  }
}
