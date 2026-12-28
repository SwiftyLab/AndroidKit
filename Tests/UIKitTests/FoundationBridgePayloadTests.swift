import CoreFoundation
import CoreMedia
import CoreText
import Foundation
import Testing
import UIKitFoundationShims

extension SharedStateTests {
    @MainActor @Suite struct FoundationBridgePayloadTests {
        @Test func predicatesReadKeysThroughAnImportedRecord() {
            let record = ImportedValue(value: ["name": "Sketchbook", "copies": 3] as [String: Any])
            let borrowed = ImportedValue(value: ["name": "Sketchbook", "copies": 0] as [String: Any])
            let available = NSPredicate(format: "name == %@ AND copies > 0", argumentArray: ["Sketchbook"])
            #expect(available.evaluate(with: record))
            #expect(!available.evaluate(with: borrowed))
            #expect(_PredicateKeyPath.value(forKey: "copies", of: record) as? Int == 3)
            #expect(_PredicateKeyPath.value(forKey: "owner", of: record) == nil)
        }

        @Test func variationDictionaryProducesTheRequestedFontAxes() throws {
            useTestFonts()
            let axes = ImportedValue(value: ["wght": 610.0, "wdth": 95.0])
            let descriptor = CTFontDescriptorCreateWithAttributes([
                kCTFontNameAttribute as String: "Roboto",
                kCTFontVariationAttribute as String: axes
            ])
            let font = CTFontCreateWithFontDescriptor(descriptor, 18, nil)
            let settings = try #require(CTFontCopyVariation(font))
            #expect((settings[NSNumber(value: 0x77676874)] as? NSNumber)?.intValue == 610)
            #expect((settings[NSNumber(value: 0x77647468)] as? NSNumber)?.intValue == 95)
            #expect(CTFontGetSize(font) == 18)
        }

        @Test func calibrationConvertsLensFieldsAndCarriesTheOriginalMatrixThroughACollection() throws {
            typealias Lenses = CMFormatDescription.Extensions.Value.CameraCalibrationDataLensCollection
            let matrix = [Float(500), 0, 0, 0, 0, 500, 0, 0, 320, 240, 1, 0].withUnsafeBytes { Data($0) }
            let input: [AnyHashable: Any] = [
                kCMFormatDescriptionCameraCalibration_LensAlgorithmKind: ImportedValue(value: "ParametricLens"),
                kCMFormatDescriptionCameraCalibration_LensIdentifier: 7,
                kCMFormatDescriptionCameraCalibration_LensDomain: ImportedValue(value: "Color"),
                kCMFormatDescriptionCameraCalibration_LensRole: ImportedValue(value: "Mono"),
                kCMFormatDescriptionCameraCalibration_LensDistortions: ImportedValue(value: [0.25, 0, 0.125, 0]),
                kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialX: ImportedValue(value: [1, 0, 0]),
                kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialY: ImportedValue(value: [0, 1, 0]),
                kCMFormatDescriptionCameraCalibration_RadialAngleLimit: 1.2,
                kCMFormatDescriptionCameraCalibration_IntrinsicMatrix: ImportedValue(value: matrix),
                kCMFormatDescriptionCameraCalibration_IntrinsicMatrixProjectionOffset: 1,
                kCMFormatDescriptionCameraCalibration_IntrinsicMatrixReferenceDimensions: ImportedValue(value: ["Width": 640, "Height": 480]),
                kCMFormatDescriptionCameraCalibration_ExtrinsicOriginSource: ImportedValue(value: "StereoCameraSystemBaseline"),
                kCMFormatDescriptionCameraCalibration_ExtrinsicOrientationQuaternion: ImportedValue(value: [0, 0, 0])
            ]
            let lens = try #require(Lenses.Calibration(rawValue: input))
            #expect(lens.identifier == 7 && lens.role == .mono)
            #expect(lens.distortionCoefficients == SIMD4<Float>(0.25, 0, 0.125, 0))
            #expect(lens.intrinsicMatrixReferenceDimensions == CGSize(width: 640, height: 480))
            #expect(lens.rawValue[kCMFormatDescriptionCameraCalibration_IntrinsicMatrix] as? Data == matrix)
            let collection = try #require(Lenses(rawValue: [ImportedValue(value: lens.rawValue)]))
            guard case .mono(let restored) = collection else {
                Issue.record("Expected a single lens")
                return
            }
            #expect(restored == lens)
        }

        // An imported array can vend a Swift value from object(at:) without eagerly converting it to NSString.
        private final class ExtensionNames: NSArray {
            private let names: [String]
            init(_ names: [String]) {
                self.names = names
                super.init(objects: nil, count: 0)
            }
            required init(objects: UnsafePointer<AnyObject>?, count: Int) {
                names = UnsafeBufferPointer(start: objects, count: count).compactMap { $0 as? String }
                super.init(objects: nil, count: 0)
            }
            required convenience init(arrayLiteral elements: Any...) { self.init(elements.compactMap { $0 as? String }) }
            required convenience init?(coder: NSCoder) { return nil }
            override var count: Int { names.count }
            override func object(at index: Int) -> Any { ImportedValue(value: names[index]) }
        }

        @Test func ignoringAnImportedVendorKeyDoesNotHideOtherFormatDifferences() throws {
            func format(_ vendor: String, depth: Int) throws -> CMFormatDescription {
                var result: CMVideoFormatDescription?
                let status = CMVideoFormatDescriptionCreate(allocator: nil, codecType: kCMVideoCodecType_JPEG,
                    width: 256, height: 192, extensions: [kCMFormatDescriptionExtension_Vendor: vendor,
                                                        kCMFormatDescriptionExtension_Depth: depth],
                    formatDescriptionOut: &result)
                try #require(status == noErr)
                return try #require(result)
            }
            let base = try format("film", depth: 24)
            let other = try format("test", depth: 24)
            let deeper = try format("test", depth: 32)
            let names = ExtensionNames([kCMFormatDescriptionExtension_Vendor])
            #expect(base != other)
            #expect(CMFormatDescriptionEqualIgnoringExtensionKeys(base, otherFormatDescription: other,
                extensionKeysToIgnore: names, sampleDescriptionExtensionAtomKeysToIgnore: nil))
            #expect(!CMFormatDescriptionEqualIgnoringExtensionKeys(base, otherFormatDescription: deeper,
                extensionKeysToIgnore: names, sampleDescriptionExtensionAtomKeysToIgnore: nil))
        }

        @Test func boxedMetadataRetainsItsIdentifierAndRegisteredParentType() throws {
            let type = "org.example.draft.caption"
            let identifier = "mdta/org.example.draft.caption"
            let parent = kCMMetadataBaseDataType_UTF8
            let registration = CMMetadataDataTypeRegistryRegisterDataType(type, description: "Draft caption",
                                                                           conformingDataTypes: [ImportedValue(value: parent)])
            try #require(registration == noErr)
            #expect(CMMetadataDataTypeRegistryGetBaseDataTypeForConformingDataType(type) == parent)
            let spec: [String: Any] = [
                kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: ImportedValue(value: identifier),
                kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: ImportedValue(value: type)
            ]
            var description: CMMetadataFormatDescription?
            let status = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(
                allocator: nil, metadataType: kCMMetadataFormatType_Boxed, metadataSpecifications: [spec],
                formatDescriptionOut: &description)
            try #require(status == noErr)
            let format = try #require(description)
            #expect(format.identifiers == [identifier])
            let key = try #require(CMMetadataFormatDescriptionGetKeyWithLocalID(format, localKeyID: 1))
            #expect(key[kCMMetadataFormatDescriptionKey_DataType] as? Data == Data(type.utf8))
            let parents = try #require(key[kCMMetadataFormatDescriptionKey_ConformingDataTypes] as? [Any])
            #expect(parents.count == 1)
        }
    }
}
