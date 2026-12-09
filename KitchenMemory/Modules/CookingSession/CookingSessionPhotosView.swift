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
  @State private var takingPhoto = false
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
        Button(.sessionPhotosChoose, systemImage: "photo") { pickingFiles = true }
          .disabled(photoPickersDisabled)
        #if os(iOS)
        CookingSessionLibraryPhotoPicker(disabled: photoPickersDisabled, begin: {
          model.delivery.beginPhotoImport(session.id)
        }, complete: { token, inputs, failed in
          guard model.delivery.completePhotoImport(token, sessionID: session.id) else { return }
          stage(inputs, failed: failed)
        })
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
          Button(.sessionPhotosCamera, systemImage: "camera") { requestCamera() }
            .disabled(photoPickersDisabled)
        }
        #endif
      }
    }
    .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
      switch result {
      case .failure: showingFailure = true
      case let .success(urls):
        let prepared = urls.compactMap { try? SessionPhotoInput(jpeg: RecipePrivateImage.importedData(from: $0)) }
        if !urls.isEmpty { stage(prepared, failed: urls.count - prepared.count) }
      }
    }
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
    .fullScreenCover(isPresented: $takingPhoto) {
      CookingSessionPhotoCamera { result in
        takingPhoto = false
        do {
          guard let image = try result.get() else { return }
          let processed = try PrivatePhotoProcessing.normalizedJPEG(image)
          stage([try .init(jpeg: processed)], failed: 0)
        } catch { showingFailure = true }
      }
      .ignoresSafeArea()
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
    Task { @MainActor in
      let permitted: Bool
      switch AVCaptureDevice.authorizationStatus(for: .video) {
      case .authorized: permitted = true
      case .notDetermined: permitted = await AVCaptureDevice.requestAccess(for: .video)
      default: permitted = false
      }
      if permitted && UIImagePickerController.isSourceTypeAvailable(.camera) { takingPhoto = true } else {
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
      Button(.sessionActionContinue) { transferring = batch }
        .disabled(model.hasPendingDeliveryWork)
      Button(.sessionPhotosExport) { exportBatch(batch) }
      Button(.sessionPhotosDiscard, role: .destructive) { remove(batch) }
        .disabled(model.hasPendingDeliveryWork)
    } else {
      Text(.sessionPhotosPending)
    }
  }

  private func stagedPhoto(_ batch: StagedSessionPhotoBatch, photo: SessionPhoto) -> some View {
    let bytes = try? model.delivery.photoStore?.bytes(for: photo)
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
      try model.delivery.photoStore?.edit(batch.id, photoID: photo, caption: caption, target: target)
      model.delivery.reloadPhotoStaging()
    } catch { showingFailure = true }
  }

  private func stage(_ inputs: [SessionPhotoInput], failed: Int) {
    // A picker opened while this Session was Active can return after remote Finish.
    // Preserve its local work. Approval still validates the current lifecycle.
    guard !inputs.isEmpty else { showingFailure = true; return }
    do { try model.delivery.stagePhotos(inputs, sessionID: session.id, failed: failed, at: model.now()) } catch {
      showingFailure = true
    }
  }

  private func remove(_ batch: StagedSessionPhotoBatch) {
    guard !model.hasPendingDeliveryWork else { return }
    do {
      try model.delivery.photoStore?.remove(batch.id)
      model.delivery.reloadPhotoStaging()
    } catch { showingFailure = true }
  }

  private func transfer(_ batch: StagedSessionPhotoBatch) {
    guard !model.hasPendingDeliveryWork, model.continueSession(session.id),
          let destination = model.currentSession else { return }
    do {
      try model.delivery.photoStore?.transfer(batch.id, into: destination, at: model.now())
      model.delivery.reloadPhotoStaging()
    } catch { showingFailure = true }
  }

  private func exportBatch(_ batch: StagedSessionPhotoBatch) {
    do {
      guard let items = try model.delivery.photoStore?.inputs(for: batch) else { return }
      export = SessionPhotoExport(items: items)
      showingExport = true
    } catch { showingFailure = true }
  }
}

private struct CookingSessionPhotoRow: View {
  let model: CookingSessionPresentationModel
  let session: CookingSessionProjection
  let photo: SessionPhoto
  @State private var editingCaption = false
  @State private var fallbackCaptions = SessionPhotoCaptionDrafts()
  @State private var confirmsCaptionDiscard = false
  @State private var confirmsWithdrawal = false
  @Environment(\.locale) private var locale
  @Environment(\.organizationHistory) private var history
  @Environment(\.sessionPhotoCaptions) private var photoCaptions

  private var captions: SessionPhotoCaptionDrafts { photoCaptions ?? fallbackCaptions }
  private var draftCaption: String? { captions.text(for: photo.id, sessionID: session.id) }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SessionPhotoThumbnail(photo: photo, bytes: try? model.service.photoBytes(photo, sessionID: session.id))
      if let caption = photo.caption { Text(caption).textSelection(.enabled) }
      if let target = photo.target { Text(targets.label(for: target)).font(.footnote).foregroundStyle(.secondary) }
      if session.lifecycle == .active && session.disposition == .ordinary {
        HStack {
          Button(.sessionPhotosEditCaption) { editingCaption = true }
          Menu(.sessionEntryActionRetarget) {
            Button(.sessionEntryTargetNone) { revise(caption: photo.caption, target: nil) }
            ForEach(targets.options) { option in
              Button(option.label) { revise(caption: photo.caption, target: option.target) }
            }
          }
          Button(.sessionPhotosWithdraw, role: .destructive) { confirmsWithdrawal = true }
        }
        if editingCaption || draftCaption != nil { captionEditor }
      }
    }
    .onDisappear { clearCaptionGuard() }
    .confirmationDialog(.sessionPhotosCaptionUnsavedTitle, isPresented: $confirmsCaptionDiscard,
                        titleVisibility: .visible) {
      Button(.sessionPhotosCaptionDiscard, role: .destructive) { endCaptionEditing() }
      Button(.actionCancel, role: .cancel) {}
    }
    .confirmationDialog(.sessionPhotosWithdraw, isPresented: $confirmsWithdrawal) {
      Button(.sessionPhotosWithdraw, role: .destructive) {
        if let history {
          _ = model.submitPhotoHistory(.withdraw(photo.id), sessionID: session.id, history: history)
        } else {
          _ = model.submitCommand { .withdrawPhoto(factID: .init(), sessionID: session.id,
            authoredAt: model.now(), photoID: photo.id) }
        }
      }
      Button(.actionCancel, role: .cancel) {}
    }
  }

  private var captionEditor: some View {
    VStack(alignment: .leading, spacing: 8) {
      TextField(.sessionPhotosCaption, text: Binding(get: { draftCaption ?? photo.caption ?? "" }, set: { value in
        captions.update(value, photo: photo, sessionID: session.id)
        if draftCaption != nil {
          history?.editingPhotoID = photo.id
          history?.editingPhotoSessionID = session.id
          history?.refreshAvailability()
        } else { clearCaptionGuard() }
      }))
      HStack {
        Button(.actionCancel, role: .cancel) {
          if draftCaption != nil { confirmsCaptionDiscard = true } else { endCaptionEditing() }
        }
        Button(.sessionEntryActionSave) {
          guard let text = draftCaption else { endCaptionEditing(); return }
          let save: (Bool) -> Void = { accepted in
            guard accepted else { return }
            captions.didSave(text, photoID: photo.id, sessionID: session.id)
            if draftCaption == nil { editingCaption = false; clearCaptionGuard() }
          }
          revise(caption: text.isEmpty ? nil : text, target: photo.target, completion: save)
        }
      }
    }
  }

  private func endCaptionEditing() {
    editingCaption = false
    captions.discard(photo.id, sessionID: session.id)
    clearCaptionGuard()
  }

  private func clearCaptionGuard() {
    guard let history, history.editingPhotoSessionID == session.id, history.editingPhotoID == photo.id else { return }
    history.editingPhotoSessionID = nil
    history.editingPhotoID = nil
    history.refreshAvailability()
  }

  private var targets: SessionEntryTargetPresentation {
    SessionEntryTargetPresentation(snapshot: session.snapshot, locale: locale)
  }

  private func revise(caption: String?, target: SessionProgressTarget?,
                      completion: @escaping (Bool) -> Void = { _ in }) {
    if let history {
      _ = model.submitPhotoHistory(.revise(photo.id, caption: caption, target: target), sessionID: session.id,
        history: history, completion: completion)
    } else {
      completion(model.submitCommand { .revisePhoto(factID: .init(), sessionID: session.id, authoredAt: model.now(),
        photoID: photo.id, caption: caption, target: target) })
    }
  }
}

private struct SessionPhotoThumbnail: View {
  let photo: SessionPhoto
  let bytes: Data?

  var body: some View {
    if let bytes, let image = RecipePrivateImage.image(for: RecipeMedia(role: .gallery,
      imageData: bytes, accessibilityLabel: photo.caption)) {
      image.resizable().scaledToFit().frame(maxHeight: 180)
    } else {
      Label(.sessionPhotosUnavailable, systemImage: "photo.badge.exclamationmark").foregroundStyle(.secondary)
    }
  }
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
