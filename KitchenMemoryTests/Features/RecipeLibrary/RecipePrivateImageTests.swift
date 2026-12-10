// Kitchen Memory
// Copyright © 2026 the Kitchen Memory contributors.
// SPDX-License-Identifier: MIT

import Foundation
@testable import KitchenMemory
import CoreGraphics
import ImageIO
import KitchenKit
import UniformTypeIdentifiers
import XCTest

@MainActor
final class RecipePrivateImageTests: XCTestCase {
  func testSyntheticImageImportProducesUsablePrivateImageAndRejectsInvalidData() throws {
    let normalized = try RecipePrivateImage.normalized(syntheticPNG())
    let media = RecipeMedia(role: .hero, imageData: normalized)
    XCTAssertNotNil(RecipePrivateImage.image(for: media))
    XCTAssertThrowsError(try RecipePrivateImage.normalized(Data()))
    XCTAssertThrowsError(try RecipePrivateImage.normalized(Data([0, 1, 2])))
  }

  func testPrivateRecipeImageRequiresMatchingBytesAndCanRenderOnceTheyArrive() throws {
    let jpeg = try RecipePrivateImage.normalized(syntheticPNG())
    let otherJPEG = try RecipePrivateImage.normalized(syntheticPNG(red: 0))
    var media = RecipeMedia(role: .hero, imageData: jpeg)
    media.imageData = nil
    XCTAssertNil(RecipePrivateImage.image(for: media))
    media.imageData = otherJPEG
    XCTAssertNil(RecipePrivateImage.image(for: media))
    media.imageData = jpeg
    XCTAssertNotNil(RecipePrivateImage.image(for: media))
  }

  func testMatchingRecipeReferenceStillRequiresDecodableBytes() {
    let media = RecipeMedia(role: .hero, imageData: Data([1, 2]))
    XCTAssertNil(RecipePrivateImage.image(for: media))
  }

  func testBundledSampleAssetCanRenderAndMissingAssetStaysUnavailable() {
    XCTAssertNotNil(RecipePrivateImage.image(for: RecipeMedia(role: .hero, assetName: "TunaNoodleHotdishHero")))
    XCTAssertNil(RecipePrivateImage.image(for: RecipeMedia(role: .hero, assetName: "missing-synthetic-asset")))
  }

  func testVerifiedPhotoPresentationCanRenderBytesAfterAnUnavailableResult() throws {
    let jpeg = try RecipePrivateImage.normalized(syntheticPNG())
    XCTAssertNil(PrivatePhotoPresentation.image(verifiedBytes: nil, accessibilityLabel: "Cooked soup"))
    XCTAssertNil(PrivatePhotoPresentation.image(verifiedBytes: Data([1, 2]), accessibilityLabel: "Cooked soup"))
    XCTAssertNotNil(PrivatePhotoPresentation.image(verifiedBytes: jpeg, accessibilityLabel: "Cooked soup"))
  }

  private func syntheticPNG(red: CGFloat = 1) throws -> Data {
    let context = try XCTUnwrap(CGContext(
      data: nil, width: 4, height: 3, bitsPerComponent: 8, bytesPerRow: 16,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    context.setFillColor(CGColor(red: red, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 4, height: 3))
    let output = NSMutableData()
    let destination = try XCTUnwrap(CGImageDestinationCreateWithData(
      output, UTType.png.identifier as CFString, 1, nil
    ))
    CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    return output as Data
  }
}
