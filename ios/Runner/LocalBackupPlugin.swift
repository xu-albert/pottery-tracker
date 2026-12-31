import Flutter
import UIKit
import UniformTypeIdentifiers

/// Native iOS bridge for Portable Backup Archive export/import (Files / iCloud
/// Drive via UIDocumentPickerViewController) and the opt-in local-only iCloud
/// Drive journal vault (`iCloud.com.albertxu.potterytracker`) coordinated with
/// `NSFileCoordinator`.
final class LocalBackupPlugin: NSObject, FlutterPlugin, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
  static let channelName = "com.albertxu.potterytracker/local_backup"
  static let containerIdentifier = "iCloud.com.albertxu.potterytracker"
  static let vaultFolderName = "PotterJournalVault"

  private var pendingPickerResult: FlutterResult?
  private var isImportMode = false

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = LocalBackupPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "exportArchiveToPicker":
      guard let args = call.arguments as? [String: Any],
            let tempZipPath = args["tempZipPath"] as? String else {
        result(FlutterError(code: "invalid_args", message: "Missing tempZipPath", details: nil))
        return
      }
      presentExportPicker(tempZipPath: tempZipPath, result: result)

    case "pickArchiveToImport":
      presentImportPicker(result: result)

    case "isICloudAvailable":
      DispatchQueue.global(qos: .userInitiated).async {
        let info = self.checkICloudAvailability()
        DispatchQueue.main.async { result(info) }
      }

    case "writeICloudVaultFile":
      guard let args = call.arguments as? [String: Any],
            let relativePath = args["relativePath"] as? String,
            let typedData = args["bytes"] as? FlutterStandardTypedData else {
        result(FlutterError(code: "invalid_args", message: "Missing vault write arguments", details: nil))
        return
      }
      DispatchQueue.global(qos: .utility).async {
        do {
          try self.writeVaultFile(relativePath: relativePath, data: typedData.data)
          DispatchQueue.main.async { result(nil) }
        } catch let err as NSError {
          DispatchQueue.main.async { result(self.mapError(err)) }
        }
      }

    case "readICloudVaultFile":
      guard let args = call.arguments as? [String: Any],
            let relativePath = args["relativePath"] as? String else {
        result(FlutterError(code: "invalid_args", message: "Missing relativePath", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          if let data = try self.readVaultFile(relativePath: relativePath) {
            DispatchQueue.main.async { result(FlutterStandardTypedData(bytes: data)) }
          } else {
            DispatchQueue.main.async { result(nil) }
          }
        } catch let err as NSError {
          DispatchQueue.main.async { result(self.mapError(err)) }
        }
      }

    case "listICloudVaultFiles":
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let files = try self.listVaultFiles()
          DispatchQueue.main.async { result(files) }
        } catch let err as NSError {
          DispatchQueue.main.async { result(self.mapError(err)) }
        }
      }

    case "deleteICloudVaultFile":
      guard let args = call.arguments as? [String: Any],
            let relativePath = args["relativePath"] as? String else {
        result(FlutterError(code: "invalid_args", message: "Missing relativePath", details: nil))
        return
      }
      DispatchQueue.global(qos: .utility).async {
        do {
          try self.deleteVaultFile(relativePath: relativePath)
          DispatchQueue.main.async { result(nil) }
        } catch let err as NSError {
          DispatchQueue.main.async { result(self.mapError(err)) }
        }
      }

    case "deleteICloudVaultAll":
      DispatchQueue.global(qos: .utility).async {
        do {
          try self.deleteVaultAll()
          DispatchQueue.main.async { result(nil) }
        } catch let err as NSError {
          DispatchQueue.main.async { result(self.mapError(err)) }
        }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Document Picker

  private func topViewController() -> UIViewController? {
    let activeScenes = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive }
    let keyWindow = activeScenes
      .flatMap { $0.windows }
      .first(where: { $0.isKeyWindow })
      ?? activeScenes.first?.windows.first
    var current = keyWindow?.rootViewController
    while let presented = current?.presentedViewController {
      current = presented
    }
    return current
  }

  private func presentExportPicker(tempZipPath: String, result: @escaping FlutterResult) {
    guard pendingPickerResult == nil else {
      result(FlutterError(code: "busy", message: "A picker is already open", details: nil))
      return
    }
    guard let presenter = topViewController() else {
      result(FlutterError(code: "no_presenter", message: "No active view controller", details: nil))
      return
    }
    let fileURL = URL(fileURLWithPath: tempZipPath)
    pendingPickerResult = result
    isImportMode = false
    let picker = UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
    picker.delegate = self
    picker.presentationController?.delegate = self
    presenter.present(picker, animated: true)
  }

  private func presentImportPicker(result: @escaping FlutterResult) {
    guard pendingPickerResult == nil else {
      result(FlutterError(code: "busy", message: "A picker is already open", details: nil))
      return
    }
    guard let presenter = topViewController() else {
      result(FlutterError(code: "no_presenter", message: "No active view controller", details: nil))
      return
    }
    pendingPickerResult = result
    isImportMode = true
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.zip], asCopy: true)
    picker.delegate = self
    picker.presentationController?.delegate = self
    picker.allowsMultipleSelection = false
    presenter.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let callback = pendingPickerResult
    pendingPickerResult = nil
    guard let url = urls.first else {
      callback?(nil)
      return
    }
    if isImportMode {
      let tempDir = FileManager.default.temporaryDirectory
      let destURL = tempDir.appendingPathComponent("import-\(UUID().uuidString).zip")
      let didAccess = url.startAccessingSecurityScopedResource()
      defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
      do {
        if FileManager.default.fileExists(atPath: destURL.path) {
          try FileManager.default.removeItem(at: destURL)
        }
        try FileManager.default.copyItem(at: url, to: destURL)
        callback?(destURL.path)
      } catch {
        try? FileManager.default.removeItem(at: destURL)
        callback?(FlutterError(code: "io_error", message: error.localizedDescription, details: nil))
      }
    } else {
      callback?(url.lastPathComponent)
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let callback = pendingPickerResult
    pendingPickerResult = nil
    callback?(nil)
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    let callback = pendingPickerResult
    pendingPickerResult = nil
    callback?(nil)
  }

  // MARK: - iCloud Drive Vault (NSFileCoordinator)

  private func checkICloudAvailability() -> [String: Any] {
    if FileManager.default.ubiquityIdentityToken == nil {
      return ["available": false, "reason": "icloud_disabled"]
    }
    guard FileManager.default.url(forUbiquityContainerIdentifier: Self.containerIdentifier) != nil else {
      return ["available": false, "reason": "no_container"]
    }
    return ["available": true]
  }

  private func vaultRootURL() throws -> URL {
    if FileManager.default.ubiquityIdentityToken == nil {
      throw NSError(domain: "LocalBackupPlugin", code: 1001, userInfo: [
        NSLocalizedDescriptionKey: "icloud_disabled"
      ])
    }
    guard let container = FileManager.default.url(
      forUbiquityContainerIdentifier: Self.containerIdentifier
    ) else {
      throw NSError(domain: "LocalBackupPlugin", code: 1002, userInfo: [
        NSLocalizedDescriptionKey: "no_container"
      ])
    }
    return container
      .appendingPathComponent("Documents", isDirectory: true)
      .appendingPathComponent(Self.vaultFolderName, isDirectory: true)
  }

  private func resolvedVaultURL(relativePath: String) throws -> URL {
    let normalized = relativePath.replacingOccurrences(of: "\\", with: "/")
    if normalized.isEmpty ||
       normalized.hasPrefix("/") ||
       normalized.contains("..") ||
       normalized.contains("\0") {
      throw NSError(domain: "LocalBackupPlugin", code: 1003, userInfo: [
        NSLocalizedDescriptionKey: "invalid_path"
      ])
    }
    let root = try vaultRootURL().standardizedFileURL
    let candidate = root.appendingPathComponent(normalized).standardizedFileURL
    let rootPrefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
    guard candidate.path.hasPrefix(rootPrefix) else {
      throw NSError(domain: "LocalBackupPlugin", code: 1003, userInfo: [
        NSLocalizedDescriptionKey: "invalid_path"
      ])
    }
    return candidate
  }

  /// Returns the evicted iCloud placeholder URL (`.filename.icloud`) for a
  /// target file URL.
  private func evictedPlaceholderURL(for targetURL: URL) -> URL {
    let dir = targetURL.deletingLastPathComponent()
    let name = targetURL.lastPathComponent
    return dir.appendingPathComponent(".\(name).icloud")
  }

  private func itemOrPlaceholderExists(at targetURL: URL) -> Bool {
    if FileManager.default.fileExists(atPath: targetURL.path) {
      return true
    }
    return FileManager.default.fileExists(atPath: evictedPlaceholderURL(for: targetURL).path)
  }

  private func writeVaultFile(relativePath: String, data: Data) throws {
    let targetURL = try resolvedVaultURL(relativePath: relativePath)
    let parentURL = targetURL.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: parentURL, withIntermediateDirectories: true)

    var coordinatorError: NSError?
    var writeError: Error?
    let coordinator = NSFileCoordinator(filePresenter: nil)
    coordinator.coordinate(writingItemAt: targetURL, options: .forReplacing, error: &coordinatorError) { url in
      do {
        // Skip rewriting when identical bytes are already on disk so retries do
        // not reset iOS bird's in-flight upload state and livelock backed_up.
        if let existing = try? Data(contentsOf: url), existing == data {
          return
        }
        try data.write(to: url, options: .atomic)
      } catch {
        writeError = error
      }
    }
    if let err = coordinatorError { throw err }
    if let err = writeError { throw err }

    // Inspect ubiquitous upload state rather than treating local APFS write as
    // off-device protection. Because bird uploads asynchronously after the
    // local write, poll briefly on this utility queue while the upload is in
    // progress, invalidating cached resource values on each check.
    var probeURL = targetURL
    let keys: Set<URLResourceKey> = [
      .ubiquitousItemUploadingErrorKey,
      .ubiquitousItemIsUploadedKey,
      .ubiquitousItemIsUploadingKey,
    ]
    for attempt in 0..<8 {
      probeURL.removeAllCachedResourceValues()
      guard let values = try? probeURL.resourceValues(forKeys: keys) else {
        break
      }
      if let uploadError = values.ubiquitousItemUploadingError as NSError? {
        throw uploadError
      }
      if values.ubiquitousItemIsUploaded == true {
        return
      }
      if attempt < 7 {
        Thread.sleep(forTimeInterval: 0.25)
      }
    }

    probeURL.removeAllCachedResourceValues()
    if let finalValues = try? probeURL.resourceValues(forKeys: keys) {
      if let uploadError = finalValues.ubiquitousItemUploadingError as NSError? {
        throw uploadError
      }
      if finalValues.ubiquitousItemIsUploaded == false {
        throw NSError(domain: "LocalBackupPlugin", code: 1004, userInfo: [
          NSLocalizedDescriptionKey: "offline_waiting"
        ])
      }
    }
  }

  private func readVaultFile(relativePath: String) throws -> Data? {
    let targetURL = try resolvedVaultURL(relativePath: relativePath)
    let placeholderURL = evictedPlaceholderURL(for: targetURL)
    if !FileManager.default.fileExists(atPath: targetURL.path) &&
       !FileManager.default.fileExists(atPath: placeholderURL.path) {
      return nil
    }

    // Request download for evicted ubiquitous placeholders; NSFileCoordinator
    // then blocks until iCloud materializes the file before reading.
    try? FileManager.default.startDownloadingUbiquitousItem(at: targetURL)

    var coordinatorError: NSError?
    var readError: Error?
    var resultData: Data?
    let coordinator = NSFileCoordinator(filePresenter: nil)
    coordinator.coordinate(readingItemAt: targetURL, options: [], error: &coordinatorError) { url in
      do {
        resultData = try Data(contentsOf: url)
      } catch {
        readError = error
      }
    }
    if let err = coordinatorError {
      if err.domain == NSCocoaErrorDomain &&
         (err.code == NSFileReadNoSuchFileError || err.code == NSFileNoSuchFileError) {
        return nil
      }
      throw err
    }
    if let err = readError as NSError? {
      if err.domain == NSCocoaErrorDomain &&
         (err.code == NSFileReadNoSuchFileError || err.code == NSFileNoSuchFileError) {
        return nil
      }
      throw err
    }
    return resultData
  }

  private func listVaultFiles() throws -> [String] {
    let root = try vaultRootURL().standardizedFileURL
    guard FileManager.default.fileExists(atPath: root.path) else {
      return []
    }
    var coordinatorError: NSError?
    var entries = Set<String>()
    let coordinator = NSFileCoordinator(filePresenter: nil)
    coordinator.coordinate(readingItemAt: root, options: [], error: &coordinatorError) { url in
      let stdRoot = url.standardizedFileURL
      let prefix = stdRoot.path.hasSuffix("/") ? stdRoot.path : stdRoot.path + "/"
      let enumerator = FileManager.default.enumerator(
        at: stdRoot,
        includingPropertiesForKeys: [.isRegularFileKey],
        options: []
      )
      while let fileURL = enumerator?.nextObject() as? URL {
        let isFile = (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
        guard isFile else { continue }
        let name = fileURL.lastPathComponent
        if name == ".DS_Store" || name.hasSuffix(".tmp") {
          continue
        }
        let stdPath = fileURL.standardizedFileURL.path
        guard stdPath.hasPrefix(prefix) else { continue }
        var rel = String(stdPath.dropFirst(prefix.count))
        // Unwrap evicted `.filename.icloud` placeholders back to `filename`.
        if name.hasPrefix(".") && name.hasSuffix(".icloud") && name.count > 8 {
          let unwrappedName = String(name.dropFirst(1).dropLast(7))
          let parentRel = (rel as NSString).deletingLastPathComponent
          rel = parentRel.isEmpty ? unwrappedName : "\(parentRel)/\(unwrappedName)"
        } else if name.hasPrefix(".") {
          continue
        }
        entries.insert(rel)
      }
    }
    if let err = coordinatorError { throw err }
    return Array(entries).sorted()
  }

  private func deleteVaultFile(relativePath: String) throws {
    let targetURL = try resolvedVaultURL(relativePath: relativePath)
    guard itemOrPlaceholderExists(at: targetURL) else { return }
    var coordinatorError: NSError?
    var deleteError: Error?
    let coordinator = NSFileCoordinator(filePresenter: nil)
    coordinator.coordinate(writingItemAt: targetURL, options: .forDeleting, error: &coordinatorError) { url in
      do {
        try FileManager.default.removeItem(at: url)
      } catch let err as NSError {
        if err.domain == NSCocoaErrorDomain &&
           (err.code == NSFileNoSuchFileError || err.code == NSFileReadNoSuchFileError) {
          let placeholder = self.evictedPlaceholderURL(for: url)
          if FileManager.default.fileExists(atPath: placeholder.path) {
            try? FileManager.default.removeItem(at: placeholder)
          }
        } else {
          deleteError = err
        }
      }
    }
    if let err = coordinatorError { throw err }
    if let err = deleteError { throw err }
  }

  private func deleteVaultAll() throws {
    let root = try vaultRootURL()
    guard itemOrPlaceholderExists(at: root) else { return }
    var coordinatorError: NSError?
    var deleteError: Error?
    let coordinator = NSFileCoordinator(filePresenter: nil)
    coordinator.coordinate(writingItemAt: root, options: .forDeleting, error: &coordinatorError) { url in
      do {
        try FileManager.default.removeItem(at: url)
      } catch let err as NSError {
        if err.domain == NSCocoaErrorDomain &&
           (err.code == NSFileNoSuchFileError || err.code == NSFileReadNoSuchFileError) {
          return
        }
        deleteError = err
      }
    }
    if let err = coordinatorError { throw err }
    if let err = deleteError { throw err }
  }

  private func mapError(_ error: NSError) -> FlutterError {
    if error.domain == "LocalBackupPlugin" {
      if error.code == 1001 {
        return FlutterError(code: "icloud_disabled", message: "iCloud Drive is disabled", details: nil)
      }
      if error.code == 1002 {
        return FlutterError(code: "no_container", message: "iCloud container unavailable", details: nil)
      }
      if error.code == 1004 {
        return FlutterError(code: "offline_waiting", message: "Waiting for iCloud Drive upload", details: nil)
      }
    }
    if error.domain == NSCocoaErrorDomain {
      switch error.code {
      case CocoaError.fileWriteOutOfSpace.rawValue,
           CocoaError.ubiquitousFileNotUploadedDueToQuota.rawValue:
        return FlutterError(code: "quota_exceeded", message: error.localizedDescription, details: nil)
      case CocoaError.ubiquitousFileUbiquityServerNotAvailable.rawValue:
        return FlutterError(code: "offline_waiting", message: error.localizedDescription, details: nil)
      case CocoaError.fileReadNoSuchFile.rawValue,
           CocoaError.fileNoSuchFile.rawValue:
        return FlutterError(code: "not_found", message: error.localizedDescription, details: nil)
      default:
        break
      }
    }
    return FlutterError(code: "io_error", message: error.localizedDescription, details: nil)
  }
}
