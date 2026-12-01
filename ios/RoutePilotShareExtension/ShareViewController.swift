import UIKit

final class ShareViewController: UIViewController, NSExtensionRequestHandling {
  // The share UI is processed in viewDidAppear so the handoff sheet is visible.
  func beginRequest(with context: NSExtensionContext) {}

  private let textType = "public.plain-text"
  private let urlType = "public.url"
  private var processed = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor(red: 0.15, green: 0.15, blue: 0.14, alpha: 1)
    let label = UILabel()
    label.translatesAutoresizingMaskIntoConstraints = false
    label.text = "Adding to RoutePilot…"
    label.textColor = .white
    label.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
    label.textAlignment = .center
    view.addSubview(label)
    NSLayoutConstraint.activate([
      label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      label.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
      label.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20),
    ])
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !processed else { return }
    processed = true
    Task {
      let text = await readSharedText()
      let draft = await makeDraft(from: text)
      await MainActor.run { handoff(draft) }
    }
  }

  private func readSharedText() async -> String {
    guard let items = extensionContext?.inputItems as? [NSExtensionItem] else { return "" }
    let providers = items.flatMap { $0.attachments ?? [] }
    for provider in providers where provider.hasItemConformingToTypeIdentifier(textType) {
      if let text = await loadText(provider, type: textType), !text.isEmpty { return text }
    }
    for provider in providers where provider.hasItemConformingToTypeIdentifier(urlType) {
      if let text = await loadText(provider, type: urlType), !text.isEmpty { return text }
    }
    return ""
  }

  private func loadText(_ provider: NSItemProvider, type: String) async -> String? {
    return await withCheckedContinuation { continuation in
      provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
        if let value = item as? String {
          continuation.resume(returning: value)
        } else if let url = item as? URL {
          continuation.resume(returning: url.absoluteString)
        } else {
          continuation.resume(returning: nil)
        }
      }
    }
  }

  private func makeDraft(from text: String) async -> StopDraft {
    let source = text.lowercased().hasPrefix("geo:") ? "geo" : "share"
    switch MapsLinkParser.parse(text) {
    case .ready(var draft):
      draft.rawText = DraftHandoff.capped(text)
      return draft
    case .failed(let reason, let rawText):
      return StopDraft(
        rawText: DraftHandoff.capped(rawText),
        failureReason: reason,
        source: source
      )
    case .needsResolution(let shortURL, let originalRawText):
      if let resolvedURL = await ShortLinkResolve.resolve(shortURL) {
        switch MapsLinkParser.parse(resolvedURL) {
        case .ready(var draft):
          draft.rawText = DraftHandoff.capped(originalRawText)
          return draft
        case .failed(let reason, _):
          return StopDraft(
            rawText: DraftHandoff.capped(originalRawText),
            failureReason: reason,
            source: source,
            shortURL: DraftHandoff.capped(shortURL)
          )
        case .needsResolution:
          break
        }
      }
      // Offline: hand back the original URL so the host app can retry when online.
      return StopDraft(
        rawText: DraftHandoff.capped(originalRawText),
        failureReason: "Short link could not be resolved",
        source: source,
        shortURL: DraftHandoff.capped(shortURL)
      )
    }
  }

  private func handoff(_ draft: StopDraft) {
    let context = extensionContext
    guard let url = DraftHandoff.url(from: draft) else {
      context?.completeRequest(returningItems: nil, completionHandler: nil)
      return
    }
    var completed = false
    let complete = { [weak self] in
      guard let self, !completed else { return }
      completed = true
      self.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
    context?.open(url) { _ in complete() }
    // The open completion is not guaranteed to fire; never leave the share sheet hanging.
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { complete() }
  }
}

private enum ShortLinkResolve {
  static func resolve(_ urlString: String) async -> String? {
    guard let url = URL(string: urlString) else { return nil }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
    request.setValue("RoutePilot/2.1 (share extension)", forHTTPHeaderField: "User-Agent")
    do {
      let (_, response) = try await URLSession.shared.data(for: request)
      return response.url?.absoluteString
    } catch {
      return nil
    }
  }
}
