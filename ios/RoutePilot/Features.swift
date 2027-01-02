import SwiftUI
import SwiftData
import MapKit
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import AVFoundation

// MARK: - Location

final class LocationProvider: NSObject, CLLocationManagerDelegate {
  static let shared = LocationProvider()
  private let manager = CLLocationManager()
  private var last: CLLocation?
  private var authorizationCompletion: (() -> Void)?

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyBest
  }

  func requestAuthorization(completion: @escaping () -> Void) {
    if manager.authorizationStatus != .notDetermined {
      completion()
      return
    }
    authorizationCompletion = completion
    manager.requestWhenInUseAuthorization()
  }

  func request() {
    if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
      manager.startUpdatingLocation()
    } else {
      manager.requestWhenInUseAuthorization()
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if manager.authorizationStatus != .notDetermined {
      let completion = authorizationCompletion
      authorizationCompletion = nil
      completion?()
    }
    if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
      manager.startUpdatingLocation()
    }
  }

  func current() -> (Double, Double)? {
    if let last { return (last.coordinate.latitude, last.coordinate.longitude) }
    return manager.location.map { ($0.coordinate.latitude, $0.coordinate.longitude) }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    last = locations.last
  }
}

// MARK: - Loading

struct LoadingScreen: View {
  @Environment(\.colorScheme) private var scheme
  @State private var trim: CGFloat = 0

  var body: some View {
    ZStack {
      RP.charcoal(scheme).ignoresSafeArea()
      VStack(spacing: 8) {
        ZStack {
          Path { path in
            path.move(to: CGPoint(x: 24, y: 104))
            path.addCurve(
              to: CGPoint(x: 166, y: 22),
              control1: CGPoint(x: 78, y: 104),
              control2: CGPoint(x: 104, y: 22)
            )
          }
          .trim(from: 0, to: trim)
          .stroke(RP.accentFill(scheme), style: StrokeStyle(lineWidth: 4, lineCap: .round))
          Circle().fill(RP.accentFill(scheme)).frame(width: 16, height: 16)
            .position(x: 24, y: 104)
          Circle().fill(RP.accentFill(scheme)).frame(width: 16, height: 16)
            .position(x: 166, y: 22)
        }
        .frame(width: 190, height: 120)
        Text("RoutePilot")
          .font(.system(size: 26, weight: .bold, design: .rounded))
          .foregroundStyle(RP.canvas(scheme))
          .padding(.top, 24)
        Text(RP.Copy.loading)
          .font(.system(size: 16))
          .foregroundStyle(RP.secondary(scheme))
      }
    }
    .onAppear {
      withAnimation(.easeOut(duration: 0.8)) { trim = 1 }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("RoutePilot. \(RP.Copy.loading)")
  }
}

// MARK: - App switcher cover

struct AppCoverView: View {
  @Environment(\.colorScheme) private var scheme
  var body: some View {
    ZStack {
      RP.charcoal(scheme).ignoresSafeArea()
      VStack(spacing: 10) {
        Image("BrandMark")
          .resizable()
          .scaledToFit()
          .frame(width: 96, height: 96)
        Text("RoutePilot")
          .font(.system(size: 26, weight: .bold, design: .rounded))
          .foregroundStyle(RP.canvas(scheme))
          .padding(.top, 8)
        Text(RP.Copy.loading)
          .font(.system(size: 16))
          .foregroundStyle(RP.secondary(scheme))
      }
    }
    .accessibilityHidden(true)
  }
}

// MARK: - Root

struct ContentView: View {
  @Environment(\.modelContext) private var context
  @Environment(\.colorScheme) private var scheme
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage("routepilot.restrict_area") private var restrictArea = false
  @AppStorage("routepilot.commission_rate") private var commissionRate = 0.0
  @State private var originOverride = ""
  @Query private var allRoutes: [RouteRecord]
  @Query private var allStops: [StopRecord]
  @Query private var cacheEntries: [GeocodeCacheEntry]

  @State private var tab = 0
  @State private var ready = false
  @State private var message: String?
  @State private var showScan = false
  @State private var showAdd = false
  @State private var showOptions = false
  @State private var showSummary = false
  @State private var showMapsBatch = false
  @State private var showUnlockConfirm = false
  @State private var batchIndex = 0
  @State private var showSettings = false
  @State private var showMapsSettings = false
  @State private var showConsent = false
  @State private var detailStop: StopRecord?
  @State private var importCSV = false
  @State private var backupData: Data?
  @State private var showExportBackup = false
  @State private var showImportBackup = false
  @State private var busy = false
  @State private var incomingURL: URL?
  @State private var incomingDraft: IncomingDraft?
  @State private var showShareAdd = false
  @State private var duplicateExisting: StopRecord?
  @State private var duplicateValues: StopFormValues?
  @State private var pinMatchStop: StopRecord?
  @State private var pinMatchDraft: IncomingDraft?

#if DEBUG
  init() {
    if let raw = ProcessInfo.processInfo.environment["RP_TEST_DRAFT_URL"],
       let url = URL(string: raw),
       let draft = DraftHandoff.draft(from: url) {
      let values = StopFormValues(
        address: draft.address,
        label: draft.label,
        trackingId: draft.trackingId,
        source: draft.source.isEmpty ? StopSource.share : draft.source,
        rawText: draft.rawText
      )
      _incomingDraft = State(initialValue: IncomingDraft(
        values: values,
        failureReason: draft.failureReason.isEmpty ? "" : "This link could not be read: \(draft.failureReason)",
        sourceBadge: values.source
      ))
      _showShareAdd = State(initialValue: true)
    }
  }
#endif

  private var activeRoute: RouteRecord? { allRoutes.first { $0.active } }
  private var isLocked: Bool { activeRoute?.locked ?? false }
  private var routeStops: [StopRecord] {
    guard let route = activeRoute else { return [] }
    return allStops.filter { $0.route?.id == route.id }
  }
  private var stops: [StopRecord] { routeStops.sorted { $0.orderIndex < $1.orderIndex } }
  private var zoneMap: [String: String] { ZoneAssigner.assign(stops) }
  private func zoneFor(_ stop: StopRecord) -> String {
    stop.zone.isEmpty ? (zoneMap[stop.id] ?? "") : stop.zone
  }
  private var earnings: EarningsSummary {
    EarningsCalculator.summary(allStops, ratePerParcel: commissionRate)
  }
  private var activeStops: [StopRecord] { allStops.filter { $0.route?.active == true } }

  private func isCleared(_ route: RouteRecord) -> Bool {
    let archivedStops = allStops.filter { $0.route?.id == route.id }
    guard !archivedStops.isEmpty else { return false }
    let now = Date()
    return archivedStops.allSatisfy { RetentionPolicy.isExpired($0.archivedAt, now: now) }
  }

  private var mapBatches: [[StopRecord]] {
    let pending = stops.filter { $0.status == .pending }
    guard !pending.isEmpty else { return [] }
    return stride(from: 0, to: pending.count, by: 9).map { offset in
      Array(pending[offset..<Swift.min(offset + 9, pending.count)])
    }
  }

  var body: some View {
    Group {
      if ready {
        mainView
      } else {
        LoadingScreen()
      }
    }
    .task {
      let start = Date()
#if DEBUG
      let testMode = ProcessInfo.processInfo.environment["RP_TEST_MODE"] == "1"
#else
      let testMode = false
#endif
      var notificationsAllowed = true
      if !testMode {
        await withCheckedContinuation { continuation in
          LocationProvider.shared.requestAuthorization { continuation.resume() }
        }
        notificationsAllowed = await NotificationScheduler.requestPermission()
      }
      migrateEstimatedCoordinates()
      purgeExpiredPII()
      ensureRoute()
      await optimize(silent: true)
      let elapsed = Date().timeIntervalSince(start)
      if elapsed < 0.8 {
        try? await Task.sleep(nanoseconds: UInt64((0.8 - elapsed) * 1_000_000_000))
      }
      ready = true
#if DEBUG
      if let values = incomingDraft?.values {
        var existing: StopRecord?
        if testMode,
           let seedId = ProcessInfo.processInfo.environment["RP_TEST_SEED_TRACKING_ID"],
           DuplicateDetection.isDuplicate(values.trackingId, matching: seedId) {
          let seed = StopRecord(
            route: activeRoute,
            address: "Existing stop",
            trackingId: seedId,
            source: StopSource.manual
          )
          context.insert(seed)
          try? context.save()
          existing = seed
        }
        if existing == nil {
          existing = DuplicateDetection.existing(for: values.trackingId, in: activeStops)
        }
        if let existing {
          duplicateExisting = existing
          duplicateValues = values
        }
      }
#endif
      Task { _ = await LocalAddressIndex.shared.refreshIfNeeded(force: false) }
      if !notificationsAllowed {
        message = "Notifications are off. Delivery-window alerts won't appear until you allow them in Settings."
      }
    }
    .sheet(isPresented: $showScan) {
      ScanView(
        onSave: { values in
          addStop(values)
        },
        onMessage: { message = $0 },
        onConsent: { showConsent = true }
      )
    }
    .sheet(isPresented: $showAdd) {
      AddStopView { values in
        addStop(values)
        showAdd = false
      }
    }
    .sheet(isPresented: $showShareAdd) {
      if let incomingDraft {
        AddStopView(
          initial: incomingDraft.values,
          failureReason: incomingDraft.failureReason,
          sourceBadge: incomingDraft.sourceBadge
        ) { values in
          addStop(values)
          showShareAdd = false
        }
      }
    }
    .sheet(isPresented: $showOptions) {
      OptionsSheet(
        onSummary: { showSummary = true },
        onBackup: { backupData = makeBackup(); showExportBackup = true },
        onRestore: { showImportBackup = true },
        onSettings: { showSettings = true },
        onMapsSettings: { showMapsSettings = true },
        onMaps: { batchIndex = 0; showMapsBatch = true },
        onReset: { resetRoute() },
        onClose: { showOptions = false },
        pendingCount: stops.filter { $0.status == .pending }.count,
        doneCount: stops.filter { $0.status == .done }.count,
        failedCount: stops.filter { $0.status == .failed }.count,
        restrictArea: $restrictArea,
        isLocked: isLocked,
        onToggleLock: { newValue in activeRoute?.locked = newValue },
        earnings: earnings
      )
    }
    .sheet(isPresented: $showSummary) {
      SummaryView(
        stops: stops,
        earnings: earnings,
        commissionRate: $commissionRate,
        onClose: { showSummary = false }
      )
    }
    .sheet(isPresented: $showSettings) { AiSettingsView() }
    .sheet(isPresented: $showMapsSettings) { MapsSettingsView() }
    .sheet(isPresented: Binding(get: { detailStop != nil }, set: { if !$0 { detailStop = nil } })) {
      if let stop = detailStop {
        StopDetailSheet(
          stop: stop,
          onNavigate: { tab = 2; detailStop = nil },
          onReorder: { direction in move(stop, by: direction) },
          isLocked: isLocked,
          onClose: { detailStop = nil }
        )
      }
    }
    .sheet(isPresented: $showConsent) {
      ConsentSheet(onAccept: {
        CloudConsent.grant()
        showConsent = false
        showScan = true
      }, onCancel: { showConsent = false })
    }
    .fileImporter(isPresented: $importCSV, allowedContentTypes: [.plainText, .commaSeparatedText]) { result in
      if let url = try? result.get(), let text = try? String(contentsOf: url) { importStops(text) }
    }
    .fileImporter(isPresented: $showImportBackup, allowedContentTypes: [.json]) { result in
      if let url = try? result.get(), let data = try? Data(contentsOf: url) { importBackup(data) }
    }
    .fileExporter(
      isPresented: $showExportBackup,
      document: BackupDocument(data: backupData ?? Data()),
      contentType: .json,
      defaultFilename: "routepilot-backup.json"
    ) { _ in }
    .alert("RoutePilot", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
      Button("OK", role: .cancel) { message = nil }
    } message: { Text(message ?? "") }
    .alert("Duplicate tracking ID", isPresented: Binding(
      get: { duplicateExisting != nil },
      set: { if !$0 { clearDuplicate() } }
    )) {
      Button("Open existing") {
        let existing = duplicateExisting
        clearDuplicate()
        showAdd = false
        showScan = false
        showShareAdd = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { detailStop = existing }
      }
      Button("Add anyway") {
        let values = duplicateValues
        clearDuplicate()
        if let values { addStop(values, force: true) }
      }
      Button("Skip", role: .cancel) { clearDuplicate() }
    } message: {
      if let existing = duplicateExisting {
        let zone = zoneFor(existing)
        let heading = zone.isEmpty ? "STOP #\(existing.orderIndex + 1)" : "STOP #\(existing.orderIndex + 1) · Zone \(zone)"
        let summary = existing.label.isEmpty ? existing.address : existing.label
        Text("\(heading)\nThis parcel is already on your route (\(existing.trackingId)): \(summary)")
      } else {
        Text("This parcel is already on your route.")
      }
    }
    .onChange(of: duplicateExisting?.id) { _, new in
      if new != nil {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
      }
    }
    .alert("Update stop \(pinMatchStop.map { $0.orderIndex + 1 } ?? 0) pin?", isPresented: Binding(
      get: { pinMatchStop != nil },
      set: { if !$0 { pinMatchStop = nil; pinMatchDraft = nil } }
    )) {
      Button("Update pin") {
        if let stop = pinMatchStop, let draft = pinMatchDraft {
          stop.latitude = draft.values.latitude
          stop.longitude = draft.values.longitude
          stop.estimatedCoordinates = false
          try? context.save()
          Task { await optimize(silent: true) }
        }
        pinMatchStop = nil
        pinMatchDraft = nil
        showShareAdd = false
        incomingDraft = nil
        message = "Pin updated"
      }
      Button("Add as new") {
        pinMatchStop = nil
        pinMatchDraft = nil
      }
      Button("Skip", role: .cancel) {
        pinMatchStop = nil
        pinMatchDraft = nil
        showShareAdd = false
        incomingDraft = nil
      }
    } message: {
      Text("A shared location is close to \(pinMatchStop?.label.isEmpty == false ? (pinMatchStop?.label ?? "") : (pinMatchStop?.address ?? "")). Replace its pin with the shared coordinates?")
    }
    .sheet(isPresented: $showMapsBatch) {
      MapsBatchSheet(
        batches: mapBatches,
        pendingStops: stops.filter { $0.status == .pending },
        index: $batchIndex,
        isLocked: isLocked,
        originOverride: $originOverride,
        onMoveStop: { moveBatchStop($0, $1) },
        onOpen: { openMapsBatch(at: $0) },
        onClose: { showMapsBatch = false }
      )
    }
    .overlay {
      if scenePhase == .background { AppCoverView() }
    }
    .onOpenURL { url in
      if ready {
        handleIncomingURL(url)
      } else {
        incomingURL = url
      }
    }
    .onChange(of: ready) { _, isReady in
      guard isReady, let url = incomingURL else { return }
      incomingURL = nil
      handleIncomingURL(url)
    }
  }

  private var mainView: some View {
    ZStack(alignment: .bottom) {
      RP.canvas(scheme).ignoresSafeArea()
      Group {
        switch tab {
        case 0: routeTab
        case 1: scanTab
        case 2: MapScreen(stops: stops.filter { $0.status == .pending })
        default: archiveTab
        }
      }
      .padding(.bottom, 76)
      VStack {
        Spacer()
        GlassTabBar(selection: tab) { tab = $0 }
      }
    }
    .ignoresSafeArea(.keyboard)
  }

  // MARK: Route tab

  private var routeTab: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: RP.Space.lg) {
        HStack {
          Text("RoutePilot").font(.system(size: 34, weight: .bold, design: .rounded))
          if isLocked {
            Text("Locked")
              .font(.system(size: 13, weight: .bold))
              .padding(.horizontal, 10)
              .padding(.vertical, 5)
              .background(RP.accentFill(scheme))
              .foregroundStyle(RP.onAccent(scheme))
              .clipShape(Capsule())
          }
          Spacer()
          Button { showOptions = true } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 22))
              .frame(width: 48, height: 48)
              .background(RP.surfaceMuted(scheme))
              .foregroundStyle(RP.text(scheme))
              .clipShape(Circle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Route options")
        }

        VStack(alignment: .leading, spacing: 8) {
          Text("Today's progress").font(.system(size: 16, weight: .semibold))
          Text("\(stops.filter { $0.status == .done }.count) of \(stops.count) stops")
            .font(.system(size: 44, weight: .bold, design: .rounded))
            .monospacedDigit()
          if busy { Text(RP.Copy.optimising).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme)) }
          if let next = stops.first(where: { $0.status == .pending }) {
            Text("Next: \(next.label.isEmpty ? next.address : next.label)")
              .font(.system(size: 17, weight: .semibold))
            Text(next.address).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(RP.Space.xl)
        .background(RP.surfaceMuted(scheme))
        .clipShape(RoundedRectangle(cornerRadius: RP.Space.cardRadius))

        HStack(spacing: 10) {
          PrimaryButton(title: "Scan label", systemImage: "camera") {
            if KeychainStore.read(key: "lucif_api_key").isEmpty { showConsent = true }
            else { showScan = true }
          }
          PrimaryButton(title: "Navigate all", systemImage: "navigation") {
            if !isLocked { Task { await optimize(silent: false) } }
            tab = 2
          }
        }

        HStack(spacing: 8) {
          SecondaryButton(title: "Import CSV") { importCSV = true }
          SecondaryButton(title: "Add stop") { showAdd = true }
          SecondaryButton(title: "Optimize now") {
            if isLocked { showUnlockConfirm = true }
            else { Task { await optimize(silent: false) } }
          }
          .confirmationDialog("Route order is locked", isPresented: $showUnlockConfirm) {
            Button("Unlock and re-plan", role: .destructive) {
              activeRoute?.locked = false
              Task { await optimize(silent: false) }
            }
            Button("Cancel", role: .cancel) {}
          } message: {
            Text("Unlocking lets RoutePilot re-order the remaining stops.")
          }
        }

        PrimaryButton(title: "Open in Google Maps", systemImage: "arrow.up.forward.app") {
          batchIndex = 0
          showMapsBatch = true
        }

        HStack(spacing: 8) {
          FilterChip(title: "All", symbol: nil, selected: filter == .all) { filter = .all }
          FilterChip(title: "Pending", symbol: nil, selected: filter == .pending) { filter = .pending }
          FilterChip(title: "Done", symbol: nil, selected: filter == .done) { filter = .done }
          FilterChip(title: "Failed", symbol: "exclamationmark", selected: filter == .failed) { filter = .failed }
        }

        let visible = stops.filter { stop in
          switch filter {
          case .all: return true
          case .pending: return stop.status == .pending
          case .done: return stop.status == .done
          case .failed: return stop.status == .failed
          }
        }

        if visible.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            Text("Nothing here.").font(.system(size: 18, weight: .semibold))
            Text(RP.Copy.empty).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(RP.Space.xl)
          .background(RP.surface(scheme))
          .clipShape(RoundedRectangle(cornerRadius: RP.Space.cardRadius))
        } else {
          LazyVStack(spacing: RP.Space.sm) {
            ForEach(visible) { stop in
              stopCard(stop)
            }
          }
        }
      }
      .padding(.horizontal, RP.Space.lg)
      .padding(.top, RP.Space.md)
      .padding(.bottom, RP.Space.xl)
    }
  }

  @State private var filter: StopFilter = .all

  private func stopCard(_ stop: StopRecord) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .top, spacing: 12) {
        Text("\(stop.orderIndex + 1)")
          .font(.system(size: 17, weight: .bold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(RP.accentText(scheme))
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 6) {
            Text(stop.label.isEmpty ? stop.address : stop.label)
              .font(.system(size: 17, weight: .semibold))
            if !zoneFor(stop).isEmpty {
              Text("Zone \(zoneFor(stop))")
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(RP.accentText(scheme).opacity(0.16))
                .clipShape(Capsule())
            }
            if stop.codAmount > 0 {
              Text(String(format: "COD RM %.2f", stop.codAmount))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(RP.accentText(scheme))
            }
          }
          Text(stop.address).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
        }
        Spacer()
      }
      if let lat = stop.latitude, let lon = stop.longitude {
        MiniMapView(latitude: lat, longitude: lon)
      } else {
        ZStack {
          RP.surfaceMuted(scheme)
          Text("Location not found")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(RP.secondary(scheme))
        }
        .frame(height: 88)
        .clipShape(RoundedRectangle(cornerRadius: RP.Space.inputRadius))
        Text(RP.Copy.unresolved).font(.system(size: 12)).foregroundStyle(RP.error(scheme))
      }
      HStack {
        StatusPill(status: stop.status)
        Spacer()
        if stop.status == .pending {
          Button("Done") { complete(stop) }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(RP.accentText(scheme))
        }
      }
    }
    .padding(RP.Space.lg)
    .background(RP.surface(scheme))
    .clipShape(RoundedRectangle(cornerRadius: RP.Space.cardRadius))
    .contentShape(Rectangle())
    .onTapGesture { detailStop = stop }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("Stop \(stop.orderIndex + 1), \(stop.label.isEmpty ? stop.address : stop.label), \(stop.status.rawValue)")
  }

  private var scanTab: some View {
    VStack(spacing: RP.Space.lg) {
      Spacer()
      Image(systemName: "camera.viewfinder")
        .font(.system(size: 64))
        .foregroundStyle(RP.accentText(scheme))
      Text("Scan the next label").font(.system(size: 22, weight: .semibold, design: .rounded))
      Text("AI reads the address; you confirm it before saving.")
        .font(.system(size: 17)).foregroundStyle(RP.secondary(scheme))
        .multilineTextAlignment(.center)
      PrimaryButton(title: "Open scanner", systemImage: "camera") {
        if KeychainStore.read(key: "lucif_api_key").isEmpty { showConsent = true }
        else { showScan = true }
      }
      Spacer()
    }
    .padding(.horizontal, RP.Space.lg)
  }

  private var archiveTab: some View {
    NavigationStack {
      List {
        if allRoutes.filter({ !$0.active }).isEmpty {
          Text("No archived routes.").foregroundStyle(RP.secondary(scheme))
        }
        ForEach(allRoutes.filter { !$0.active }) { route in
          VStack(alignment: .leading, spacing: 4) {
            Text(route.name).font(.system(size: 17, weight: .semibold))
            Text(route.date).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
            if isCleared(route) {
              Text("Cleared")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(RP.success(scheme))
                .accessibilityLabel("Personal details cleared")
            }
          }
          .listRowBackground(RP.surface(scheme))
        }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(RP.canvas(scheme))
      .navigationTitle("Archive")
    }
  }

  // MARK: Actions

  private func ensureRoute() {
    guard activeRoute == nil else { return }
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd"
    context.insert(RouteRecord(name: "route-\(formatter.string(from: Date()))", date: formatter.string(from: Date()), active: true))
  }

  private func addStop(_ values: StopFormValues, force: Bool = false) {
    guard !values.address.trimmingCharacters(in: .whitespaces).isEmpty else {
      message = "Address is required"
      return
    }
    if !force, let existing = DuplicateDetection.existing(for: values.trackingId, in: activeStops) {
      duplicateExisting = existing
      duplicateValues = values
      return
    }
    insertStop(values)
  }

  private func insertStop(_ values: StopFormValues) {
    let rawAddress = values.postcode.isEmpty ? values.address : "\(values.address), \(values.postcode)"
    let validPostcode = values.postcode.range(of: #"^\d{5}$"#, options: .regularExpression) != nil ? values.postcode : ""
    let fullAddress = AddressCleaner.clean(rawAddress, recipientPostcode: validPostcode)
    let stop = StopRecord(
      route: activeRoute,
      address: fullAddress,
      label: values.label,
      recipient: values.recipient,
      phone: values.phone,
      windowStart: values.windowStart,
      windowEnd: values.windowEnd,
      latitude: values.latitude,
      longitude: values.longitude,
      orderIndex: stops.count,
      trackingId: values.trackingId,
      source: values.source,
      rawText: values.rawText
    )
    context.insert(stop)
    try? context.save()
    NotificationScheduler.schedule(
      label: values.label.isEmpty ? fullAddress : values.label,
      windowStart: values.windowStart,
      stopID: stop.id
    )
    message = RP.Copy.saved
    Task { await optimize(silent: true) }
  }

  private func clearDuplicate() {
    duplicateExisting = nil
    duplicateValues = nil
  }

  private func handleIncomingURL(_ url: URL) {
    guard var draft = DraftHandoff.draft(from: url) else {
      message = "Could not read the shared stop"
      return
    }
    Task {
      if !draft.shortURL.isEmpty {
        if let resolved = await ShortLinkResolver.resolve(draft.shortURL),
           case .ready(let parsed) = MapsLinkParser.parse(resolved) {
          let rawText = draft.rawText
          let failureReason = draft.failureReason
          draft = parsed
          draft.rawText = rawText
          draft.failureReason = ""
          if failureReason.isEmpty { draft.shortURL = "" }
        }
      }
      let coordinateLike = MapsLinkParser.isCoordinateLike(draft.address) ||
        MapsLinkParser.isCoordinateLike(draft.label)
      if (draft.address.isEmpty || coordinateLike),
         let latitude = draft.latitude, let longitude = draft.longitude {
        if let label = await AppleGeocoder.reverse(latitude: latitude, longitude: longitude) {
          draft.address = label
          if draft.label.isEmpty || MapsLinkParser.isCoordinateLike(draft.label) { draft.label = label }
        }
      }
      if draft.failureReason.isEmpty,
         CloudConsent.granted,
         !KeychainStore.read(key: "lucif_api_key").isEmpty,
         let fields = try? await LucifClient.fields(fromShareText: draft.rawText) {
        let address = [fields.address, fields.postcode].filter { !$0.isEmpty }.joined(separator: ", ")
        if !fields.name.isEmpty || !address.isEmpty {
          if !fields.name.isEmpty { draft.label = fields.name }
          if !address.isEmpty { draft.address = address }
          draft.source = StopSource.lucif
        }
      }
      let values = StopFormValues(
        address: draft.address,
        label: draft.label,
        trackingId: draft.trackingId,
        source: draft.source.isEmpty ? StopSource.share : draft.source,
        rawText: draft.rawText,
        latitude: draft.latitude,
        longitude: draft.longitude
      )
      let reason = draft.failureReason.isEmpty
        ? ""
        : "This link could not be read: \(draft.failureReason)"
      let incoming = IncomingDraft(
        values: values,
        failureReason: reason,
        sourceBadge: draft.source.isEmpty ? StopSource.share : draft.source
      )
      await MainActor.run {
        incomingDraft = incoming
        showShareAdd = true
        if let existing = DuplicateDetection.existing(for: values.trackingId, in: activeStops) {
          duplicateExisting = existing
          duplicateValues = values
        } else if let lat = values.latitude, let lon = values.longitude {
          pinMatchStop = PinMatcher.nearestStop(
            stops.filter { $0.status == .pending },
            latitude: lat, longitude: lon
          )
          pinMatchDraft = incoming
        }
      }
    }
  }

  private func importStops(_ text: String) {
    let rows = CsvParser.parse(text)
    var count = 0
    var skipped = 0
    var seenTracking: Set<String> = []
    for row in rows {
      guard let address = row["address"], !address.isEmpty else { continue }
      let trackingId = (row["trackingid"] ?? row["tracking_id"] ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      if !trackingId.isEmpty {
        let repeatedInFile = seenTracking.contains { DuplicateDetection.isDuplicate(trackingId, matching: $0) }
        if repeatedInFile || DuplicateDetection.existing(for: trackingId, in: activeStops) != nil {
          skipped += 1
          continue
        }
        seenTracking.insert(trackingId)
      }
      let windowStart = row["window_start"] ?? row["windowstart"] ?? ""
      let windowEnd = row["window_end"] ?? row["windowend"] ?? ""
      let stop = StopRecord(
        route: activeRoute,
        address: address,
        label: row["label"] ?? "",
        recipient: row["recipient"] ?? "",
        phone: row["phone"] ?? "",
        notes: row["notes"] ?? "",
        windowStart: windowStart,
        windowEnd: windowEnd,
        latitude: Double(row["latitude"] ?? ""),
        longitude: Double(row["longitude"] ?? ""),
        orderIndex: stops.count + count,
        trackingId: trackingId,
        source: StopSource.csv
      )
      context.insert(stop)
      if !windowStart.isEmpty {
        NotificationScheduler.schedule(label: stop.label.isEmpty ? address : stop.label, windowStart: windowStart, stopID: stop.id)
      }
      count += 1
    }
    message = skipped > 0
      ? "Imported \(count) stops, skipped \(skipped) duplicate(s)"
      : "Imported \(count) stops"
    Task { await optimize(silent: true) }
  }

  private func complete(_ stop: StopRecord) {
    stop.status = .done
    stop.completedAt = Date()
    NotificationScheduler.cancel(stopID: stop.id)
    Task { await optimize(silent: true) }
  }

  private func fail(_ stop: StopRecord) {
    stop.status = .failed
    stop.failureReason = .notHome
    NotificationScheduler.cancel(stopID: stop.id)
    Task { await optimize(silent: true) }
  }

  private func move(_ stop: StopRecord, by direction: Int) {
    guard let index = stops.firstIndex(where: { $0.id == stop.id }) else { return }
    let target = index + direction
    guard target >= 0, target < stops.count else { return }
    let ordered = stops
    let moved = ordered[index]
    var reordered = ordered
    reordered.remove(at: index)
    reordered.insert(moved, at: target)
    for (i, item) in reordered.enumerated() { item.orderIndex = i }
  }

  private func resolvePoint(for address: String, origin: (Double, Double)?) async -> ((Double, Double), String)? {
    let key = AddressNormalizer.key(address)
    if let cached = cacheEntries.first(where: { $0.key == key }),
       Geocoder.acceptable(address, latitude: cached.latitude, longitude: cached.longitude,
                           restrictToArea: restrictArea, origin: origin) {
      return ((cached.latitude, cached.longitude), cached.source)
    }
    if let local = LocalAddressIndex.shared.lookup(address) {
      saveCache(key: key, point: local, source: "Local index")
      return (local, "Local index")
    }
    if let point = await Geocoder.resolve(address, restrictToArea: restrictArea, origin: origin) {
      saveCache(key: key, point: point, source: "Online")
      return (point, "Online")
    }
    return nil
  }

  private func saveCache(key: String, point: (Double, Double), source: String) {
    context.insert(GeocodeCacheEntry(
      key: key,
      latitude: point.0,
      longitude: point.1,
      source: source
    ))
  }

  private func optimize(silent: Bool) async {
    await MainActor.run { busy = true }
    let origin = LocationProvider.shared.current()
    let pending = stops.filter { $0.status == .pending }
    var geocoded: [(stop: StopRecord, point: (Double, Double))] = []
    for stop in pending {
      if stop.latitude == nil || stop.longitude == nil,
         let resolved = await resolvePoint(for: stop.address, origin: origin) {
        stop.latitude = resolved.0.0
        stop.longitude = resolved.0.1
      }
      if let lat = stop.latitude, let lon = stop.longitude {
        geocoded.append((stop: stop, point: (lat, lon)))
      }
    }
    if geocoded.count >= 3 {
      let points = Dictionary(uniqueKeysWithValues: geocoded.map { ($0.stop.id, $0.point) })
      let outliers = GeoClusterGuard.outlierIDs(points)
      if !outliers.isEmpty {
        for entry in geocoded where outliers.contains(entry.stop.id) {
          entry.stop.latitude = nil
          entry.stop.longitude = nil
        }
        geocoded.removeAll { outliers.contains($0.stop.id) }
        try? context.save()
      }
    }
    if !isLocked {
      var ordered = geocoded
      if geocoded.count >= 2 {
        var matrix: [[Double]]?
        if TomTomClient.hasKey {
          matrix = await TomTomClient.table(origin: origin ?? geocoded[0].point, stops: geocoded.map(\.point))
        }
        if matrix == nil {
          matrix = await Osrm.table(origin: origin ?? geocoded[0].point, stops: geocoded.map(\.point))
        }
        let now = Date()
        let calendar = Calendar.current
        let startMinute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        if let matrix,
           let solverOrder = RouteOrderingPolicy.reorderedIndicesWithWindows(
             matrix: matrix,
             stops: geocoded.map(\.stop),
             locked: isLocked,
             startMinute: startMinute
           ) {
          ordered = solverOrder.compactMap { candidate in
            candidate > 0 && candidate <= geocoded.count ? geocoded[candidate - 1] : nil
          }
        }
      }
      for (index, item) in ordered.enumerated() { item.stop.orderIndex = index }
      let unresolved = pending.filter { $0.latitude == nil || $0.longitude == nil }
      for (offset, stop) in unresolved.enumerated() { stop.orderIndex = ordered.count + offset }
    }
    await MainActor.run {
      busy = false
      if !silent {
        message = geocoded.count >= 2 ? "Route optimized" : "Road routing unavailable — using straight lines"
      }
    }
  }

  private func openMapsBatch(at index: Int) {
    let batches = mapBatches
    guard batches.indices.contains(index), var components = URLComponents(string: "https://www.google.com/maps/dir/") else { return }
    let batch = batches[index]
    let origin = LocationProvider.shared.current()
    let place: (StopRecord) -> String = { stop in
      if let lat = stop.latitude, let lon = stop.longitude { return "\(lat),\(lon)" }
      let trimmed = stop.address.trimmingCharacters(in: .whitespacesAndNewlines)
      if trimmed.range(of: #"\b\d{5}\b"#, options: .regularExpression) != nil { return trimmed }
      return "\(trimmed), 34000"
    }
    var query = [URLQueryItem(name: "api", value: "1")]
    let overrideOrigin = originOverride.trimmingCharacters(in: .whitespacesAndNewlines)
    if !overrideOrigin.isEmpty {
      query.append(URLQueryItem(name: "origin", value: overrideOrigin))
    } else if let origin {
      query.append(URLQueryItem(name: "origin", value: "\(origin.0),\(origin.1)"))
    }
    query.append(URLQueryItem(name: "destination", value: place(batch[batch.count - 1])))
    if batch.count > 1 {
      query.append(URLQueryItem(name: "waypoints", value: batch.dropLast().map(place).joined(separator: "|")))
    }
    query.append(URLQueryItem(name: "travelmode", value: "driving"))
    query.append(URLQueryItem(name: "dir_action", value: "navigate"))
    components.queryItems = query
    if let url = components.url { UIApplication.shared.open(url) }
  }

  private func moveBatchStop(_ pendingIndex: Int, _ delta: Int) {
    let pending = stops.filter { $0.status == .pending }
    guard pending.indices.contains(pendingIndex),
          pending.indices.contains(pendingIndex + delta) else { return }
    let first = pending[pendingIndex]
    let second = pending[pendingIndex + delta]
    let firstOrder = first.orderIndex
    first.orderIndex = second.orderIndex
    second.orderIndex = firstOrder
    try? context.save()
  }

  private func resetRoute() {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd"
    let previous = activeRoute
    previous?.active = false
    if let previous {
      let now = Date()
      for stop in allStops where stop.route?.id == previous.id {
        stop.archivedAt = now
      }
    }
    let fresh = RouteRecord(
      name: "route-\(formatter.string(from: Date()))-\(UUID().uuidString.prefix(6))",
      date: formatter.string(from: Date()),
      active: true
    )
    context.insert(fresh)
    message = "Route archived. New route started."
  }

  private func migrateEstimatedCoordinates() {
    let key = "routepilot.cleared.ai.coordinates"
    guard !UserDefaults.standard.bool(forKey: key) else { return }
    for stop in allStops where stop.estimatedCoordinates {
      stop.latitude = nil
      stop.longitude = nil
      stop.estimatedCoordinates = false
    }
    UserDefaults.standard.set(true, forKey: key)
  }

  private func purgeExpiredPII() {
    let now = Date()
    var changed = false
    for stop in allStops {
      guard stop.route?.active != true,
            RetentionPolicy.isExpired(stop.archivedAt, now: now) else { continue }
      stop.recipient = ""
      stop.label = ""
      stop.phone = ""
      stop.notes = ""
      stop.failureNote = ""
      stop.retryAt = ""
      stop.windowStart = ""
      stop.windowEnd = ""
      stop.rawText = ""
      if !stop.podPath.isEmpty {
        PodStore.delete(stop.podPath)
        stop.podPath = ""
      }
      changed = true
    }
    if changed { try? context.save() }
  }

  private func makeBackup() -> Data {
    let routes = allRoutes.map { RouteDTO(name: $0.name, date: $0.date, active: $0.active) }
    let stops = allStops.map { stop in
      StopDTO(
        id: stop.id,
        address: stop.address, label: stop.label, recipient: stop.recipient, phone: stop.phone,
        notes: stop.notes, priority: stop.priority, windowStart: stop.windowStart, windowEnd: stop.windowEnd,
        latitude: stop.latitude, longitude: stop.longitude, orderIndex: stop.orderIndex, pinned: stop.pinned,
        status: stop.status, failureReason: stop.failureReason, failureNote: stop.failureNote,
        retryAt: stop.retryAt, trackingId: stop.trackingId, estimatedCoordinates: stop.estimatedCoordinates,
        archivedAt: stop.archivedAt, source: stop.source, rawText: stop.rawText,
        zone: stop.zone, codAmount: stop.codAmount, podPath: stop.podPath, completedAt: stop.completedAt
      )
    }
    return (try? JSONEncoder().encode(BackupPayload(routes: routes, stops: stops))) ?? Data()
  }

  private func importBackup(_ data: Data) {
    guard let payload = try? JSONDecoder().decode(BackupPayload.self, from: data) else {
      message = "Restore failed"
      return
    }
    for route in payload.routes { context.insert(RouteRecord(name: route.name, date: route.date, active: route.active)) }
    for stop in payload.stops {
      context.insert(StopRecord(
        id: stop.id.isEmpty ? UUID().uuidString : stop.id,
        address: stop.address, label: stop.label, recipient: stop.recipient, phone: stop.phone,
        notes: stop.notes, priority: stop.priority, windowStart: stop.windowStart, windowEnd: stop.windowEnd,
        latitude: stop.latitude, longitude: stop.longitude, orderIndex: stop.orderIndex, pinned: stop.pinned,
        status: stop.status, failureReason: stop.failureReason, failureNote: stop.failureNote,
        retryAt: stop.retryAt, trackingId: stop.trackingId, estimatedCoordinates: stop.estimatedCoordinates,
        archivedAt: stop.archivedAt, source: stop.source, rawText: stop.rawText,
        zone: stop.zone, codAmount: stop.codAmount, podPath: stop.podPath, completedAt: stop.completedAt
      ))
    }
    message = "Backup restored"
  }
}

enum StopFilter { case all, pending, done, failed }

struct StopFormValues: Sendable {
  var address: String = ""
  var label: String = ""
  var recipient: String = ""
  var phone: String = ""
  var postcode: String = ""
  var windowStart: String = ""
  var windowEnd: String = ""
  var trackingId: String = ""
  var source: String = StopSource.manual
  var rawText: String = ""
  var latitude: Double? = nil
  var longitude: Double? = nil
}

struct IncomingDraft: Sendable {
  var values: StopFormValues
  var failureReason: String = ""
  var sourceBadge: String = ""
}

struct SourcePicker: View {
  @Environment(\.colorScheme) private var scheme
  let title: String
  @Binding var selection: String

  var body: some View {
    Picker(title, selection: $selection) {
      ForEach(StopSource.options, id: \.self) { option in
        Text(option).tag(option)
      }
    }
    .pickerStyle(.menu)
    .font(.system(size: 17))
    .padding(.horizontal, 12)
    .frame(height: RP.Space.controlHeight)
    .background(RP.surface(scheme))
    .clipShape(RoundedRectangle(cornerRadius: RP.Space.inputRadius))
    .overlay(RoundedRectangle(cornerRadius: RP.Space.inputRadius).stroke(RP.divider(scheme), lineWidth: 1))
  }
}

struct MiniMapView: View {
  @Environment(\.colorScheme) private var scheme
  let latitude: Double
  let longitude: Double
  @State private var image: UIImage?

  var body: some View {
    ZStack {
      if let image {
        Image(uiImage: image).resizable().scaledToFill()
      } else {
        RP.surfaceMuted(scheme)
      }
      Image(systemName: "mappin.circle.fill")
        .font(.system(size: 24))
        .foregroundStyle(RP.accentText(scheme))
        .shadow(radius: 1)
    }
    .frame(height: 88)
    .clipShape(RoundedRectangle(cornerRadius: RP.Space.inputRadius))
    .task { await makeSnapshot() }
  }

  private func makeSnapshot() async {
    let options = MKMapSnapshotter.Options()
    options.region = MKCoordinateRegion(
      center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
      latitudinalMeters: 700,
      longitudinalMeters: 700
    )
    options.size = CGSize(width: 320, height: 176)
    options.pointOfInterestFilter = .excludingAll
    let snapshotter = MKMapSnapshotter(options: options)
    let shot: UIImage? = await withCheckedContinuation { continuation in
      snapshotter.start { snapshot, _ in
        continuation.resume(returning: snapshot?.image)
      }
    }
    image = shot
  }
}

// MARK: - Options and summary

struct OptionsSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @State private var showResetAlert = false
  let onSummary: () -> Void
  let onBackup: () -> Void
  let onRestore: () -> Void
  let onSettings: () -> Void
  let onMapsSettings: () -> Void
  let onMaps: () -> Void
  let onReset: () -> Void
  let onClose: () -> Void
  let pendingCount: Int
  let doneCount: Int
  let failedCount: Int
  @Binding var restrictArea: Bool
  let isLocked: Bool
  let onToggleLock: (Bool) -> Void
  let earnings: EarningsSummary

  var body: some View {
    NavigationStack {
      List {
        row("Summary & earnings", symbol: "chart.bar") { run(onSummary) }
        Section {
          Text(String(
            format: "Today: %d delivered · RM %.2f commission · RM %.2f COD",
            earnings.todayDelivered, earnings.todayCommission, earnings.todayCod
          )).font(.system(size: 13)).foregroundStyle(RP.accentText(scheme))
        }
        row("Open in Google Maps", symbol: "map") { run(onMaps) }
        row("Backup", symbol: "square.and.arrow.up") { run(onBackup) }
        row("Restore", symbol: "square.and.arrow.down") { run(onRestore) }
        row("AI settings", symbol: "key") { run(onSettings) }
        row("Maps settings", symbol: "map.circle") { run(onMapsSettings) }
        Section {
          Toggle("Restrict stops to current area", isOn: $restrictArea)
            .font(.system(size: 16))
          Text("Rejects locations more than 50 km from your current position. Leave off for test labels from other cities.")
            .font(.system(size: 13))
            .foregroundStyle(RP.secondary(scheme))
        }
        Section {
          Toggle("Lock route order", isOn: Binding(
            get: { isLocked },
            set: { onToggleLock($0) }
          ))
          .font(.system(size: 16))
          if isLocked {
            Text("Order locked. Optimize now will ask before changing it.")
              .font(.system(size: 13))
              .foregroundStyle(RP.accentText(scheme))
          }
        }
        Section {
          PrivacyNotice()
        }
        row("Reset route", symbol: "arrow.counterclockwise", destructive: true) { showResetAlert = true }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(RP.canvas(scheme))
      .navigationTitle("Route options")
      .toolbar { Button("Close") { dismiss(); onClose() } }
      .alert("Reset route?", isPresented: $showResetAlert) {
        Button("Cancel", role: .cancel) {}
        Button("Reset route", role: .destructive) {
          onReset()
          dismiss()
          onClose()
        }
      } message: {
        Text("Pending \(pendingCount) · Done \(doneCount) · Failed \(failedCount). The route will be archived and a new empty route started. The order lock is released.")
      }
    }
  }

  private func run(_ action: @escaping () -> Void) {
    dismiss()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: action)
  }

  private func row(_ title: String, symbol: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack {
        Image(systemName: symbol).frame(width: 26)
        Text(title)
        Spacer()
        Image(systemName: "chevron.right").foregroundStyle(RP.secondary(scheme))
      }
      .font(.system(size: 17))
      .foregroundStyle(destructive ? RP.error(scheme) : RP.text(scheme))
      .padding(.vertical, 6)
    }
    .buttonStyle(.plain)
  }
}

struct MapsBatchSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  let batches: [[StopRecord]]
  let pendingStops: [StopRecord]
  @Binding var index: Int
  let isLocked: Bool
  @Binding var originOverride: String
  let onMoveStop: (Int, Int) -> Void
  let onOpen: (Int) -> Void
  let onClose: () -> Void

  var body: some View {
    NavigationStack {
      VStack(alignment: .leading, spacing: RP.Space.lg) {
        if batches.indices.contains(index) {
          let current = batches[index]
          Text("BATCH \(index + 1) OF \(batches.count)")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(RP.accentText(scheme))
          Text(RP.Copy.mapsBatchTitle)
            .font(.system(size: 22, weight: .bold, design: .rounded))
          Text("\(batches.count) batches of up to 9 stops. Open each batch in turn.")
            .font(.system(size: 16))
            .foregroundStyle(RP.secondary(scheme))
          if index == 0 {
            TextField("Start from (blank = current GPS)", text: $originOverride)
              .font(.system(size: 16))
              .padding(.horizontal, 12)
              .padding(.vertical, 10)
              .background(RP.surface(scheme))
              .clipShape(RoundedRectangle(cornerRadius: RP.Space.inputRadius))
          }
          if isLocked {
            Text("Order locked — manual ↑/↓ still works here.")
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(RP.accentText(scheme))
          }
          HStack(spacing: 6) {
            ForEach(batches.indices, id: \.self) { i in
              Text("\(i + 1) · \(batches[i].count)")
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(i == index ? RP.accentFill(scheme) : RP.surfaceMuted(scheme))
                .foregroundStyle(i == index ? RP.onAccent(scheme) : RP.text(scheme))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
          }
          ScrollView {
            VStack(alignment: .leading, spacing: 8) {
              ForEach(current.indices, id: \.self) { local in
                let global = batches.prefix(index).reduce(0) { $0 + $1.count } + local
                HStack {
                  Text("\(global + 1). \(current[local].label.isEmpty ? current[local].address : current[local].label)")
                    .font(.system(size: 14))
                    .lineLimit(2)
                  Spacer()
                  Button("↑") { onMoveStop(global, -1) }
                    .disabled(global == 0)
                  Button("↓") { onMoveStop(global, 1) }
                    .disabled(global >= pendingStops.count - 1)
                }
              }
            }
          }
          .frame(maxHeight: 280)
          let unresolved = current.filter { $0.latitude == nil || $0.longitude == nil }.count
          if unresolved > 0 {
            Text("\(unresolved) stop(s) have no pin; 34000 is appended so Maps can locate them.")
              .font(.system(size: 12))
              .foregroundStyle(RP.secondary(scheme))
          }
          PrimaryButton(title: "Open batch \(index + 1)") { onOpen(index) }
          if index < batches.count - 1 {
            SecondaryButton(title: "Next batch") { index += 1 }
          } else {
            SecondaryButton(title: "Close") { dismiss(); onClose() }
          }
        } else {
          Text("No pending stops.").font(.system(size: 17))
          SecondaryButton(title: "Close") { dismiss(); onClose() }
        }
      }
      .padding(RP.Space.xl)
      .background(RP.canvas(scheme))
      .navigationTitle("Google Maps")
      .toolbar { Button("Close") { dismiss(); onClose() } }
    }
  }
}

struct SummaryView: View {
  @Environment(\.colorScheme) private var scheme
  let stops: [StopRecord]
  let earnings: EarningsSummary
  @Binding var commissionRate: Double
  let onClose: () -> Void
  @State private var rateText = ""

  var body: some View {
    NavigationStack {
      List {
        Section("Today") {
          summaryRow("Pending", count: stops.filter { $0.status == .pending }.count)
          summaryRow("Done", count: stops.filter { $0.status == .done }.count)
          summaryRow("Failed", count: stops.filter { $0.status == .failed }.count)
        }
        Section("Earnings") {
          summaryRow("Delivered today", value: "\(earnings.todayDelivered)")
          summaryRow("Commission today", value: String(format: "RM %.2f", earnings.todayCommission))
          summaryRow("COD today", value: String(format: "RM %.2f", earnings.todayCod))
          summaryRow("Commission this month", value: String(format: "RM %.2f", earnings.monthCommission))
          summaryRow("COD this month", value: String(format: "RM %.2f", earnings.monthCod))
          HStack {
            TextField("RM per delivered parcel", text: $rateText)
              .keyboardType(.decimalPad)
            Button("Save") {
              commissionRate = max(0, Double(rateText.replacingOccurrences(of: ",", with: ".")) ?? 0)
            }
          }
        }
        Section("Stops") {
          ForEach(stops) { stop in
            VStack(alignment: .leading) {
              Text(stop.label.isEmpty ? stop.address : stop.label).font(.system(size: 16))
              Text(stop.status.rawValue).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
            }
          }
        }
        Section("About") {
          PrivacyNotice()
          Text("Map data © OpenStreetMap contributors, available under ODbL.")
            .font(.system(size: 13))
            .foregroundStyle(RP.secondary(scheme))
        }
      }
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(RP.canvas(scheme))
      .navigationTitle("Summary")
      .toolbar { Button("Close") { onClose() } }
      .onAppear { rateText = commissionRate > 0 ? String(commissionRate) : "" }
    }
  }

  private func summaryRow(_ title: String, count: Int) -> some View {
    summaryRow(title, value: "\(count)")
  }

  private func summaryRow(_ title: String, value: String) -> some View {
    HStack { Text(title); Spacer(); Text(value).monospacedDigit() }
  }
}

struct BackupDocument: FileDocument {
  var data: Data
  static var readableContentTypes: [UTType] { [.json] }
  init(data: Data) { self.data = data }
  init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct PrivacyNotice: View {
  @Environment(\.colorScheme) private var scheme
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("All route data stays on this device")
        .font(.system(size: 15, weight: .semibold))
      Text("Label images, failed share text and reverse lookups may use network services when enabled.")
        .font(.system(size: 13))
        .foregroundStyle(RP.secondary(scheme))
    }
  }
}

struct ConsentSheet: View {
  @Environment(\.colorScheme) private var scheme
  let onAccept: () -> Void
  let onCancel: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: RP.Space.lg) {
      Text("Improve label reading?").font(.system(size: 22, weight: .bold, design: .rounded))
      PrivacyNotice()
      Text("If you use AI (lucif), label images and share text may be sent for reading. Addresses may also use Nominatim and OSRM for routing.")
        .font(.system(size: 15))
      Text("You can use on-device reading instead, with no key and no network.")
        .font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
      PrimaryButton(title: "Set AI key", action: onAccept)
      SecondaryButton(title: "Use device only") { onCancel() }
    }
    .padding(RP.Space.xl)
    .presentationDetents([.medium])
  }
}

// MARK: - Scan

struct ScanView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @Environment(\.modelContext) private var context
  @Query private var allStops: [StopRecord]
  @Query private var allRoutes: [RouteRecord]
  @State private var image: UIImage?
  @State private var bagMode = false
  @State private var bagMatchText = ""
  @State private var bagZoneText = ""
  @State private var bagMessage = "Point the camera at a parcel barcode"
  @State private var lastBarcode = ""
  @State private var lastBarcodeAt = Date.distantPast
  @State private var showPicker = false
  @State private var source: UIImagePickerController.SourceType = .camera
  @State private var name = ""
  @State private var address = ""
  @State private var postcode = ""
  @State private var phone = ""
  @State private var windowStart = ""
  @State private var windowEnd = ""
  @State private var trackingId = ""
  @State private var stopSource: String = StopSource.scan
  @State private var rawText = ""
  @State private var warnings: [String] = []
  @State private var sourceLabel = ""
  @State private var showSettings = false
  @State private var busy = false
  @State private var photoItems: [PhotosPickerItem] = []
  @State private var batchQueue: [UIImage] = []
  @State private var batchFailures = 0
  @State private var batchActive = false
  @State private var screenshotItems: [PhotosPickerItem] = []
  @State private var screenshotReview: [ScreenshotStop] = []
  @State private var showScreenshotReview = false
  @State private var progressText = ""
  let onSave: (StopFormValues) -> Void
  let onMessage: (String) -> Void
  let onConsent: () -> Void

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: RP.Space.lg) {
          if bagMode {
            ZStack(alignment: .center) {
              BagSortCameraView { raw in
                handleBagBarcode(raw)
              }
              .frame(height: 420)
              .clipShape(RoundedRectangle(cornerRadius: 20))
              VStack(spacing: 6) {
                if !bagMatchText.isEmpty {
                  Text(bagMatchText)
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .padding(20)
                    .background(RP.accentText(scheme).opacity(0.9))
                    .foregroundStyle(RP.canvas(scheme))
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                  if !bagZoneText.isEmpty {
                    Text(bagZoneText)
                      .font(.system(size: 22, weight: .bold))
                      .padding(.horizontal, 16).padding(.vertical, 6)
                      .background(RP.canvas(scheme).opacity(0.9))
                      .clipShape(Capsule())
                  }
                } else {
                  Text(bagMessage)
                    .font(.system(size: 16, weight: .semibold))
                    .padding(16)
                    .background(RP.surfaceMuted(scheme).opacity(0.9))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
              }
            }
            SecondaryButton(title: "Done sorting") { bagMode = false }
          } else if let image {
            Image(uiImage: image).resizable().scaledToFit()
              .frame(maxHeight: 240).clipShape(RoundedRectangle(cornerRadius: 20))
            if !sourceLabel.isEmpty {
              HStack {
                Image(systemName: sourceLabel == "Read by AI" ? "sparkles" : "iphone")
                Text(sourceLabel)
              }
              .font(.system(size: 14, weight: .semibold))
              .padding(.horizontal, 12).padding(.vertical, 7)
              .background(RP.surfaceMuted(scheme)).clipShape(Capsule())
            }
            field("Recipient", $name)
            field("Address", $address)
            field("Postcode", $postcode)
            field("Phone", $phone)
            field("Window start (HH:mm)", $windowStart)
            field("Window end (HH:mm)", $windowEnd)
            field("Tracking ID", $trackingId)
            SourcePicker(title: "Source", selection: $stopSource)
            TextField("Raw text", text: $rawText, axis: .vertical)
              .lineLimit(2...4)
              .font(.system(size: 17))
              .padding(.horizontal, 16)
              .padding(.vertical, 12)
              .background(RP.surface(scheme))
              .clipShape(RoundedRectangle(cornerRadius: RP.Space.inputRadius))
              .overlay(RoundedRectangle(cornerRadius: RP.Space.inputRadius).stroke(RP.divider(scheme), lineWidth: 1))
            if !warnings.isEmpty {
              Text(warnings.joined(separator: "; "))
                .font(.system(size: 14)).foregroundStyle(RP.error(scheme))
            }
            SecondaryButton(title: "Improve with AI") { improveWithAI() }
            PrimaryButton(title: "Save stop", systemImage: "checkmark") { save() }
            SecondaryButton(title: "Retake") { skipCurrent() }
          } else {
            Image(systemName: "camera.viewfinder").font(.system(size: 56))
              .foregroundStyle(RP.accentText(scheme))
            Text("Point the camera at a parcel label.")
              .font(.system(size: 17)).foregroundStyle(RP.secondary(scheme))
            PrimaryButton(title: "Take photo", systemImage: "camera") {
              source = .camera; showPicker = true
            }
            PhotosPicker(selection: $photoItems, matching: .images) {
              HStack {
                Image(systemName: "photo")
                Text("Choose from photo library")
              }
              .font(.system(size: 17)).foregroundStyle(RP.accentText(scheme))
            }
            PhotosPicker(selection: $screenshotItems, matching: .images) {
              HStack {
                Image(systemName: "list.bullet.rectangle")
                Text("Import list screenshot")
              }
              .font(.system(size: 17)).foregroundStyle(RP.accentText(scheme))
            }
          }
          Button("AI settings") { showSettings = true }
            .font(.system(size: 14)).foregroundStyle(RP.accentText(scheme))
          if busy {
            VStack(spacing: 8) {
              ProgressView()
              if !progressText.isEmpty {
                Text(progressText).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
              }
            }
          }
        }
        .padding(RP.Space.lg)
      }
      .navigationTitle(bagMode ? "Bag sort" : "Scan label")
      .toolbar {
        Button(bagMode ? "Label scan" : "Bag sort") {
          bagMode.toggle()
          bagMatchText = ""
          bagZoneText = ""
          bagMessage = "Point the camera at a parcel barcode"
        }
        Button("Close") { dismiss() }
      }
      .sheet(isPresented: $showPicker, onDismiss: { showPicker = false }) {
        ImagePicker(sourceType: source) { picked in
          image = picked
          Task { await read(picked) }
        }
        .id(source)
      }
      .sheet(isPresented: $showSettings) { AiSettingsView() }
      .onChange(of: photoItems) { _, items in
        Task { await loadBatch(items) }
      }
      .onChange(of: screenshotItems) { _, items in
        Task { await loadScreenshots(items) }
      }
      .sheet(isPresented: $showScreenshotReview) {
        ScreenshotReviewView(
          initial: screenshotReview,
          onAdd: { values in
            for item in values { onSave(item) }
            showScreenshotReview = false
            dismiss()
          },
          onCancel: { showScreenshotReview = false }
        )
      }
    }
  }

  private func handleBagBarcode(_ raw: String) {
    let awb = raw.range(of: #"(?i)\b(?:SPXMY|MY)[A-Z0-9]{8,}\b"#, options: .regularExpression)
      .map { String(raw[$0]) } ?? raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !awb.isEmpty else { return }
    let now = Date()
    if awb == lastBarcode, now.timeIntervalSince(lastBarcodeAt) < 1.5 { return }
    lastBarcode = awb
    lastBarcodeAt = now
    guard let activeId = allRoutes.first(where: { $0.active })?.id else { return }
    let routeStops = allStops.filter { $0.route?.id == activeId }
    let zones = ZoneAssigner.assign(routeStops)
    let found = DuplicateDetection.existing(for: awb, in: routeStops)
    if let found {
      let pending = routeStops.filter { $0.status == .pending }
      let ordered = pending.sorted { $0.orderIndex < $1.orderIndex }
      let sequence = ordered.firstIndex(where: { $0.id == found.id }).map { $0 + 1 } ?? (found.orderIndex + 1)
      bagMatchText = "STOP #\(sequence)"
      let zone = found.zone.isEmpty ? (zones[found.id] ?? "") : found.zone
      bagZoneText = zone.isEmpty ? "" : "Zone \(zone)"
      bagMessage = ""
      UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    } else {
      bagMatchText = ""
      bagZoneText = ""
      bagMessage = "Not on this route"
    }
  }

  private func field(_ title: String, _ value: Binding<String>) -> some View {
    TextField(title, text: value)
      .font(.system(size: 17))
      .padding(.horizontal, 16)
      .frame(height: RP.Space.controlHeight)
      .background(RP.surface(scheme))
      .clipShape(RoundedRectangle(cornerRadius: RP.Space.inputRadius))
      .overlay(RoundedRectangle(cornerRadius: RP.Space.inputRadius).stroke(RP.divider(scheme), lineWidth: 1))
  }

  private func read(_ image: UIImage) async {
    busy = true
    let cloudFirst = ReadingOrder.useCloudFirst(ReadingOrder.mode)
    let canUseCloud = !KeychainStore.read(key: "lucif_api_key").isEmpty && CloudConsent.granted
    if cloudFirst && canUseCloud,
       let result = try? await LucifClient.fields(from: image) {
      apply(result)
      sourceLabel = "Read by AI"
      busy = false
      return
    }
    let onDevice = await DeviceOCR.fields(from: image)
    let usable = !onDevice.name.isEmpty || !onDevice.address.isEmpty
    if !cloudFirst && !usable && canUseCloud,
       let result = try? await LucifClient.fields(from: image) {
      apply(result)
      sourceLabel = "Read by AI"
      busy = false
      return
    }
    apply(onDevice)
    sourceLabel = "Read on device"
    if onDevice.warnings.isEmpty { warnings = ["Read on device — check the details"] }
    busy = false
  }

  private func loadScreenshots(_ items: [PhotosPickerItem]) async {
    guard !items.isEmpty else { return }
    guard !KeychainStore.read(key: "lucif_api_key").isEmpty, CloudConsent.granted else {
      onConsent()
      showSettings = true
      return
    }
    busy = true
    var collected: [ScreenshotStop] = []
    var failures = 0
    for (index, item) in items.enumerated() {
      await MainActor.run { progressText = "Reading \(index + 1) of \(items.count)" }
      guard let data = try? await item.loadTransferable(type: Data.self),
            let image = UIImage(data: data),
            let rows = try? await LucifClient.stops(fromScreenshot: image) else {
        failures += 1
        continue
      }
      collected.append(contentsOf: rows.filter { ScreenshotListParser.isValidAwb($0.trackingId) })
    }
    busy = false
    progressText = ""
    screenshotItems = []
    if collected.isEmpty {
      onMessage(failures == 0 ? "No stops found in the screenshots" : "Could not read the screenshots")
      return
    }
    screenshotReview = collected
    showScreenshotReview = true
  }

  private func loadBatch(_ items: [PhotosPickerItem]) async {
    guard !items.isEmpty else { return }
    guard !KeychainStore.read(key: "lucif_api_key").isEmpty, CloudConsent.granted else {
      onConsent()
      showSettings = true
      return
    }
    var images: [UIImage] = []
    for (index, item) in items.enumerated() {
      await MainActor.run { progressText = "Loading \(index + 1) of \(items.count)" }
      if let data = try? await item.loadTransferable(type: Data.self),
         let loaded = UIImage(data: data) {
        images.append(loaded)
      }
    }
    await MainActor.run {
      progressText = ""
      photoItems = []
      guard !images.isEmpty else {
        onMessage("No photos could be loaded")
        return
      }
      batchQueue = images
      batchFailures = 0
      batchActive = true
      processNextBatchItem()
    }
  }

  private func processNextBatchItem() {
    guard batchActive else { return }
    guard let next = batchQueue.first else {
      let failures = batchFailures
      batchActive = false
      batchFailures = 0
      batchQueue = []
      image = nil
      busy = false
      progressText = ""
      onMessage(failures == 0 ? "Batch complete" : "Batch complete — \(failures) failed")
      return
    }
    batchQueue.removeFirst()
    busy = true
    Task {
      defer { busy = false }
      if let result = try? await LucifClient.fields(from: next) {
        await MainActor.run {
          image = next
          apply(result)
          sourceLabel = "Read by AI"
        }
      } else {
        batchFailures += 1
        await MainActor.run { processNextBatchItem() }
      }
    }
  }

  private func skipCurrent() {
    if batchActive {
      processNextBatchItem()
    } else {
      image = nil
    }
  }

  private func improveWithAI() {
    guard let image else { return }
    guard !KeychainStore.read(key: "lucif_api_key").isEmpty, CloudConsent.granted else {
      onConsent()
      showSettings = true
      return
    }
    busy = true
    Task {
      defer { busy = false }
      if let result = try? await LucifClient.fields(from: image) {
        apply(result)
        sourceLabel = "Read by AI"
        onMessage("Improved with AI")
      } else {
        onMessage("AI could not read the label — kept current details")
      }
    }
  }

  private func apply(_ result: LabelParser.Result) {
    name = result.name
    address = result.address
    postcode = result.postcode
    phone = result.phone
    warnings = result.warnings
  }

  private func save() {
    guard !address.trimmingCharacters(in: .whitespaces).isEmpty else {
      onMessage("Address is required")
      return
    }
    onSave(StopFormValues(
      address: address,
      label: name,
      recipient: name,
      phone: phone,
      postcode: postcode,
      windowStart: windowStart,
      windowEnd: windowEnd,
      trackingId: trackingId,
      source: stopSource,
      rawText: rawText
    ))
    if batchActive {
      processNextBatchItem()
    } else {
      dismiss()
    }
  }
}

private struct ScreenshotDraft: Identifiable {
  let id = UUID()
  var stop: ScreenshotStop
  var included = true
}

struct ScreenshotReviewView: View {
  @Environment(\.colorScheme) private var scheme
  @State private var drafts: [ScreenshotDraft]
  let onAdd: ([StopFormValues]) -> Void
  let onCancel: () -> Void

  init(
    initial: [ScreenshotStop],
    onAdd: @escaping ([StopFormValues]) -> Void,
    onCancel: @escaping () -> Void
  ) {
    _drafts = State(initialValue: initial.map { ScreenshotDraft(stop: $0) })
    self.onAdd = onAdd
    self.onCancel = onCancel
  }

  private var selectedCount: Int {
    return drafts.filter { $0.included && !$0.stop.address.trimmingCharacters(in: .whitespaces).isEmpty }.count
  }

  var body: some View {
    NavigationStack {
      List {
        ForEach($drafts) { $draft in
          VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $draft.included) { Text("Include stop") }
            TextField("Recipient", text: $draft.stop.name)
            TextField("Address", text: $draft.stop.address)
            HStack {
              TextField("Postcode", text: $draft.stop.postcode)
              TextField("Tracking ID", text: $draft.stop.trackingId)
            }
          }
          .padding(.vertical, 4)
        }
      }
      .navigationTitle("Review stops")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { onCancel() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Add \(selectedCount)") {
            onAdd(drafts.filter { $0.included }.map { draft in
              StopFormValues(
                address: draft.stop.address,
                label: draft.stop.name,
                recipient: draft.stop.name,
                postcode: draft.stop.postcode,
                trackingId: draft.stop.trackingId,
                source: StopSource.lucif,
                rawText: draft.stop.name
              )
            })
          }
          .disabled(selectedCount == 0)
        }
      }
    }
  }
}

struct AiSettingsView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @State private var key = ""
  @State private var mode = ReadingOrder.mode
  var body: some View {
    NavigationStack {
      Form {
        SecureField("lucif.ai API key", text: $key)
        Picker("Reading order", selection: $mode) {
          Text("On-device first").tag(ReadingOrder.onDevice)
          Text("AI first").tag(ReadingOrder.ai)
        }
        Text("Stored in the iOS Keychain. Sending a label uses lucif.ai; addresses may use Nominatim and OSRM.")
          .font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
        PrivacyNotice()
        Button("Save") {
          KeychainStore.save(key, key: "lucif_api_key")
          ReadingOrder.save(mode)
          CloudConsent.grant()
          dismiss()
        }
      }
      .scrollContentBackground(.hidden)
      .background(RP.canvas(scheme))
      .navigationTitle("AI settings")
      .toolbar { Button("Cancel") { dismiss() } }
      .onAppear {
        key = KeychainStore.read(key: "lucif_api_key")
        mode = ReadingOrder.mode
      }
    }
  }
}

struct MapsSettingsView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @Environment(\.modelContext) private var context
  @Query private var cachedEntries: [GeocodeCacheEntry]
  @State private var key = ""
  @State private var status = ""

  var body: some View {
    NavigationStack {
      Form {
        SecureField("TomTom API key", text: $key)
        Text("Free key from developer.tomtom.com. Stored in the iOS Keychain and used only when the local address index has no match. Leave blank to stay offline-first.")
          .font(.system(size: 14))
          .foregroundStyle(RP.secondary(scheme))
        PrivacyNotice()
        Button("Save") {
          KeychainStore.save(key, key: "tomtom_api_key")
          dismiss()
        }
        if !key.isEmpty {
          Button("Clear key") {
            KeychainStore.save("", key: "tomtom_api_key")
            key = ""
          }
          .foregroundStyle(RP.error(scheme))
        }

        Section("Offline address index") {
          Text("\(LocalAddressIndex.shared.count) local addresses for Taiping, Kamunting and Simpang. Checked weekly; about 400 KB when updated.")
            .font(.system(size: 14))
            .foregroundStyle(RP.secondary(scheme))
          Button("Check for updates") {
            Task {
              let updated = await LocalAddressIndex.shared.refreshIfNeeded(force: true)
              status = updated ? "Address index updated." : "Already up to date."
            }
          }
          Button("Clear geocode cache (\(cachedEntries.count))") {
            for entry in cachedEntries { context.delete(entry) }
            status = "Geocode cache cleared."
          }
          .foregroundStyle(RP.error(scheme))
          if !status.isEmpty {
            Text(status).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
          }
          Text("Map data © OpenStreetMap contributors, available under ODbL.")
            .font(.system(size: 13))
            .foregroundStyle(RP.secondary(scheme))
        }
      }
      .scrollContentBackground(.hidden)
      .background(RP.canvas(scheme))
      .navigationTitle("Maps settings")
      .toolbar { Button("Cancel") { dismiss() } }
      .onAppear { key = KeychainStore.read(key: "tomtom_api_key") }
    }
  }
}

struct BagSortCameraView: UIViewRepresentable {
  let onBarcode: (String) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(onBarcode: onBarcode) }

  func makeUIView(context: Context) -> UIView {
    let view = UIView(frame: .zero)
    let session = AVCaptureSession()
    session.sessionPreset = .high
    guard let device = AVCaptureDevice.default(for: .video),
          let input = try? AVCaptureDeviceInput(device: device),
          session.canAddInput(input) else { return view }
    session.addInput(input)
    let output = AVCaptureMetadataOutput()
    guard session.canAddOutput(output) else { return view }
    session.addOutput(output)
    output.setMetadataObjectsDelegate(context.coordinator, queue: DispatchQueue.main)
    output.metadataObjectTypes = [.ean13, .ean8, .code128, .code39, .qr, .pdf417]
    let preview = AVCaptureVideoPreviewLayer(session: session)
    preview.videoGravity = .resizeAspectFill
    preview.frame = .zero
    view.layer.addSublayer(preview)
    context.coordinator.session = session
    context.coordinator.preview = preview
    DispatchQueue.global(qos: .userInitiated).async { session.startRunning() }
    return view
  }

  func updateUIView(_ uiView: UIView, context: Context) {
    context.coordinator.onBarcode = onBarcode
    if let preview = context.coordinator.preview {
      preview.frame = uiView.bounds
    }
  }

  static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
    coordinator.session?.stopRunning()
  }

  final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
    var onBarcode: (String) -> Void
    var session: AVCaptureSession?
    var preview: AVCaptureVideoPreviewLayer?

    init(onBarcode: @escaping (String) -> Void) { self.onBarcode = onBarcode }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
      guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
            let value = object.stringValue else { return }
      onBarcode(value)
    }
  }
}

struct ImagePicker: UIViewControllerRepresentable {
  let sourceType: UIImagePickerController.SourceType
  let completion: (UIImage) -> Void

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.sourceType = sourceType
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

  func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }

  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let completion: (UIImage) -> Void
    init(completion: @escaping (UIImage) -> Void) { self.completion = completion }
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
      if let chosen = info[.originalImage] as? UIImage { completion(chosen) }
      picker.dismiss(animated: true)
    }
  }
}

// MARK: - Add and detail

struct AddStopView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @State private var address: String
  @State private var label: String
  @State private var recipient: String
  @State private var phone: String
  @State private var windowStart: String
  @State private var windowEnd: String
  @State private var trackingId: String
  @State private var source: String
  @State private var rawText: String
  let failureReason: String
  let sourceBadge: String
  let save: (StopFormValues) -> Void

  init(
    initial: StopFormValues? = nil,
    failureReason: String = "",
    sourceBadge: String = "",
    save: @escaping (StopFormValues) -> Void
  ) {
    self.failureReason = failureReason
    self.sourceBadge = sourceBadge
    self.save = save
    _address = State(initialValue: initial?.address ?? "")
    _label = State(initialValue: initial?.label ?? "")
    _recipient = State(initialValue: initial?.recipient ?? "")
    _phone = State(initialValue: initial?.phone ?? "")
    _windowStart = State(initialValue: initial?.windowStart ?? "")
    _windowEnd = State(initialValue: initial?.windowEnd ?? "")
    _trackingId = State(initialValue: initial?.trackingId ?? "")
    _source = State(initialValue: initial?.source ?? StopSource.manual)
    _rawText = State(initialValue: initial?.rawText ?? "")
  }

  var body: some View {
    NavigationStack {
      Form {
        if !sourceBadge.isEmpty {
          Text("Source: \(sourceBadge)")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(RP.accentText(scheme))
            .accessibilityIdentifier("share-source-badge")
        }
        if !failureReason.isEmpty {
          Text("This link could not be read: \(failureReason)")
            .font(.system(size: 14))
            .foregroundStyle(RP.error(scheme))
            .accessibilityIdentifier("share-failure-reason")
        }
        TextField("Address", text: $address)
          .accessibilityIdentifier("add-stop-address")
        TextField("Label", text: $label)
          .accessibilityIdentifier("add-stop-label")
        TextField("Recipient", text: $recipient)
          .accessibilityIdentifier("add-stop-recipient")
        TextField("Phone", text: $phone)
          .accessibilityIdentifier("add-stop-phone")
        TextField("Window start (HH:mm)", text: $windowStart)
          .accessibilityIdentifier("add-stop-window-start")
        TextField("Window end (HH:mm)", text: $windowEnd)
          .accessibilityIdentifier("add-stop-window-end")
        TextField("Tracking ID", text: $trackingId)
          .accessibilityIdentifier("add-stop-tracking-id")
        SourcePicker(title: "Source", selection: $source)
        TextField("Raw text", text: $rawText, axis: .vertical)
          .lineLimit(2...4)
          .accessibilityIdentifier("add-stop-raw-text")
        Button("Add stop") {
          save(StopFormValues(
            address: address,
            label: label,
            recipient: recipient,
            phone: phone,
            windowStart: windowStart,
            windowEnd: windowEnd,
            trackingId: trackingId,
            source: source,
            rawText: rawText
          ))
        }
        .accessibilityIdentifier("add-stop-save")
      }
      .scrollContentBackground(.hidden)
      .background(RP.canvas(scheme))
      .navigationTitle("Add stop")
      .toolbar { Button("Cancel") { dismiss() } }
    }
  }
}

struct StopDetailSheet: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.modelContext) private var context
  @State private var podPickerItem: PhotosPickerItem?
  @State private var showPodCamera = false
  @State private var podImage: UIImage?
  let stop: StopRecord
  let onNavigate: () -> Void
  let onReorder: (Int) -> Void
  let isLocked: Bool
  let onClose: () -> Void

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: RP.Space.lg) {
          VStack(alignment: .leading, spacing: 4) {
            Text(stop.label.isEmpty ? stop.address : stop.label)
              .font(.system(size: 22, weight: .bold, design: .rounded))
            Text(stop.address).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
            StatusPill(status: stop.status)
          }
          .frame(maxWidth: .infinity, alignment: .leading)

          VStack(spacing: 8) {
            detailField("Zone letter (A–Z)", Binding(get: { stop.zone }, set: { stop.zone = $0.uppercased() }))
            detailField("COD (RM)", Binding(
              get: { stop.codAmount > 0 ? String(stop.codAmount) : "" },
              set: { stop.codAmount = max(0, Double($0.replacingOccurrences(of: ",", with: ".")) ?? 0) }
            ))
            detailField("Recipient", Binding(get: { stop.recipient }, set: { stop.recipient = $0 }))
            detailField("Phone", Binding(get: { stop.phone }, set: { stop.phone = $0 }))
            detailField("Address", Binding(get: { stop.address }, set: { stop.address = $0 }))
            detailField("Window start (HH:mm)", Binding(get: { stop.windowStart }, set: { stop.windowStart = $0 }))
            detailField("Window end (HH:mm)", Binding(get: { stop.windowEnd }, set: { stop.windowEnd = $0 }))
            detailField("Notes", Binding(get: { stop.notes }, set: { stop.notes = $0 }))
          }

          VStack(spacing: 8) {
            Text("Optional proof of delivery photo").font(.system(size: 14, weight: .semibold))
            if let photo = podImage {
              Image(uiImage: photo).resizable().scaledToFit()
                .frame(maxHeight: 180).clipShape(RoundedRectangle(cornerRadius: 12))
              Button("Remove photo") {
                PodStore.delete(stop.podPath)
                stop.podPath = ""
                podImage = nil
              }.font(.system(size: 14)).foregroundStyle(RP.error(scheme))
            }
            HStack(spacing: 8) {
              Button("Camera") { showPodCamera = true }
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(RP.accentText(scheme))
              PhotosPicker(selection: $podPickerItem, matching: .images) {
                Text("Gallery").font(.system(size: 15, weight: .semibold)).foregroundStyle(RP.accentText(scheme))
              }
            }
            Text("Stored locally only. Deleted with the stop after 7 days.")
              .font(.system(size: 12)).foregroundStyle(RP.secondary(scheme))
          }

          VStack(spacing: 8) {
            PrimaryButton(title: "Done", systemImage: "checkmark") {
              stop.status = .done
              stop.completedAt = Date()
              NotificationScheduler.cancel(stopID: stop.id)
              onClose()
            }
            SecondaryButton(title: "Save changes") {
              if !stop.windowStart.isEmpty {
                NotificationScheduler.schedule(
                  label: stop.label.isEmpty ? stop.address : stop.label,
                  windowStart: stop.windowStart,
                  stopID: stop.id
                )
              }
              onClose()
            }
            SecondaryButton(title: "Failed") { stop.status = .failed; stop.failureReason = .notHome; onClose() }
            SecondaryButton(title: "Navigate") { onNavigate() }
          }

          if isLocked {
            Text("Unlock route order to pin or reorder this stop.")
              .font(.system(size: 14))
              .foregroundStyle(RP.secondary(scheme))
          } else {
            SecondaryButton(title: stop.pinned ? "Unpin stop" : "Pin stop") { stop.pinned.toggle() }
            HStack(spacing: 8) {
              SecondaryButton(title: "Move up") { onReorder(-1) }
              SecondaryButton(title: "Move down") { onReorder(1) }
            }
          }

          if stop.latitude == nil || stop.longitude == nil {
            Text(RP.Copy.unresolved).font(.system(size: 14)).foregroundStyle(RP.error(scheme))
          }
        }
        .padding(RP.Space.lg)
      }
      .background(RP.canvas(scheme))
      .navigationTitle("Stop details")
      .toolbar { Button("Close") { onClose() } }
      .onAppear { podImage = PodStore.load(stop.podPath) }
      .onChange(of: podPickerItem) { _, item in
        guard let item else { return }
        Task {
          if let data = try? await item.loadTransferable(type: Data.self),
             let image = UIImage(data: data),
             let path = PodStore.save(image, stopId: stop.id) {
            PodStore.delete(stop.podPath)
            stop.podPath = path
            podImage = image
          }
          podPickerItem = nil
        }
      }
      .sheet(isPresented: $showPodCamera) {
        ImagePicker(sourceType: .camera) { picked in
          if let path = PodStore.save(picked, stopId: stop.id) {
            PodStore.delete(stop.podPath)
            stop.podPath = path
            podImage = picked
          }
        }
      }
    }
  }

  @ViewBuilder
  private func detailField(_ title: String, _ value: Binding<String>) -> some View {
    TextField(title, text: value)
      .font(.system(size: 17))
      .padding(.horizontal, 16)
      .frame(height: RP.Space.controlHeight)
      .background(RP.surface(scheme))
      .clipShape(RoundedRectangle(cornerRadius: RP.Space.inputRadius))
  }
}

// MARK: - Map

struct MapScreen: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.modelContext) private var context
  let stops: [StopRecord]
  @State private var route: RoutePath?
  @State private var recenter = false

  var body: some View {
    ZStack(alignment: .bottom) {
      MapViewRepresentable(
        stops: stops,
        route: route,
        recenter: recenter,
        onMove: { id, lat, lon in
          if let stop = stops.first(where: { $0.id == id }) {
            stop.latitude = lat
            stop.longitude = lon
            try? context.save()
          }
        },
      )
        .ignoresSafeArea(edges: [.top, .horizontal])
      VStack(spacing: 10) {
        HStack(spacing: 16) {
          stat("\(route.map { String(format: "%.1f", $0.distanceKm) } ?? "—")", "km")
          stat("\(route.map { String(format: "%.0f", $0.durationMin) } ?? "—")", "min")
          stat("\(stops.count)", "stops")
        }
        HStack(spacing: 8) {
          SecondaryButton(title: "Recalculate") { Task { await loadRoute() } }
          SecondaryButton(title: "Recenter") { recenter.toggle() }
        }
      }
      .padding(RP.Space.lg)
      .background(GlassBackground(tint: RP.charcoal(scheme)))
      .clipShape(RoundedRectangle(cornerRadius: RP.Space.cardRadius))
      .padding(.horizontal, RP.Space.lg)
      .padding(.bottom, 12)
    }
    .task { await loadRoute() }
  }

  private func stat(_ value: String, _ unit: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 3) {
      Text(value).font(.system(size: 17, weight: .bold)).monospacedDigit()
      Text(unit).font(.system(size: 14)).foregroundStyle(RP.secondary(scheme))
    }
  }

  private func loadRoute() async {
    let coords = stops.compactMap { stop -> (Double, Double)? in
      guard let lat = stop.latitude, let lon = stop.longitude else { return nil }
      return (lat, lon)
    }
    guard let origin = LocationProvider.shared.current() ?? coords.first, !coords.isEmpty else { return }
    var road: RoutePath?
    if TomTomClient.hasKey { road = await TomTomClient.route(origin: origin, stops: coords) }
    if road == nil { road = await Osrm.route(origin: origin, stops: coords) }
    route = road ?? RoutePath(points: [origin] + coords)
  }
}

private final class StopAnnotation: NSObject, MKAnnotation {
  let stopId: String
  var coordinate: CLLocationCoordinate2D
  var title: String?

  init(stopId: String, coordinate: CLLocationCoordinate2D, title: String) {
    self.stopId = stopId
    self.coordinate = coordinate
    self.title = title
  }
}

struct MapViewRepresentable: UIViewRepresentable {
  let stops: [StopRecord]
  let route: RoutePath?
  let recenter: Bool
  let onMove: (String, Double, Double) -> Void

  func makeUIView(context: Context) -> MKMapView {
    let map = MKMapView()
    map.delegate = context.coordinator
    map.showsUserLocation = true
    return map
  }

  func updateUIView(_ map: MKMapView, context: Context) {
    map.removeAnnotations(map.annotations)
    map.removeOverlays(map.overlays)
    for (index, stop) in stops.enumerated() {
      guard let lat = stop.latitude, let lon = stop.longitude else { continue }
      let annotation = StopAnnotation(
        stopId: stop.id,
        coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
        title: "\(index + 1). \(stop.label.isEmpty ? stop.address : stop.label)",
      )
      map.addAnnotation(annotation)
    }
    if let route, route.points.count >= 2 {
      let coordinates = route.points.map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }
      map.addOverlay(MKPolyline(coordinates: coordinates, count: coordinates.count))
    }
    if recenter, let location = map.userLocation.location {
      let region = MKCoordinateRegion(
        center: location.coordinate,
        latitudinalMeters: 3000,
        longitudinalMeters: 3000
      )
      map.setRegion(region, animated: true)
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator(onMove: onMove) }

  final class Coordinator: NSObject, MKMapViewDelegate {
    let onMove: (String, Double, Double) -> Void
    init(onMove: @escaping (String, Double, Double) -> Void) { self.onMove = onMove }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
      guard let stopAnnotation = annotation as? StopAnnotation else { return nil }
      let view = MKPinAnnotationView(annotation: annotation, reuseIdentifier: "StopPin")
      view.canShowCallout = true
      view.isDraggable = true
      view.pinTintColor = UIColor(red: 0.76, green: 0.25, blue: 0.05, alpha: 1)
      _ = stopAnnotation
      return view
    }

    func mapView(_ mapView: MKMapView, annotationView view: MKAnnotationView,
                 didChange newState: MKAnnotationView.DragState, fromOldState oldState: MKAnnotationView.DragState) {
      guard newState == .ending, let stop = view.annotation as? StopAnnotation else { return }
      onMove(stop.stopId, stop.coordinate.latitude, stop.coordinate.longitude)
    }

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
      if let polyline = overlay as? MKPolyline {
        let renderer = MKPolylineRenderer(polyline: polyline)
        renderer.strokeColor = UIColor(red: 0.76, green: 0.25, blue: 0.05, alpha: 1)
        renderer.lineWidth = 5
        return renderer
      }
      return MKOverlayRenderer(overlay: overlay)
    }
  }
}
