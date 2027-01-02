package com.local.routepilot.ui.scan

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Rect
import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.local.routepilot.data.AiSettings
import com.local.routepilot.data.CloudFields
import com.local.routepilot.data.ImagePreparer
import com.local.routepilot.data.LabelParser
import com.local.routepilot.data.LucifClient
import com.local.routepilot.data.RouteRepository
import com.local.routepilot.domain.AddressCleaner
import com.local.routepilot.domain.AddResult
import com.local.routepilot.domain.RouteEngine
import com.local.routepilot.domain.ScanReadingOrder
import com.local.routepilot.domain.ScreenshotListParser
import com.local.routepilot.domain.ScreenshotStop
import com.local.routepilot.domain.Stop
import com.local.routepilot.domain.StopSource
import com.local.routepilot.domain.StopStatus
import com.local.routepilot.domain.ZoneAssigner
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

enum class ScanPhase { CAMERA, CONFIRM, DUPLICATE, ERROR, SCREENSHOT_REVIEW }

data class BagMatch(
  val stop: Stop,
  val sequence: Int,
  val zone: String,
)

data class ScanUiState(
  val bagMode: Boolean = false,
  val bagMatch: BagMatch? = null,
  val bagMessage: String = "",
  val phase: ScanPhase = ScanPhase.CAMERA,
  val name: String = "",
  val address: String = "",
  val postcode: String = "",
  val phone: String = "",
  val trackingId: String = "",
  val rawText: String = "",
  val warnings: List<String> = emptyList(),
  val duplicate: Stop? = null,
  val sessionCount: Int = 0,
  val message: String? = null,
  val busy: Boolean = false,
  val progress: String = "",
  val cloudBusy: Boolean = false,
  val cloudCount: Int = 0,
  val showConsent: Boolean = false,
  val openSettings: Boolean = false,
  val keyConfigured: Boolean = false,
)

private data class OcrOutcome(
  val parsed: LabelParser.Result,
  val trackingId: String,
  val duplicate: Stop?,
  val bounds: Rect?,
)

class ScanViewModel(
  private val repository: RouteRepository,
  private val settings: AiSettings,
  private val cloud: LucifClient,
) : ViewModel() {
  private val _uiState = MutableStateFlow(ScanUiState(keyConfigured = settings.apiKey().isNotBlank()))
  val uiState = _uiState.asStateFlow()

  private val _sourceLabel = MutableStateFlow("")
  val sourceLabel: StateFlow<String> = _sourceLabel.asStateFlow()

  private val _screenshotRows = MutableStateFlow<List<ScreenshotStop>>(emptyList())
  val screenshotRows: StateFlow<List<ScreenshotStop>> = _screenshotRows.asStateFlow()

  private var capturedBitmap: Bitmap? = null
  private var textBounds: Rect? = null
  private var batchQueue: List<Uri> = emptyList()
  private var batchContext: Context? = null
  private var batchActive = false
  private var batchFailures = 0

  fun process(bitmap: Bitmap) {
    releasePhoto()
    capturedBitmap = bitmap
    _sourceLabel.value = ""
    val canUseCloud = settings.apiKey().isNotBlank()
    if (canUseCloud && !settings.hasConsent()) {
      _uiState.value = _uiState.value.copy(showConsent = true)
    }
    val cloudFirst = ScanReadingOrder.useCloudFirst(settings.readingMode())
    viewModelScope.launch {
      _uiState.value = _uiState.value.copy(busy = true)
      if (cloudFirst && canUseCloud && settings.hasConsent()) {
        val fields = readCloud(bitmap)
        if (fields != null) {
          applyCloud(fields)
          return@launch
        }
      }
      val result = withContext(Dispatchers.IO) {
        runCatching {
          val image = InputImage.fromBitmap(bitmap, 0)
          val textResult = com.google.android.gms.tasks.Tasks.await(
            TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS).process(image),
          )
          var bounds: Rect? = null
          textResult.textBlocks.forEach { block ->
            block.boundingBox?.let { rect ->
              bounds = if (bounds == null) Rect(rect) else bounds!!.apply { union(rect) }
            }
          }
          val barcodes = com.google.android.gms.tasks.Tasks.await(BarcodeScanning.getClient().process(image))
          val trackingId = barcodes
            .mapNotNull { it.rawValue ?: it.displayValue }
            .map { extractAwb(it) }
            .firstOrNull { it.isNotBlank() }
            .orEmpty()
          OcrOutcome(
            parsed = LabelParser.parse(textResult.text),
            trackingId = trackingId,
            duplicate = enrichDuplicate(trackingId),
            bounds = bounds,
          )
        }
      }
      val usable = result.getOrNull()?.parsed?.let {
        it.name.isNotBlank() || it.address.isNotBlank()
      } == true
      if (!cloudFirst && !usable && canUseCloud && settings.hasConsent()) {
        val fields = readCloud(bitmap)
        if (fields != null) {
          applyCloud(fields)
          return@launch
        }
      }
      textBounds = result.getOrNull()?.bounds
      result.onSuccess { outcome ->
        _sourceLabel.value = "Read on device"
        _uiState.value = ScanUiState(
          phase = if (outcome.duplicate != null) ScanPhase.DUPLICATE else ScanPhase.CONFIRM,
          name = outcome.parsed.name,
          address = outcome.parsed.address,
          postcode = outcome.parsed.postcode,
          phone = outcome.parsed.phone,
          trackingId = outcome.trackingId,
          rawText = outcome.parsed.rawText,
          warnings = outcome.parsed.warnings +
            if (cloudFirst && canUseCloud) listOf("AI unavailable — used on-device OCR") else emptyList(),
          duplicate = outcome.duplicate,
          sessionCount = _uiState.value.sessionCount,
          cloudBusy = false,
          cloudCount = _uiState.value.cloudCount,
          keyConfigured = settings.apiKey().isNotBlank(),
        )
      }.onFailure {
        releasePhoto()
        _uiState.value = ScanUiState(
          phase = ScanPhase.ERROR,
          message = it.message ?: "Could not read the label",
          sessionCount = _uiState.value.sessionCount,
          cloudCount = _uiState.value.cloudCount,
        )
      }
    }
  }

  private fun extractAwb(raw: String): String {
    val match = Regex("(?i)\\b(?:SPXMY|MY)[A-Z0-9]{8,}\\b").find(raw)
    return match?.value ?: raw.trim()
  }

  fun setBagMode(enabled: Boolean) {
    _uiState.value = _uiState.value.copy(
      bagMode = enabled,
      bagMatch = null,
      bagMessage = "",
      phase = ScanPhase.CAMERA,
    )
  }

  private suspend fun enrichDuplicate(trackingId: String): Stop? {
    if (trackingId.isBlank()) return null
    val found = runCatching { repository.findByTrackingId(trackingId) }.getOrNull() ?: return null
    val routeId = repository.activeRoute.first()?.id
    val stops = if (routeId == null) listOf(found) else repository.stopsNow(routeId)
    val zones = ZoneAssigner.assign(stops)
    return found.copy(zone = found.zone.ifBlank { zones[found.id].orEmpty() })
  }

  suspend fun lookupBagBarcode(raw: String): BagMatch? {
    val awb = extractAwb(raw)
    if (awb.isBlank()) {
      _uiState.value = _uiState.value.copy(bagMatch = null, bagMessage = "No barcode found")
      return null
    }
    val found = runCatching { repository.findByTrackingId(awb) }.getOrNull()
    if (found == null) {
      _uiState.value = _uiState.value.copy(bagMatch = null, bagMessage = "Not on this route")
      return null
    }
    val routeId = repository.activeRoute.first()?.id
    val stops = if (routeId == null) emptyList() else repository.stopsNow(routeId)
    val sequence = RouteEngine.order(stops.filter { it.status == StopStatus.PENDING }, null, null)
      .indexOfFirst { it.id == found.id } + 1
    val zones = ZoneAssigner.assign(stops)
    val match = BagMatch(
      stop = found,
      sequence = if (sequence > 0) sequence else found.orderIndex + 1,
      zone = found.zone.ifBlank { zones[found.id].orEmpty() },
    )
    _uiState.value = _uiState.value.copy(bagMatch = match, bagMessage = "")
    return match
  }

  private suspend fun readCloud(bitmap: Bitmap): CloudFields? = withContext(Dispatchers.IO) {
    runCatching { cloud.extract(ImagePreparer.prepare(bitmap, null)) }.getOrNull()
  }

  private fun applyCloud(fields: CloudFields) {
    _sourceLabel.value = "Read by AI"
    _uiState.value = ScanUiState(
      phase = ScanPhase.CONFIRM,
      name = fields.name.orEmpty(),
      address = fields.address.orEmpty(),
      postcode = fields.postcode.orEmpty(),
      sessionCount = _uiState.value.sessionCount,
      cloudCount = _uiState.value.cloudCount + 1,
      keyConfigured = true,
      message = "Scanned with AI",
    )
  }

  fun processLibraryImage(context: Context, uri: Uri) {
    viewModelScope.launch {
      val bitmap = withContext(Dispatchers.IO) {
        runCatching {
          context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it) }
        }.getOrNull()
      }
      if (bitmap == null) {
        _uiState.value = _uiState.value.copy(message = "Could not read that photo")
      } else {
        process(bitmap)
      }
    }
  }

  fun processBatch(context: Context, uris: List<Uri>) {
    if (uris.isEmpty()) return
    if (settings.apiKey().isBlank()) {
      _uiState.value = _uiState.value.copy(openSettings = true)
      return
    }
    if (!settings.hasConsent()) {
      _uiState.value = _uiState.value.copy(showConsent = true)
      return
    }
    batchContext = context.applicationContext
    batchQueue = uris
    batchFailures = 0
    batchActive = true
    processNextBatchItem()
  }

  private fun processNextBatchItem() {
    _uiState.value = _uiState.value.copy(
      busy = batchQueue.isNotEmpty(),
      progress = if (batchQueue.isNotEmpty()) "Reading ${batchFailures + 1}…" else "",
    )
    val uri = batchQueue.firstOrNull()
    if (uri == null) {
      val failures = batchFailures
      batchActive = false
      batchFailures = 0
      batchContext = null
      batchQueue = emptyList()
      _uiState.value = ScanUiState(
        phase = ScanPhase.CAMERA,
        sessionCount = _uiState.value.sessionCount,
        cloudCount = _uiState.value.cloudCount,
        keyConfigured = settings.apiKey().isNotBlank(),
        message = if (failures == 0) "Batch complete" else "Batch complete — $failures failed",
      )
      return
    }
    batchQueue = batchQueue.drop(1)
    val context = batchContext ?: return
    viewModelScope.launch {
      val bitmap = withContext(Dispatchers.IO) {
        runCatching {
          context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it) }
        }.getOrNull()
      }
      if (bitmap == null) {
        batchFailures += 1
        processNextBatchItem()
        return@launch
      }
      capturedBitmap = bitmap
      val fields = readCloud(bitmap)
      if (fields == null) {
        batchFailures += 1
        releasePhoto()
        processNextBatchItem()
        return@launch
      }
      applyCloud(fields)
    }
  }

  fun processScreenshots(context: Context, uris: List<Uri>) {
    if (uris.isEmpty()) return
    if (settings.apiKey().isBlank()) {
      _uiState.value = _uiState.value.copy(openSettings = true)
      return
    }
    if (!settings.hasConsent()) {
      _uiState.value = _uiState.value.copy(showConsent = true)
      return
    }
    batchActive = false
    viewModelScope.launch {
      val collected = mutableListOf<ScreenshotStop>()
      var failures = 0
      for ((index, uri) in uris.withIndex()) {
        _uiState.value = _uiState.value.copy(busy = true, progress = "Reading ${index + 1} of ${uris.size}")
        val bitmap = withContext(Dispatchers.IO) {
          runCatching {
            context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it) }
          }.getOrNull()
        }
        if (bitmap == null) {
          failures += 1
          continue
        }
        val rows = runCatching { cloud.extractList(ImagePreparer.prepare(bitmap, null)) }
          .getOrDefault(emptyList())
          .filter { ScreenshotListParser.isValidAwb(it.trackingId) }
        if (rows.isEmpty()) failures += 1 else collected.addAll(rows)
      }
      if (collected.isEmpty()) {
        _uiState.value = _uiState.value.copy(
          phase = ScanPhase.CAMERA,
          progress = "",
          message = if (failures == 0) "No stops found in the screenshots" else "Could not read the screenshots",
        )
        return@launch
      }
      _screenshotRows.value = collected
      _sourceLabel.value = "Read by AI"
      _uiState.value = ScanUiState(
        phase = ScanPhase.SCREENSHOT_REVIEW,
        progress = "",
        sessionCount = _uiState.value.sessionCount,
        cloudCount = _uiState.value.cloudCount + collected.size,
        keyConfigured = true,
        message = if (failures == 0) null else "$failures screenshot(s) could not be read",
      )
    }
  }

  fun commitScreenshotRows(rows: List<ScreenshotStop>) {
    viewModelScope.launch {
      val route = repository.activeRoute.first()
      if (route == null) {
        _uiState.value = _uiState.value.copy(message = "No active route")
        return@launch
      }
      var added = 0
      var duplicates = 0
      var blank = 0
      for (row in rows) {
        if (row.address.isBlank()) {
          blank += 1
          continue
        }
        val postcode = if (Regex("^\\d{5}$").matches(row.postcode.trim())) row.postcode.trim() else ""
        val rawAddress = if (postcode.isNotBlank() && !row.address.contains(postcode)) {
          "${row.address}, $postcode"
        } else {
          row.address
        }
        val clean = AddressCleaner.clean(rawAddress, postcode)
        val result = repository.addStop(
          Stop(
            routeId = route.id,
            address = clean,
            label = row.name.trim(),
            recipient = row.name.trim(),
            trackingId = row.trackingId.trim(),
            source = StopSource.LUCIF,
            rawText = row.name.trim(),
          ),
        )
        if (result is AddResult.Duplicate) duplicates += 1 else added += 1
      }
      _screenshotRows.value = emptyList()
      _sourceLabel.value = ""
      val summary = buildString {
        append("Added $added stops")
        if (duplicates > 0) append(", $duplicates duplicates skipped")
        if (blank > 0) append(", $blank without address skipped")
      }
      _uiState.value = ScanUiState(
        phase = ScanPhase.CAMERA,
        sessionCount = _uiState.value.sessionCount + added,
        cloudCount = _uiState.value.cloudCount,
        keyConfigured = settings.apiKey().isNotBlank(),
        message = summary,
      )
    }
  }

  fun cancelScreenshotReview() {
    _screenshotRows.value = emptyList()
    _sourceLabel.value = ""
    _uiState.value = ScanUiState(
      phase = ScanPhase.CAMERA,
      sessionCount = _uiState.value.sessionCount,
      cloudCount = _uiState.value.cloudCount,
      keyConfigured = settings.apiKey().isNotBlank(),
    )
  }

  fun update(field: String, value: String) {
    _uiState.value = when (field) {
      "name" -> _uiState.value.copy(name = value)
      "address" -> _uiState.value.copy(address = value)
      "postcode" -> _uiState.value.copy(postcode = value)
      "phone" -> _uiState.value.copy(phone = value)
      else -> _uiState.value
    }
  }

  fun saveApiKey(value: String) {
    settings.saveApiKey(value)
    _uiState.value = _uiState.value.copy(
      keyConfigured = settings.apiKey().isNotBlank(),
      openSettings = false,
      message = if (settings.apiKey().isNotBlank()) "API key saved" else "API key cleared",
    )
  }

  fun openSettings() {
    _uiState.value = _uiState.value.copy(openSettings = true)
  }

  fun closeSettings() {
    _uiState.value = _uiState.value.copy(openSettings = false)
  }

  fun improveWithAi() {
    when {
      settings.apiKey().isBlank() -> openSettings()
      !settings.hasConsent() -> _uiState.value = _uiState.value.copy(showConsent = true)
      else -> callCloud()
    }
  }

  fun confirmConsent() {
    settings.markConsent()
    _uiState.value = _uiState.value.copy(showConsent = false)
    callCloud()
  }

  fun dismissConsent() {
    _uiState.value = _uiState.value.copy(showConsent = false)
  }

  private fun callCloud() {
    val bitmap = capturedBitmap
    if (bitmap == null || bitmap.isRecycled) {
      _uiState.value = _uiState.value.copy(message = "No photo available for cloud improvement")
      return
    }
    viewModelScope.launch {
      _uiState.value = _uiState.value.copy(cloudBusy = true)
      val result = withContext(Dispatchers.IO) {
        runCatching {
          val jpeg = ImagePreparer.prepare(bitmap, textBounds)
          cloud.extract(jpeg)
        }
      }
      result.onSuccess { fields ->
        val current = _uiState.value
        _sourceLabel.value = "Read by AI"
        _uiState.value = current.copy(
          name = fields.name ?: current.name,
          address = fields.address ?: current.address,
          postcode = fields.postcode ?: current.postcode,
          cloudBusy = false,
          cloudCount = current.cloudCount + 1,
          message = "Improved with AI",
        )
      }.onFailure {
        _uiState.value = _uiState.value.copy(
          cloudBusy = false,
          message = "AI unavailable: ${it.message ?: "unknown error"}",
        )
      }
    }
  }

  fun save() {
    val current = _uiState.value
    if (current.address.isBlank()) {
      _uiState.value = current.copy(message = "Address is required")
      return
    }
    viewModelScope.launch {
      val route = repository.activeRoute.first()
      if (route == null) {
        _uiState.value = _uiState.value.copy(message = "No active route")
        return@launch
      }
      val fullAddress = if (current.postcode.isNotBlank() && !current.address.contains(current.postcode)) {
        "${current.address}, ${current.postcode}"
      } else {
        current.address
      }
      val recipientPostcode = if (Regex("^\\d{5}$").matches(current.postcode.trim())) current.postcode.trim() else ""
      val cleanAddress = AddressCleaner.clean(fullAddress, recipientPostcode)
      repository.addStop(
        Stop(
          routeId = route.id,
          address = cleanAddress,
          label = current.name,
          recipient = current.name,
          phone = current.phone,
          notes = "",
          priority = 0,
          trackingId = current.trackingId,
        ),
      )
      releasePhoto()
      _uiState.value = ScanUiState(
        phase = ScanPhase.CAMERA,
        sessionCount = current.sessionCount + 1,
        cloudCount = current.cloudCount,
        keyConfigured = settings.apiKey().isNotBlank(),
        message = if (batchActive) null else "Stop added",
      )
      if (batchActive) processNextBatchItem()
    }
  }

  fun backToCamera() {
    releasePhoto()
    _sourceLabel.value = ""
    if (batchActive) {
      processNextBatchItem()
      return
    }
    _uiState.value = ScanUiState(
      phase = ScanPhase.CAMERA,
      sessionCount = _uiState.value.sessionCount,
      cloudCount = _uiState.value.cloudCount,
      keyConfigured = settings.apiKey().isNotBlank(),
    )
  }

  fun releasePhoto() {
    capturedBitmap?.let { if (!it.isRecycled) it.recycle() }
    capturedBitmap = null
    textBounds = null
  }

  fun consumeMessage() {
    _uiState.value = _uiState.value.copy(message = null)
  }
}
