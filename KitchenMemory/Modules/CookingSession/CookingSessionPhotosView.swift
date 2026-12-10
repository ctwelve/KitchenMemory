// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
import KitchenKit
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import AVFoundation
import UIKit
#endif

struct CookingSessionPhotosView: View {
  let model: CookingSessionPresentationModel
  let session: CookingSessionProjection
  @Environment(\.locale) private var locale
  @Environment(\.organizationHistory) private var history
  @Environment(\.sessionPhotoCaptions) private var photoCaptions
  @State private var pickingFiles = false
  @State private var fileImport: CookingSessionPhotoImport?
  #if os(iOS)
  @State private var cameraImport: CookingSessionPhotoImport?
  @State private var libraryImport: CookingSessionPhotoImport?
  #endif
  @State private var showingFailure = false
  @State private var transferring: StagedSessionPhotoBatch?
  @State private var export: SessionPhotoExport?
  @State private var showingExport = false

  private var batches: [StagedSessionPhotoBatch] { model.delivery.photoBatches.filter { $0.sessionID == session.id } }
  private var active: Bool { session.lifecycle == .active && session.disposition == .ordinary }
  private var preparingPhotoImport: Bool { model.delivery.photoImportTokens[session.id] != nil }
  private var photoPickersDisabled: Bool { model.currentSessionHasPendingFinish || preparingPhotoImport }

  var body: some View {
    CookingSessionCard(title: .sessionPhotosTitle, symbol: "photo.on.rectangle") {
      ForEach(interruptedCaptions) { edit in
        SessionPhotoCaptionRecovery(edit: edit, discard: {
          photoCaptions?.discard(edit.id.photoID, sessionID: session.id)
          history?.refreshAvailability()
        }, copyFailed: { showingFailure = true })
      }
      ForEach(session.photos) { photo in
        CookingSessionPhotoRow(model: model, session: session, photo: photo)
      }
      ForEach(batches) { batch in batchControls(batch) }
      if preparingPhotoImport { ProgressView { Text(.sessionPhotosPreparing) } }
      if active && batches.isEmpty {
        Button(.sessionPhotosChoose, systemImage: "photo") {
          guard let request = beginImport() else { return }
          fileImport = request
          pickingFiles = true
        }
        .disabled(photoPickersDisabled)
        #if os(iOS)
        Button(.sessionPhotosLibrary, systemImage: "photo.on.rectangle") { libraryImport = beginImport() }
          .disabled(photoPickersDisabled)
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
          Button(.sessionPhotosCamera, systemImage: "camera") { requestCamera() }
            .disabled(photoPickersDisabled)
        }
        #endif
      }
    }
    .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.image], allowsMultipleSelection: true,
      onCompletion: { [fileImport] result in
        guard let fileImport else { return }
        clearFileImport(fileImport)
        receiveImport(fileImport) {
          let urls = try result.get()
          guard !urls.isEmpty else { return nil }
          let prepared = urls.compactMap { try? SessionPhotoInput(jpeg: RecipePrivateImage.importedData(from: $0)) }
          return .init(inputs: prepared, failed: urls.count - prepared.count)
        }
      }, onCancellation: { [fileImport] in
        guard let fileImport else { return }
        clearFileImport(fileImport)
        receiveImport(fileImport) { nil }
      }
    )
    .fileExporter(isPresented: $showingExport, document: export, contentType: .folder,
                  defaultFilename: LocalizedStringResource.sessionPhotosTitle.localized(for: locale)) {
      if case .failure = $0 { showingFailure = true }
    }
    .confirmationDialog(.sessionPhotosContinueTitle, isPresented: Binding(
      get: { transferring != nil }, set: { if !$0 { transferring = nil } }
    ), presenting: transferring) { batch in
      Button(.sessionActionContinue) { transfer(batch) }
      Button(.actionCancel, role: .cancel) {}
    } message: { _ in Text(.sessionPhotosContinueMessage) }
    .alert(.sessionPhotosFailure, isPresented: $showingFailure) { Button(.actionDone, role: .cancel) {} }
    #if os(iOS)
    .fullScreenCover(item: $cameraImport) { request in
      CookingSessionPhotoCamera { result in
        if cameraImport?.id == request.id { cameraImport = nil }
        receiveImport(request) {
          guard let image = try result.get() else { return nil }
          let processed = try PrivatePhotoProcessing.normalizedJPEG(image)
          return .init(inputs: [try .init(jpeg: processed)], failed: 0)
        }
      }
      .ignoresSafeArea()
      .interactiveDismissDisabled()
    }
    .fullScreenCover(item: $libraryImport) { request in
      CookingSessionLibraryPhotoPicker { results in
        if libraryImport?.id == request.id { libraryImport = nil }
        guard !results.isEmpty else {
          receiveImport(request) { nil }
          return
        }
        guard model.delivery.photoImportTokens[request.sessionID] == request.id else { return }
        Task { @MainActor in
          let prepared = await CookingSessionLibraryPhotoPicker.prepare(results)
          receiveImport(request) { prepared }
        }
      }
      .ignoresSafeArea()
      .interactiveDismissDisabled()
    }
    #endif
  }

  private var interruptedCaptions: [SessionPhotoCaptionDrafts.Edit] {
    (photoCaptions?.edits ?? []).filter { edit in
      edit.id.sessionID == session.id && (!active || !session.photos.contains { $0.id == edit.id.photoID })
    }
  }

  #if os(iOS)
  private func requestCamera() {
    guard let request = beginImport() else { return }
    Task { @MainActor in
      let permitted: Bool
      switch AVCaptureDevice.authorizationStatus(for: .video) {
      case .authorized: permitted = true
      case .notDetermined: permitted = await AVCaptureDevice.requestAccess(for: .video)
      default: permitted = false
      }
      guard model.delivery.photoImportTokens[request.sessionID] == request.id else { return }
      guard model.currentSessionID == request.sessionID else {
        receiveImport(request) { nil }
        return
      }
      if permitted && UIImagePickerController.isSourceTypeAvailable(.camera) { cameraImport = request } else {
        receiveImport(request) { nil }
        showingFailure = true
      }
    }
  }
  #endif

  @ViewBuilder
  private func batchControls(_ batch: StagedSessionPhotoBatch) -> some View {
    if active && batch.phase == .review {
      if batch.failedSelections > 0 { Text(.sessionPhotosSubset).foregroundStyle(.secondary) }
      ForEach(batch.photos) { photo in
        stagedPhoto(batch, photo: photo)
      }
      Button(batch.failedSelections > 0 ? .sessionPhotosAttachAvailable : .sessionPhotosAttach) {
        if let history {
          _ = model.submitPhotoHistory(.attach(batch), sessionID: session.id, history: history)
        } else {
          do { _ = try model.delivery.approvePhotoWork(batch.id) } catch { showingFailure = true }
        }
      }
      .buttonStyle(.borderedProminent)
      .disabled(model.hasPendingDeliveryWork)
      Button(.actionCancel, role: .cancel) { remove(batch) }
        .disabled(model.hasPendingDeliveryWork)
    } else if batch.phase == .approved {
      Text(.sessionPhotosPending)
      Button(.sessionSaveRetry) { model.retryPendingCommands() }
    } else if session.lifecycle == .finished {
      Text(.sessionPhotosDetached)
      if batch.transfer == nil {
        Button(.sessionPhotosContinue) { transferring = batch }
          .disabled(model.hasPendingDeliveryWork)
      } else {
        Button(.sessionPhotosTransferRetry) { transfer(batch) }
          .disabled(model.hasPendingDeliveryWork)
      }
      Button(.sessionPhotosExport) { exportBatch(batch) }
      Button(.sessionPhotosDiscard, role: .destructive) { remove(batch) }
        .disabled(model.hasPendingDeliveryWork)
    } else {
      Text(.sessionPhotosPending)
    }
  }

  private func stagedPhoto(_ batch: StagedSessionPhotoBatch, photo: SessionPhoto) -> some View {
    let bytes = try? model.delivery.stagedPhotoBytes(photo)
    let targets = SessionEntryTargetPresentation(snapshot: session.snapshot, locale: locale)
    return VStack(alignment: .leading, spacing: 8) {
      SessionPhotoThumbnail(photo: photo, bytes: bytes)
      TextField(.sessionPhotosCaption, text: Binding(get: {
        stagedValue(batch, id: photo.id)?.caption ?? ""
      }, set: { caption in
        edit(batch, photo: photo.id, caption: caption.isEmpty ? nil : caption,
          target: stagedValue(batch, id: photo.id)?.target)
      }))
      Picker(.sessionEntryTargetLabel, selection: Binding(get: {
        stagedValue(batch, id: photo.id)?.target
      }, set: { target in
        edit(batch, photo: photo.id, caption: stagedValue(batch, id: photo.id)?.caption, target: target)
      })) {
        Text(.sessionEntryTargetNone).tag(nil as SessionProgressTarget?)
        ForEach(targets.options) { Text($0.label).tag($0.target as SessionProgressTarget?) }
      }
    }
    .disabled(model.hasPendingDeliveryWork)
  }

  private func stagedValue(_ batch: StagedSessionPhotoBatch, id: SessionPhoto.ID) -> SessionPhoto? {
    model.delivery.photoBatches.first { $0.id == batch.id }?.photos.first { $0.id == id }
  }

  private func edit(_ batch: StagedSessionPhotoBatch, photo: SessionPhoto.ID, caption: String?,
                    target: SessionProgressTarget?) {
    do {
      try model.delivery.editPhotoWork(batch.id, photoID: photo, caption: caption, target: target)
    } catch { showingFailure = true }
  }

  private func beginImport() -> CookingSessionPhotoImport? {
    guard let current = model.currentSession, current.id == session.id, current.lifecycle == .active,
          current.disposition == .ordinary, !model.currentSessionHasPendingFinish,
          let token = model.delivery.beginPhotoImport(session.id) else { return nil }
    return .init(id: token, sessionID: session.id)
  }

  private func clearFileImport(_ request: CookingSessionPhotoImport) {
    if fileImport?.id == request.id { fileImport = nil }
  }

  private func receiveImport(_ request: CookingSessionPhotoImport,
                             prepare: () throws -> CookingSessionPhotoSelection?) {
    do {
      try model.delivery.receivePhotoImport(request.id, sessionID: request.sessionID, at: model.now(),
        prepare: prepare)
    } catch {
      showingFailure = true
    }
  }

  private func remove(_ batch: StagedSessionPhotoBatch) {
    guard !model.hasPendingDeliveryWork else { return }
    do {
      try model.delivery.discardPhotoWork([batch.id])
    } catch { showingFailure = true }
  }

  private func transfer(_ batch: StagedSessionPhotoBatch) {
    if !model.continueWithPendingPhotos(batch.id, from: session.id), model.issue == nil {
      showingFailure = true
    }
  }

  private func exportBatch(_ batch: StagedSessionPhotoBatch) {
    do {
      guard let items = try model.delivery.exportPhotoWork(batch) else { return }
      export = SessionPhotoExport(items: items)
      showingExport = true
    } catch { showingFailure = true }
  }
}

private struct CookingSessionPhotoImport: Identifiable {
  let id: UUID
  let sessionID: CookingSession.ID
}

private struct SessionPhotoExport: FileDocument {
  static let readableContentTypes: [UTType] = [.folder]
  let items: [SessionPhotoInput]

  init(items: [SessionPhotoInput]) { self.items = items }

  init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    var wrappers = Dictionary(uniqueKeysWithValues: items.map {
      ($0.photo.id.rawValue.uuidString + ".jpg", FileWrapper(regularFileWithContents: $0.jpeg))
    })
    wrappers["Captions.json"] = FileWrapper(regularFileWithContents: try JSONEncoder().encode(items.map(\.photo)))
    return FileWrapper(directoryWithFileWrappers: wrappers)
  }
}

#if os(iOS)
private struct CookingSessionPhotoCamera: UIViewControllerRepresentable {
  let complete: (Result<Data?, Error>) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(complete: complete) }

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.mediaTypes = [UTType.image.identifier]
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let complete: (Result<Data?, Error>) -> Void
    init(complete: @escaping (Result<Data?, Error>) -> Void) { self.complete = complete }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { complete(.success(nil)) }

    func imagePickerController(
      _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      if let jpeg = (info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 1) {
        complete(.success(jpeg))
      } else {
        complete(.failure(CocoaError(.fileWriteUnknown)))
      }
    }
  }
}
#endif
