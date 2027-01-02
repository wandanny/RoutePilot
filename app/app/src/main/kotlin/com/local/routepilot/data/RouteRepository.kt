package com.local.routepilot.data

import android.content.Context
import androidx.room.Room
import com.local.routepilot.domain.AddResult
import com.local.routepilot.domain.FailureReason
import com.local.routepilot.domain.RetentionPolicy
import com.local.routepilot.domain.RouteInfo
import com.local.routepilot.domain.Stop
import com.local.routepilot.domain.StopSource
import com.local.routepilot.domain.StopStatus
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Serializable
data class BackupRoute(val id: Long, val name: String, val date: String, val active: Boolean)

@Serializable
data class BackupPayload(
  val routes: List<BackupRoute>,
  val stops: List<Stop>,
)

class RouteRepository(private val context: Context) {
  private val settings by lazy { AiSettings(context) }
  private val db = Room.databaseBuilder(context, AppDatabase::class.java, "routepilot.db")
    .addMigrations(MIGRATION_1_2, MIGRATION_2_3, MIGRATION_3_4, MIGRATION_4_5, MIGRATION_5_6)
    .build()
  private val dao = db.routeDao()
  private val json = Json { prettyPrint = true; ignoreUnknownKeys = true }

  val routes: Flow<List<RouteInfo>> = dao.routes().map { list -> list.map { it.toDomain() } }
  val activeRoute: Flow<RouteInfo?> = dao.activeRoute().map { it?.toDomain() }
  val failures: Flow<List<Stop>> = dao.failures().map { list -> list.map { it.toDomain() } }
  val allPending: Flow<List<Stop>> = dao.allPending().map { list -> list.map { it.toDomain() } }
  val allStops: Flow<List<Stop>> = dao.allStops().map { list -> list.map { it.toDomain() } }

  fun stops(routeId: Long): Flow<List<Stop>> = dao.stops(routeId).map { list -> list.map { it.toDomain() } }

  suspend fun stopsNow(routeId: Long): List<Stop> = dao.stops(routeId).first().map { it.toDomain() }

  suspend fun findByTrackingId(trackingId: String): Stop? =
    if (trackingId.isBlank()) null else dao.stopByTrackingId(trackingId)?.toDomain()

  suspend fun updateCoordinates(id: Long, latitude: Double, longitude: Double, estimated: Boolean = false) {
    dao.updateCoordinates(id, latitude, longitude, estimated)
  }

  suspend fun clearCoordinates(ids: List<Long>) {
    if (ids.isNotEmpty()) dao.clearCoordinates(ids)
  }

  suspend fun setZone(id: Long, zone: String) = dao.setZone(id, zone)

  suspend fun setCodAmount(id: Long, amount: Double) = dao.setCodAmount(id, amount)

  suspend fun setPodPath(id: Long, path: String) = dao.setPodPath(id, path)

  suspend fun setCompletedAt(id: Long, at: Long?) = dao.setCompletedAt(id, at)

  suspend fun expiredPodPaths(nowMillis: Long): List<String> =
    dao.expiredPodPaths(nowMillis - RetentionPolicy.WINDOW_MS)

  suspend fun updateOrder(stops: List<Stop>) {
    dao.updateStops(stops.map { it.toEntity() })
  }

  suspend fun setRouteLocked(routeId: Long, locked: Boolean) {
    dao.setLocked(routeId, locked)
  }

  suspend fun cachedPoint(key: String): Pair<Double, Double>? =
    dao.cache(key)?.let { it.latitude to it.longitude }

  suspend fun cachedLabel(key: String): String? = dao.cache(key)?.source

  suspend fun saveCache(key: String, lat: Double, lon: Double, source: String) {
    dao.insertCache(
      GeocodeCacheEntity(
        key = key,
        latitude = lat,
        longitude = lon,
        source = source,
        createdAt = System.currentTimeMillis(),
      ),
    )
  }

  suspend fun clearGeocodeCache() {
    dao.clearCache()
  }

  suspend fun clearEstimatedCoordinates() {
    if (settings.aiCoordsCleared()) return
    dao.clearEstimatedCoordinates()
    settings.markAiCoordsCleared()
  }

  suspend fun ensureActiveRoute() {
    if (dao.activeRoute().first() == null) newRoute("Today's route")
  }

  suspend fun newRoute(name: String): Long {
    val activeId = dao.activeRoute().first()?.id
    if (activeId != null) dao.stampArchived(activeId, System.currentTimeMillis())
    dao.archiveAllRoutes()
    val date = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
    return dao.insertRoute(RouteEntity(name = name, date = date, active = true))
  }

  suspend fun purgeExpiredPII(nowMillis: Long = System.currentTimeMillis()): Int {
    val cutoff = nowMillis - RetentionPolicy.WINDOW_MS
    dao.expiredPodPaths(cutoff).forEach { path -> runCatching { java.io.File(path).delete() } }
    return dao.purgeExpiredPII(cutoff)
  }

  suspend fun hasPurgedStops(): Boolean = dao.purgedCount() > 0

  suspend fun importCsv(text: String): Pair<Int, List<String>> {
    val parsed = CsvParser.parse(text)
    val stopFields = parsed.headers.filter {
      it in setOf("address", "label", "recipient", "phone", "notes", "priority", "windowstart", "windowend", "latitude", "lat", "longitude", "lon", "lng", "trackingid", "source")
    }
    if ("address" !in stopFields) return 0 to listOf("No 'address' column found")

    ensureActiveRoute()
    val routeId = dao.activeRoute().first()?.id ?: return 0 to listOf("No active route")
    var index = (dao.maxOrderIndex(routeId) ?: -1) + 1
    val seenTracking = mutableSetOf<String>()
    val duplicates = mutableListOf<String>()
    val entities = parsed.rows.mapNotNull { row ->
      val address = CsvParser.field(row, "address")
      val trackingId = CsvParser.field(row, "trackingid")
      when {
        address.isBlank() -> null
        trackingId.isNotBlank() && (trackingId in seenTracking || findByTrackingId(trackingId) != null) -> {
          duplicates.add("Skipped duplicate tracking ID $trackingId")
          null
        }
        else -> {
          if (trackingId.isNotBlank()) seenTracking.add(trackingId)
          StopEntity(
            routeId = routeId,
            address = address,
            label = CsvParser.field(row, "label", "name"),
            recipient = CsvParser.field(row, "recipient", "customer"),
            phone = CsvParser.field(row, "phone"),
            notes = CsvParser.field(row, "notes"),
            priority = CsvParser.field(row, "priority").toIntOrNull() ?: 0,
            windowStart = CsvParser.field(row, "windowstart", "window_start", "start"),
            windowEnd = CsvParser.field(row, "windowend", "window_end", "end"),
            latitude = CsvParser.field(row, "latitude", "lat").toDoubleOrNull(),
            longitude = CsvParser.field(row, "longitude", "lon", "lng").toDoubleOrNull(),
            orderIndex = index++,
            pinned = false,
            status = StopStatus.PENDING,
            failureReason = null,
            failureNote = "",
            retryAt = "",
            trackingId = trackingId,
            source = parseSource(CsvParser.field(row, "source")).key,
          )
        }
      }
    }
    dao.insertStops(entities)
    return entities.size to (parsed.errors + duplicates)
  }

  suspend fun addStop(stop: Stop): AddResult {
    if (stop.trackingId.isNotBlank()) {
      val existing = findByTrackingId(stop.trackingId)
      if (existing != null) return AddResult.Duplicate(existing)
    }
    val index = (dao.maxOrderIndex(stop.routeId) ?: -1) + 1
    val id = dao.insertStop(stop.copy(orderIndex = index).toEntity())
    return AddResult.Added(id)
  }

  suspend fun updateStops(stops: List<Stop>) {
    dao.updateStops(stops.map { it.toEntity() })
  }

  suspend fun setStatus(id: Long, status: StopStatus, reason: FailureReason? = null, note: String = "", retryAt: String = "") {
    val entity = dao.stop(id) ?: return
    dao.updateStops(
      listOf(
        entity.copy(
          status = status,
          failureReason = if (status == StopStatus.FAILED) reason else null,
          failureNote = if (status == StopStatus.FAILED) note else "",
          retryAt = if (status == StopStatus.FAILED) retryAt else "",
          completedAt = if (status == StopStatus.DONE) System.currentTimeMillis() else null,
        ),
      ),
    )
  }

  suspend fun pin(id: Long) {
    val all = dao.activeRoute().first()?.let { dao.stops(it.id).first() } ?: return
    val target = all.firstOrNull { it.id == id } ?: return
    dao.updateStops(all.map { it.copy(pinned = it.id == id && !target.pinned) })
  }

  suspend fun exportBackup(): String {
    val routeList = dao.routes().first().map {
      BackupRoute(id = it.id, name = it.name, date = it.date, active = it.active)
    }
    val stopList = dao.routes().first().flatMap { route -> dao.stops(route.id).first().map { it.toDomain() } }
    return json.encodeToString(BackupPayload(routeList, stopList))
  }

  suspend fun importBackup(text: String) {
    val payload = json.decodeFromString<BackupPayload>(text)
    dao.clearAllStops()
    dao.clearAllRoutes()
    payload.routes.forEach { route ->
      val id = dao.insertRoute(
        RouteEntity(id = route.id, name = route.name, date = route.date, active = route.active),
      )
      val stops = payload.stops.filter { it.routeId == route.id }.map { it.copy(routeId = id).toEntity() }
      dao.insertStops(stops)
    }
  }

  suspend fun exportCsv(routeId: Long): String {
    val stops = dao.stops(routeId).first()
    val header = "address,label,recipient,phone,notes,priority,windowStart,windowEnd,latitude,longitude,status,failureReason,failureNote,retryAt,source,trackingId"
    val lines = stops.map { stop ->
      listOf(
        stop.address, stop.label, stop.recipient, stop.phone, stop.notes,
        stop.priority.toString(), stop.windowStart, stop.windowEnd,
        stop.latitude?.toString().orEmpty(), stop.longitude?.toString().orEmpty(),
        stop.status.name, stop.failureReason?.name.orEmpty(), stop.failureNote, stop.retryAt,
        parseSource(stop.source).key, stop.trackingId,
      ).joinToString(",") { "\"${it.replace("\"", "\"\"")}\"" }
    }
    return (listOf(header) + lines).joinToString("\n")
  }
}

private fun RouteEntity.toDomain() = RouteInfo(id, name, date, active, locked)

private fun parseSource(value: String): StopSource =
  StopSource.entries.firstOrNull { it.key.equals(value.trim(), ignoreCase = true) || it.name.equals(value.trim(), ignoreCase = true) }
    ?: StopSource.MANUAL

private fun StopEntity.toDomain() = Stop(
  id = id, routeId = routeId, address = address, label = label, recipient = recipient,
  phone = phone, notes = notes, priority = priority, windowStart = windowStart,
  windowEnd = windowEnd, latitude = latitude, longitude = longitude, orderIndex = orderIndex,
  pinned = pinned, status = status, failureReason = failureReason, failureNote = failureNote,
  retryAt = retryAt, trackingId = trackingId, estimatedCoordinates = estimatedCoordinates,
  source = parseSource(source), rawText = rawText, archivedAt = archivedAt,
  zone = zone, codAmount = codAmount, podPath = podPath, completedAt = completedAt,
)

private fun Stop.toEntity() = StopEntity(
  id = id, routeId = routeId, address = address, label = label, recipient = recipient,
  phone = phone, notes = notes, priority = priority, windowStart = windowStart,
  windowEnd = windowEnd, latitude = latitude, longitude = longitude, orderIndex = orderIndex,
  pinned = pinned, status = status, failureReason = failureReason, failureNote = failureNote,
  retryAt = retryAt, trackingId = trackingId, estimatedCoordinates = estimatedCoordinates,
  source = source.key, rawText = rawText, archivedAt = archivedAt,
  zone = zone, codAmount = codAmount, podPath = podPath, completedAt = completedAt,
)
