import Foundation
import OpenGLES

// GLKit's ModelIO meshes need ModelIO, which Android doesn't have. iOS's GLKit brings ModelIO's names; these
// stand-ins for the ones GLKit's API mentions make code that uses them fail to build with that reason, rather than
// with "cannot find", and let the stub generator write GLKMesh's members, unavailable too.

@available(Android, unavailable, message: "Not available on Android: needs ModelIO, which Android doesn't have")
open class MDLAsset: NSObject {}

@available(Android, unavailable, message: "Not available on Android: needs ModelIO, which Android doesn't have")
open class MDLMesh: NSObject {}

@available(Android, unavailable, message: "Not available on Android: needs ModelIO, which Android doesn't have")
open class MDLVertexDescriptor: NSObject {}

@available(Android, unavailable, message: "Not available on Android: needs ModelIO, which Android doesn't have")
public enum MDLMeshBufferType: UInt, Sendable {
    case vertex = 1
    case index = 2
    case custom = 3
}

@available(Android, unavailable, message: "Not available on Android: needs ModelIO, which Android doesn't have")
public protocol MDLMeshBufferZone: NSObjectProtocol {}

@available(Android, unavailable, message: "Not available on Android: needs ModelIO, which Android doesn't have")
public enum MDLVertexFormat: UInt, Sendable {
    case invalid = 0
}

/// How a ModelIO vertex format reads as a GL vertex attribute.
@available(Android, unavailable, message: "Not available on Android: needs ModelIO, which Android doesn't have")
public struct GLKVertexAttributeParameters: Sendable {
    public var type: GLenum
    public var size: GLint
    public var normalized: GLboolean

    public init() {
        type = 0
        size = 0
        normalized = 0
    }

    public init(type: GLenum, size: GLint, normalized: GLboolean) {
        self.type = type
        self.size = size
        self.normalized = normalized
    }
}

@available(Android, unavailable, message: "Not available on Android: needs ModelIO, which Android doesn't have")
public func GLKVertexAttributeParametersFromModelIO(_ vertexFormat: MDLVertexFormat) -> GLKVertexAttributeParameters {
    fatalError("Not available on Android")
}
