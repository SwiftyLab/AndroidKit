// The GL scalar types, as the NDK's `GLES2/gl2.h` and iOS's `OpenGLES/ES2/gl.h` declare them. On Android they
// come from the C headers (Exports.swift); these stand in where there are no GL headers, so code that names the
// types (GLKit's enums, an app's vertex structs) builds there too.

#if !os(Android)
public typealias GLbitfield = UInt32
public typealias GLboolean = UInt8
public typealias GLbyte = Int8
public typealias GLchar = CChar
public typealias GLclampf = Float
public typealias GLenum = UInt32
public typealias GLfixed = Int32
public typealias GLfloat = Float
public typealias GLhalf = UInt16
public typealias GLint = Int32
public typealias GLint64 = Int64
public typealias GLintptr = Int
public typealias GLshort = Int16
public typealias GLsizei = Int32
public typealias GLsizeiptr = Int
public typealias GLubyte = UInt8
public typealias GLuint = UInt32
public typealias GLuint64 = UInt64
public typealias GLushort = UInt16
public typealias GLsync = OpaquePointer
#endif
