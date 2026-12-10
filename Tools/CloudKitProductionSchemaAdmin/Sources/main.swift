// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreData
import Foundation
import KitchenKit

@main
private enum CloudKitProductionSchemaAdmin {
  static let acceptedContainer = "iCloud.net.ctwelve.KitchenMemory"
  static let expectedArguments = ["initialize", "--candidate"]

  static func main() {
    if CommandLine.arguments.dropFirst() == ["schema"] {
      do { try SchemaInspection.printCurrent() }
      catch {
        fputs("Schema inspection failed: \(type(of: error))\n", stderr)
        exit(1)
      }
      return
    }
    guard CommandLine.arguments.count == 4,
          Array(CommandLine.arguments[1...2]) == expectedArguments else {
      fputs("Usage: CloudKitProductionSchemaAdmin schema | initialize --candidate <commit>\n", stderr)
      exit(64)
    }

    let candidate = CommandLine.arguments[3]
    guard candidate.range(of: #"^[0-9a-f]{40}$"#, options: .regularExpression) != nil else {
      fputs("The accepted candidate must be a full lowercase Git commit.\n", stderr)
      exit(64)
    }

    do {
      try initialize(candidate: candidate)
    } catch {
      fputs("Schema initialization failed: \(type(of: error))\n", stderr)
      exit(1)
    }
  }

  private static func initialize(candidate: String) throws {
    let model = try KitchenMemorySchema.loadModel()
    let version = try SchemaInspection.version(model)
    let disposableRoot = FileManager.default.temporaryDirectory.appending(
      path: "KitchenMemoryProductionSchemaAdmin-\(UUID().uuidString)",
      directoryHint: .isDirectory
    )
    try FileManager.default.createDirectory(
      at: disposableRoot,
      withIntermediateDirectories: true
    )
    defer { try? FileManager.default.removeItem(at: disposableRoot) }

    let description = NSPersistentStoreDescription(url: disposableRoot.appending(path: "Schema.sqlite"))
    description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
      containerIdentifier: acceptedContainer
    )
    description.shouldAddStoreAsynchronously = false

    let container = NSPersistentCloudKitContainer(
      name: "KitchenMemoryProductionSchemaAdmin",
      managedObjectModel: model
    )
    container.persistentStoreDescriptions = [description]
    var loadError: (any Error)?
    container.loadPersistentStores { _, error in loadError = error }
    if let loadError { throw loadError }

    try container.initializeCloudKitSchema()
    guard let store = container.persistentStoreCoordinator.persistentStores.first else {
      throw SchemaAdministrationError.persistentStoreUnavailable
    }
    try container.persistentStoreCoordinator.remove(store)

    let output = try JSONSerialization.data(withJSONObject: [
      "candidate": candidate,
      "container": "production-container",
      "environment": "development",
      "schema": version,
      "result": "operation-succeeded",
      "productionDeployed": false,
    ] as [String: Any], options: [.sortedKeys])
    print(String(decoding: output, as: UTF8.self))
  }
}

private enum SchemaAdministrationError: Error {
  case persistentStoreUnavailable
}
