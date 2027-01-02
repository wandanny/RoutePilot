package com.local.routepilot.ui.main

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.local.routepilot.data.AiSettings
import com.local.routepilot.data.DeviceLocationProvider
import com.local.routepilot.data.LucifClient
import com.local.routepilot.data.PlanResult
import com.local.routepilot.data.ReverseGeocoder
import com.local.routepilot.data.RoutePlanner
import com.local.routepilot.data.RouteRepository
import com.local.routepilot.domain.AddResult
import com.local.routepilot.domain.AddressCleaner
import com.local.routepilot.domain.EarningsCalculator
import com.local.routepilot.domain.EarningsSummary
import com.local.routepilot.domain.FailureReason
import com.local.routepilot.domain.RouteEngine
import com.local.routepilot.domain.RouteInfo
import com.local.routepilot.domain.RouteLinks
import com.local.routepilot.domain.Stop
import com.local.routepilot.domain.StopDraft
import com.local.routepilot.domain.StopSource
import com.local.routepilot.domain.PinMatcher
import com.local.routepilot.domain.StopStatus
import com.local.routepilot.domain.ZoneAssigner
import com.local.routepilot.notifications.DeliveryNotifications
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

data class PlanState(
  val busy: Boolean = false,
  val distanceKm: Double = 0.0,
  val durationMin: Double = 0.0,
  val unresolved: Int = 0,
  val roadOptimized: Boolean = false,
  val chunks: List<List<Stop>> = emptyList(),
  val chunkIndex: Int = 0,
  val showConfirm: Boolean = false,
)

data class RoutePilotUiState(
  val activeRoute: RouteInfo? = null,
  val stops: List<Stop> = emptyList(),
  val routes: List<RouteInfo> = emptyList(),
  val failures: List<Stop> = emptyList(),
  val message: String? = null,
  val origin: Pair<Double, Double>? = null,
  val plan: PlanState = PlanState(),
)

data class IncomingFields(
  val label: String,
  val address: String,
  val recipient: String,
  val phone: String,
  val trackingId: String,
  val rawText: String,
)

data class IncomingState(
  val draft: StopDraft,
  val duplicate: Stop? = null,
  val busy: Boolean = false,
  val note: String = "",
)

data class PinMatch(
  val stop: Stop,
  val draft: StopDraft,
)

class MainScreenViewModel(
  private val repository: RouteRepository,
  private val planner: RoutePlanner,
  private val locationProvider: DeviceLocationProvider,
  private val settings: AiSettings,
  private val lucif: LucifClient,
  private val reverseGeocoder: ReverseGeocoder,
) : ViewModel() {
  private val origin = MutableStateFlow<Pair<Double, Double>?>(null)
  private val message = MutableStateFlow<String?>(null)
  private val _plan = MutableStateFlow(PlanState())
  private val _sourceLabel = MutableStateFlow("")
  private val _batchIndex = MutableStateFlow(0)
  private val _originOverride = MutableStateFlow("")
  private val _incoming = MutableStateFlow<IncomingState?>(null)
  private val _hasPurgedStops = MutableStateFlow(false)
  private val _commissionRate = MutableStateFlow(settings.commissionRate())
  private val _pinMatch = MutableStateFlow<PinMatch?>(null)
  private var appContext: Context? = null
  private var lastCompleted: Long? = null
  private var plannerJob: Job? = null

  val sourceLabel: StateFlow<String> = _sourceLabel.asStateFlow()
  val batchIndex: StateFlow<Int> = _batchIndex.asStateFlow()
  val originOverride: StateFlow<String> = _originOverride.asStateFlow()
  val incoming: StateFlow<IncomingState?> = _incoming.asStateFlow()
  val hasPurgedStops: StateFlow<Boolean> = _hasPurgedStops.asStateFlow()
  val commissionRate: StateFlow<Double> = _commissionRate.asStateFlow()
  val pinMatch: StateFlow<PinMatch?> = _pinMatch.asStateFlow()

  val earningsSummary: StateFlow<EarningsSummary> = combine(
    repository.allStops,
    _commissionRate,
  ) { stops, rate -> EarningsCalculator.summary(stops, rate, System.currentTimeMillis()) }
    .stateIn(
      scope = viewModelScope,
      started = SharingStarted.WhileSubscribed(5000),
      initialValue = EarningsSummary(0, 0.0, 0.0, 0.0, 0.0),
    )

  val mapBatches: List<List<Stop>>
    get() = uiState.value.stops
      .filter { it.status == StopStatus.PENDING }
      .chunked(RouteLinks.CHUNK_SIZE)

  val ready: StateFlow<Boolean>
    get() = _ready
  private val _ready = MutableStateFlow(false)

  init {
    viewModelScope.launch {
      runCatching { repository.ensureActiveRoute() }
      _ready.value = true
    }
    viewModelScope.launch {
      runCatching { repository.hasPurgedStops() }.getOrNull()?.let { _hasPurgedStops.value = it }
    }
  }

  val uiState = combine(
    repository.activeRoute,
    repository.routes,
    repository.failures,
    origin,
    message,
  ) { route, routes, failures, origin, message ->
    RoutePilotUiState(route, emptyList(), routes, failures, message, origin)
  }.combine(_plan) { state, plan ->
    state.copy(plan = plan)
  }.combine(
    repository.activeRoute.flatMapLatest { route ->
      if (route == null) flowOf(emptyList()) else repository.stops(route.id)
    },
  ) { state, stops ->
    val ordered = if (state.plan.roadOptimized) {
      stops.sortedBy { it.orderIndex }
    } else {
      RouteEngine.order(stops, state.origin?.first, state.origin?.second)
    }
    val zones = ZoneAssigner.assign(ordered)
    state.copy(stops = ordered.map { it.copy(zone = it.zone.ifBlank { zones[it.id].orEmpty() }) })
  }.stateIn(
    scope = viewModelScope,
    started = SharingStarted.WhileSubscribed(5000),
    initialValue = RoutePilotUiState(),
  )

  /** MainActivity and the route screen hand their context here so per-stop work can reach WorkManager. */
  fun attachContext(context: Context) {
    appContext = context.applicationContext
  }

  fun setSourceLabel(label: String) {
    _sourceLabel.value = label
  }

  fun setOrigin(latitude: Double, longitude: Double) {
    origin.value = latitude to longitude
  }

  fun consumeMessage() {
    message.value = null
  }

  suspend fun prepareNavigation() {
    locationProvider.current()?.let { origin.value = it }
    val result = runCatching { planner.prepare(origin.value) }.getOrNull() ?: PlanResult()
    _plan.value = _plan.value.copy(
      distanceKm = result.distanceKm,
      durationMin = result.durationMin,
      unresolved = result.unresolved,
      roadOptimized = result.roadOptimized,
    )
  }

  fun optimizeNow() {
    runOptimization(unlock = false)
  }

  fun unlockAndOptimize() {
    runOptimization(unlock = true)
  }

  private fun runOptimization(unlock: Boolean) {
    if (_plan.value.busy) return
    locationProvider.current()?.let { origin.value = it }
    plannerJob?.cancel()
    plannerJob = viewModelScope.launch {
      if (unlock) {
        val routeId = repository.activeRoute.first()?.id
        if (routeId != null) repository.setRouteLocked(routeId, false)
      }
      _plan.value = _plan.value.copy(busy = true)
      val result = runCatching { planner.prepare(origin.value) }.getOrNull() ?: PlanResult()
      _plan.value = _plan.value.copy(
        busy = false,
        distanceKm = result.distanceKm,
        durationMin = result.durationMin,
        unresolved = result.unresolved,
        roadOptimized = result.roadOptimized,
      )
      message.value = when {
        result.roadOptimized -> "Route optimized: %.1f km · %.0f min".format(result.distanceKm, result.durationMin)
        result.unresolved > 0 -> "${result.unresolved} address(es) still unresolved"
        else -> "Road routing unavailable — using straight lines"
      }
    }
  }

  fun setRouteLocked(locked: Boolean) {
    viewModelScope.launch {
      val routeId = repository.activeRoute.first()?.id ?: return@launch
      repository.setRouteLocked(routeId, locked)
    }
  }

  fun clearGeocodeCache() {
    viewModelScope.launch {
      repository.clearGeocodeCache()
      message.value = "Geocode cache cleared"
    }
  }

  fun resetRoute() {
    viewModelScope.launch {
      cancelAllReminders()
      repository.newRoute("New route")
      _plan.value = PlanState()
      _batchIndex.value = 0
      message.value = "Route archived. New route started. The order lock is released."
    }
  }

  private fun refreshPlan() {
    plannerJob?.cancel()
    locationProvider.current()?.let { origin.value = it }
    plannerJob = viewModelScope.launch {
      _plan.value = _plan.value.copy(busy = true)
      val result = runCatching { planner.prepare(origin.value) }.getOrNull() ?: PlanResult()
      _plan.value = _plan.value.copy(
        busy = false,
        distanceKm = result.distanceKm,
        durationMin = result.durationMin,
        unresolved = result.unresolved,
        roadOptimized = result.roadOptimized,
      )
      if (result.unresolved > 0) {
        message.value = "${result.unresolved} address(es) could not be geocoded and were left at the end"
      }
    }
  }

  fun importCsv(text: String) {
    viewModelScope.launch {
      val (count, errors) = repository.importCsv(text)
      message.value = when {
        count == 0 && errors.isNotEmpty() -> errors.first()
        errors.isNotEmpty() -> "Imported $count stops. ${errors.first()}"
        else -> "Imported $count stops"
      }
      if (count > 0) {
        val routeId = repository.activeRoute.first()?.id
        if (routeId != null) {
          repository.stopsNow(routeId)
            .filter { it.status == StopStatus.PENDING && it.windowStart.isNotBlank() }
            .forEach { scheduleReminder(it) }
        }
        refreshPlan()
      }
    }
  }

  fun prepareIncoming(draft: StopDraft) {
    viewModelScope.launch {
      _incoming.value = IncomingState(draft = draft, busy = true)
      var working = draft
      var note = ""
      val latitude = working.latitude
      val longitude = working.longitude
      val coordinateLike = Regex("^\\s*-?\\d+(?:\\.\\d+)?\\s*,\\s*-?\\d+(?:\\.\\d+)?\\s*$")
        .matches(working.label)
      if (latitude != null && longitude != null &&
        (working.label.isBlank() || working.address.isBlank() || coordinateLike)
      ) {
        val label = runCatching { reverseGeocoder.label(latitude, longitude) }.getOrDefault("")
        if (label.isNotBlank()) {
          working = working.copy(
            label = if (working.label.isBlank() || coordinateLike) label else working.label,
            address = if (working.address.isBlank() || coordinateLike) label else working.address,
          )
        }
      }
      if (working.failureReason.isNotBlank() && settings.hasConsent() && settings.apiKey().isNotBlank()) {
        val fields = runCatching { lucif.extractFromShare(working.rawText, latitude, longitude) }.getOrNull()
        if (fields != null) {
          val postcode = fields.postcode.orEmpty()
          val address = listOf(fields.address.orEmpty(), postcode)
            .filter { it.isNotBlank() }.distinct().joinToString(", ")
          val name = fields.name.orEmpty()
          if (name.isNotBlank() || address.isNotBlank()) {
            working = working.copy(
              label = name.ifBlank { working.label },
              address = address.ifBlank { working.address },
              source = StopSource.LUCIF,
              failureReason = "",
            )
            note = "Shared text read by lucif"
          }
        }
      }
      val duplicate = if (working.trackingId.isNotBlank()) {
        runCatching { repository.findByTrackingId(working.trackingId) }.getOrNull()
      } else {
        null
      }
      val near = if (duplicate == null && latitude != null && longitude != null) {
        val routeId = repository.activeRoute.first()?.id
        val stops = if (routeId == null) emptyList() else repository.stopsNow(routeId)
        PinMatcher.nearestStop(stops.filter { it.status == StopStatus.PENDING }, latitude, longitude)
      } else {
        null
      }
      _pinMatch.value = near?.let { PinMatch(it, working) }
      _incoming.value = IncomingState(draft = working, duplicate = duplicate, note = note)
    }
  }

  fun acceptPinMatch() {
    val match = _pinMatch.value ?: return
    val lat = match.draft.latitude ?: return
    val lon = match.draft.longitude ?: return
    viewModelScope.launch {
      repository.updateCoordinates(match.stop.id, lat, lon, estimated = false)
      _pinMatch.value = null
      _incoming.value = null
      message.value = "Pin updated for stop ${match.stop.orderIndex + 1}"
      refreshPlan()
    }
  }

  fun addPinAsNewStop() {
    _pinMatch.value = null
  }

  fun dismissPinMatch() {
    _pinMatch.value = null
    _incoming.value = null
  }

  fun saveZone(id: Long, zone: String) {
    viewModelScope.launch { repository.setZone(id, zone.trim().uppercase()) }
  }

  fun saveCod(id: Long, amount: Double) {
    viewModelScope.launch { repository.setCodAmount(id, amount.coerceAtLeast(0.0)) }
  }

  fun savePod(id: Long, path: String) {
    viewModelScope.launch { repository.setPodPath(id, path) }
  }

  fun setCommissionRate(value: Double) {
    settings.saveCommissionRate(value)
    _commissionRate.value = settings.commissionRate()
  }

  suspend fun lookupByTrackingId(awb: String): Stop? {
    val found = runCatching { repository.findByTrackingId(awb) }.getOrNull() ?: return null
    val zones = ZoneAssigner.assign(listOf(found))
    return found.copy(zone = found.zone.ifBlank { zones[found.id].orEmpty() })
  }

  fun acceptIncoming(draft: StopDraft, fields: IncomingFields, force: Boolean = false) {
    viewModelScope.launch {
      val address = fields.address.trim()
      if (address.isBlank()) {
        message.value = "Address is required"
        return@launch
      }
      val route = repository.activeRoute.first()
      if (route == null) {
        message.value = "No active route"
        return@launch
      }
      val stop = Stop(
        routeId = route.id,
        address = AddressCleaner.clean(address, ""),
        label = fields.label.trim(),
        recipient = fields.recipient.trim(),
        phone = fields.phone.trim(),
        notes = if (draft.failureReason.isNotBlank()) "Share issue: ${draft.failureReason}" else "",
        latitude = draft.latitude,
        longitude = draft.longitude,
        trackingId = fields.trackingId.trim(),
        source = draft.source,
        rawText = fields.rawText,
      )
      val result = if (force && stop.trackingId.isNotBlank()) {
        val inserted = repository.addStop(stop.copy(trackingId = ""))
        if (inserted is AddResult.Added) {
          val created = repository.stopsNow(route.id).firstOrNull { it.id == inserted.id }
          if (created != null) repository.updateStops(listOf(created.copy(trackingId = stop.trackingId)))
        }
        inserted
      } else {
        repository.addStop(stop)
      }
      when (result) {
        is AddResult.Duplicate -> {
          _incoming.value = IncomingState(draft = draft, duplicate = result.existing)
          message.value = "That tracking ID already exists"
        }
        is AddResult.Added -> {
          _incoming.value = null
          _pinMatch.value = null
          message.value = if (route.locked) {
            "Added to the end of the locked route; no re-planning"
          } else {
            "Stop added"
          }
          if (!route.locked) refreshPlan()
        }
      }
    }
  }

  fun dismissIncoming() {
    _incoming.value = null
    _pinMatch.value = null
  }

  fun addStop(
    address: String, label: String, recipient: String, phone: String, notes: String,
    priority: Int, windowStart: String, windowEnd: String, latitude: Double?, longitude: Double?,
    trackingId: String, source: StopSource, rawText: String,
  ) {
    if (address.isBlank()) {
      message.value = "Address is required"
      return
    }
    viewModelScope.launch {
      val route = repository.activeRoute.first()
      if (route == null) {
        message.value = "No active route"
        return@launch
      }
      val addedId = when (val result = repository.addStop(
        Stop(
          routeId = route.id, address = address.trim(), label = label.trim(),
          recipient = recipient.trim(), phone = phone.trim(), notes = notes.trim(),
          priority = priority, windowStart = windowStart.trim(), windowEnd = windowEnd.trim(),
          latitude = latitude, longitude = longitude, trackingId = trackingId.trim(),
          source = source, rawText = rawText,
        ),
      )) {
        is AddResult.Added -> result.id
        is AddResult.Duplicate -> {
          message.value = "Duplicate tracking ID ${result.existing.trackingId} — stop not added"
          return@launch
        }
      }
      val created = repository.stopsNow(route.id).firstOrNull { it.id == addedId }
      if (created != null && created.windowStart.isNotBlank()) scheduleReminder(created)
      message.value = if (route.locked) {
        "Added to the end of the locked route; no re-planning"
      } else {
        "Stop added"
      }
      if (!route.locked) refreshPlan()
    }
  }

  fun saveStopDetails(stopId: Long, zone: String, codAmount: Double, windowStart: String, windowEnd: String) {
    viewModelScope.launch {
      val routeId = repository.activeRoute.first()?.id ?: return@launch
      val stops = repository.stopsNow(routeId).map { stop ->
        if (stop.id == stopId) {
          stop.copy(
            zone = zone.trim().uppercase(),
            codAmount = codAmount.coerceAtLeast(0.0),
            windowStart = windowStart.trim(),
            windowEnd = windowEnd.trim(),
          )
        } else {
          stop
        }
      }
      repository.updateStops(stops)
      val updated = stops.firstOrNull { it.id == stopId }
      if (updated != null) {
        if (updated.windowStart.isNotBlank()) {
          scheduleReminder(updated)
        } else {
          cancelReminder(stopId)
        }
      }
      message.value = "Stop updated"
      refreshPlan()
    }
  }

  fun saveWindow(stopId: Long, windowStart: String, windowEnd: String) {
    viewModelScope.launch {
      val routeId = repository.activeRoute.first()?.id ?: return@launch
      val stops = repository.stopsNow(routeId).map { stop ->
        if (stop.id == stopId) {
          stop.copy(windowStart = windowStart.trim(), windowEnd = windowEnd.trim())
        } else {
          stop
        }
      }
      repository.updateStops(stops)
      val updated = stops.firstOrNull { it.id == stopId }
      if (updated != null) {
        if (updated.windowStart.isNotBlank()) {
          scheduleReminder(updated)
        } else {
          cancelReminder(stopId)
        }
      }
      message.value = "Stop updated"
      refreshPlan()
    }
  }

  fun complete(id: Long) {
    viewModelScope.launch {
      lastCompleted = id
      cancelReminder(id)
      repository.setStatus(id, StopStatus.DONE)
      message.value = "Stop completed"
      refreshPlan()
    }
  }

  fun fail(id: Long, reason: FailureReason, note: String, retryAt: String) {
    viewModelScope.launch {
      cancelReminder(id)
      repository.setStatus(id, StopStatus.FAILED, reason, note, retryAt)
      message.value = "Stop moved to Exceptions"
      refreshPlan()
    }
  }

  fun undo() {
    val id = lastCompleted ?: return
    viewModelScope.launch {
      repository.setStatus(id, StopStatus.PENDING)
      val routeId = repository.activeRoute.first()?.id
      if (routeId != null) {
        repository.stopsNow(routeId).firstOrNull { it.id == id }
          ?.takeIf { it.windowStart.isNotBlank() }
          ?.let { scheduleReminder(it) }
      }
      lastCompleted = null
      message.value = "Completion undone"
      refreshPlan()
    }
  }

  fun pin(id: Long) {
    viewModelScope.launch { repository.pin(id) }
  }

  fun move(id: Long, delta: Int) {
    viewModelScope.launch {
      val routeId = repository.activeRoute.first()?.id ?: return@launch
      val stops = repository.stopsNow(routeId).toMutableList()
      val index = stops.indexOfFirst { it.id == id }
      val target = index + delta
      if (index >= 0 && target in stops.indices) {
        val moved = stops.removeAt(index)
        stops.add(target, moved)
        repository.updateStops(stops.mapIndexed { i, stop -> stop.copy(orderIndex = i, pinned = false) })
      }
    }
  }

  fun navigate(context: Context, stop: Stop) {
    val uri = if (stop.latitude != null && stop.longitude != null) {
      Uri.parse("geo:${stop.latitude},${stop.longitude}?q=${Uri.encode(stop.label.ifBlank { stop.address })}")
    } else {
      Uri.parse("geo:0,0?q=${Uri.encode(stop.address)}")
    }
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, uri)) }
      .onFailure { message.value = "No map app installed" }
  }

  fun openRoute() {
    val stops = uiState.value.stops.filter { it.status == StopStatus.PENDING }
    if (stops.isEmpty()) {
      message.value = "No pending stops to route"
      return
    }
    _plan.value = _plan.value.copy(chunks = RouteLinks.chunks(stops), chunkIndex = 0, showConfirm = true)
  }

  fun dismissRouteConfirm() {
    _plan.value = _plan.value.copy(showConfirm = false)
  }

  fun confirmRoute(context: Context) {
    val chunks = _plan.value.chunks
    if (chunks.isEmpty()) return
    openChunk(context, chunks, 0)
    _plan.value = _plan.value.copy(showConfirm = false, chunkIndex = 1)
  }

  fun openNextChunk(context: Context) {
    val chunks = _plan.value.chunks
    val index = _plan.value.chunkIndex
    if (index >= chunks.size) return
    openChunk(context, chunks, index)
    _plan.value = _plan.value.copy(chunkIndex = index + 1)
  }

  private fun openChunk(context: Context, chunks: List<List<Stop>>, index: Int) {
    val chunk = chunks[index]
    val originText = if (index == 0) {
      origin.value?.let { "${it.first},${it.second}" } ?: place(chunk.first())
    } else {
      place(chunks[index - 1].last())
    }
    val url = RouteLinks.build(originText, chunk)
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
      .onFailure { message.value = "Google Maps is not installed" }
  }

  fun openBatch(index: Int) {
    val batches = mapBatches
    if (index !in batches.indices) return
    _batchIndex.value = index
    val context = appContext ?: return
    val batch = batches[index]
    val originText = if (index == 0) {
      _originOverride.value.trim().ifBlank {
        origin.value?.let { "${it.first},${it.second}" } ?: place(batch.first())
      }
    } else {
      place(batches[index - 1].last())
    }
    val url = RouteLinks.build(originText, batch)
    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    runCatching { context.startActivity(intent) }
      .onFailure { message.value = "Google Maps is not installed" }
  }

  fun nextBatch() {
    val next = _batchIndex.value + 1
    if (next < mapBatches.size) _batchIndex.value = next
  }

  fun setOriginOverride(value: String) {
    _originOverride.value = value
  }

  fun moveBatchStop(pendingIndex: Int, delta: Int) {
    viewModelScope.launch {
      val route = repository.activeRoute.first() ?: return@launch
      val all = repository.stopsNow(route.id).toMutableList()
      val pendingIndices = all.withIndex()
        .filter { it.value.status == StopStatus.PENDING }
        .map { it.index }
      val target = pendingIndices.getOrNull(pendingIndex) ?: return@launch
      val swapWith = pendingIndices.getOrNull(pendingIndex + delta) ?: return@launch
      val tmp = all[target]
      all[target] = all[swapWith]
      all[swapWith] = tmp
      repository.updateOrder(all.mapIndexed { index, stop -> stop.copy(orderIndex = index) })
    }
  }

  private fun place(stop: Stop): String =
    if (stop.latitude != null && stop.longitude != null) "${stop.latitude},${stop.longitude}" else stop.address

  private fun scheduleReminder(stop: Stop) {
    val context = appContext ?: return
    runCatching {
      DeliveryNotifications.schedule(context, stop.id, stop.label.ifBlank { stop.address }, stop.windowStart)
    }
  }

  private fun cancelReminder(stopId: Long) {
    val context = appContext ?: return
    runCatching { DeliveryNotifications.cancel(context, stopId) }
  }

  private suspend fun cancelAllReminders() {
    val routeId = repository.activeRoute.first()?.id ?: return
    repository.stopsNow(routeId).forEach { cancelReminder(it.id) }
  }

  suspend fun backupJson(): String = repository.exportBackup()

  suspend fun routeCsv(routeId: Long): String = repository.exportCsv(routeId)

  fun restoreBackup(text: String) {
    viewModelScope.launch {
      runCatching { repository.importBackup(text) }
        .onSuccess { message.value = "Backup restored"; refreshPlan() }
        .onFailure { message.value = "Restore failed: ${it.message}" }
    }
  }

  fun newRoute() {
    viewModelScope.launch {
      cancelAllReminders()
      repository.newRoute("New route")
      message.value = "New route created"
      _plan.value = PlanState()
      _batchIndex.value = 0
    }
  }
}
