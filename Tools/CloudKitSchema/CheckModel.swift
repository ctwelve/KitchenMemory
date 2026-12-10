// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import CoreData
import Foundation
import KitchenKit

// Independent of the tools' entry points. Exercise the same container factory as the app.
@main
enum CheckModel {
  static func main() throws {
    let container = try KitchenMemorySchema.makeContainer(inMemory: true)
    let model = container.managedObjectModel
    let expected: [String: Set<String>] = [
      "PlannedCookEvidenceRecord": ["planID", "payloadData"],
      "SmartFolderEvidenceRecord": ["folderID", "payload"],
      "SessionPhotoPayloadRecord": ["photoID", "jpeg"],
      "RecipeRevisionRecord": ["claimsData", "componentsData", "componentMergeSourcesData"],
      "RecipeMediaRecord": ["mediaAccessibilityLabel"],
      "RecipeIngredientRecord": ["alternativeData", "presentationMode"],
    ]
    for (name, fields) in expected {
      guard let entity = model.entitiesByName[name], fields.isSubset(of: entity.attributesByName.keys)
      else { fatalError("Missing candidate fields in \(name)") }
    }
    let report = try SchemaInspection.report(model)
    for path in CommandLine.arguments.dropFirst() {
      let data = try Data(contentsOf: URL(fileURLWithPath: path))
      let observed = try JSONSerialization.jsonObject(with: data) as? NSDictionary
      guard let observed, observed.isEqual(to: report),
            let version = observed["version"] as? String, model.versionIdentifiers == [version]
      else { fatalError("Reported model differs from application container: \(path)") }
    }
    print("Matched \(model.entities.count) entities in both schema reports.")
  }
}
