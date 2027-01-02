import Foundation
import UIKitPlatform
import UIKitFoundationShims

/// The objects a fetch found, in order. Made when fetched: later changes to the library come through
/// `PHPhotoLibraryChangeObserver`, as on iOS.
open class PHFetchResult<ObjectType: AnyObject>: NSObject, @unchecked Sendable {
    let _objects: [AnyObject]
    let _query: _PHQuery?

    /// An empty result.
    public override init() {
        _objects = []
        _query = nil
        super.init()
    }

    init(objects: [AnyObject], query: _PHQuery?) {
        _objects = objects
        _query = query
        super.init()
    }

    convenience init(query: _PHQuery) {
        self.init(objects: query.run(_PHLibrarySnapshot()), query: query)
    }

    /// The same objects as another object type, as Objective-C's generics allow.
    func _retyped<T: AnyObject>(as type: T.Type = T.self) -> PHFetchResult<T> {
        PHFetchResult<T>(objects: _objects, query: _query)
    }

    open var count: Int { _objects.count }
    open var firstObject: ObjectType? { _objects.first as? ObjectType }
    open var lastObject: ObjectType? { _objects.last as? ObjectType }

    open func object(at index: Int) -> ObjectType { _objects[index] as! ObjectType }

    public subscript(index: Int) -> ObjectType { object(at: index) }

    open func objects(at indexes: IndexSet) -> [ObjectType] { indexes.map { object(at: $0) } }

    open func contains(_ anObject: ObjectType) -> Bool { index(of: anObject) != NSNotFound }

    open func index(of anObject: ObjectType) -> Int {
        _objects.firstIndex { ($0 as? NSObject)?.isEqual(anObject) ?? ($0 === anObject) } ?? NSNotFound
    }

    open func index(of anObject: ObjectType, in range: NSRange) -> Int {
        let i = index(of: anObject)
        return i != NSNotFound && i >= range.location && i < range.location + range.length ? i : NSNotFound
    }

    open func enumerateObjects(_ block: @escaping (ObjectType, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {
        var stop = ObjCBool(false)
        for i in 0..<count {
            block(object(at: i), i, &stop)
            if stop.boolValue { break }
        }
    }

    open func enumerateObjects(options opts: NSEnumerationOptions = [], using block: @escaping (ObjectType, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {
        var stop = ObjCBool(false)
        let order = opts.contains(.reverse) ? Array((0..<count).reversed()) : Array(0..<count)
        for i in order {
            block(object(at: i), i, &stop)
            if stop.boolValue { break }
        }
    }

    open func enumerateObjects(at s: IndexSet, options opts: NSEnumerationOptions = [], using block: @escaping (ObjectType, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {
        var stop = ObjCBool(false)
        let order = opts.contains(.reverse) ? Array(s.reversed()) : Array(s)
        for i in order where i < count {
            block(object(at: i), i, &stop)
            if stop.boolValue { break }
        }
    }

    open func countOfAssets(with mediaType: PHAssetMediaType) -> Int {
        _objects.filter { ($0 as? PHAsset)?.mediaType == mediaType }.count
    }

    open override var description: String { "<PHFetchResult count=\(count)>" }
}

extension PHFetchResult: NSFastEnumeration {
    public func _fastEnumerationObjects() -> [Any] { _objects }
}
