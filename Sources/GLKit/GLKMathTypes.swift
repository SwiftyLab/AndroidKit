// GLKit's math types. iOS imports them from C unions, so each has its storage as a tuple (`v`, `m`, `q`) and the
// named fields over it (`x`, `r`, `s`, `m00`, ...). Here they are structs with the same storage and the named
// fields as computed properties, so the same code reads and writes them.

/// A two-component vector: `x` and `y`, also named `s` and `t`.
public struct _GLKVector2: Sendable {
    public var v: (Float, Float)

    public init() { v = (0, 0) }
    public init(v: (Float, Float)) { self.v = v }

    public var x: Float { get { v.0 } set { v.0 = newValue } }
    public var y: Float { get { v.1 } set { v.1 = newValue } }
    public var s: Float { get { v.0 } set { v.0 = newValue } }
    public var t: Float { get { v.1 } set { v.1 = newValue } }
}

/// A three-component vector: `x`, `y`, `z`, also named `r`, `g`, `b` and `s`, `t`, `p`.
public struct _GLKVector3: Sendable {
    public var v: (Float, Float, Float)

    public init() { v = (0, 0, 0) }
    public init(v: (Float, Float, Float)) { self.v = v }

    public var x: Float { get { v.0 } set { v.0 = newValue } }
    public var y: Float { get { v.1 } set { v.1 = newValue } }
    public var z: Float { get { v.2 } set { v.2 = newValue } }
    public var r: Float { get { v.0 } set { v.0 = newValue } }
    public var g: Float { get { v.1 } set { v.1 = newValue } }
    public var b: Float { get { v.2 } set { v.2 = newValue } }
    public var s: Float { get { v.0 } set { v.0 = newValue } }
    public var t: Float { get { v.1 } set { v.1 = newValue } }
    public var p: Float { get { v.2 } set { v.2 = newValue } }
}

/// A four-component vector: `x`, `y`, `z`, `w`, also named `r`, `g`, `b`, `a` and `s`, `t`, `p`, `q`.
public struct _GLKVector4: Sendable {
    public var v: (Float, Float, Float, Float)

    public init() { v = (0, 0, 0, 0) }
    public init(v: (Float, Float, Float, Float)) { self.v = v }

    public var x: Float { get { v.0 } set { v.0 = newValue } }
    public var y: Float { get { v.1 } set { v.1 = newValue } }
    public var z: Float { get { v.2 } set { v.2 = newValue } }
    public var w: Float { get { v.3 } set { v.3 = newValue } }
    public var r: Float { get { v.0 } set { v.0 = newValue } }
    public var g: Float { get { v.1 } set { v.1 = newValue } }
    public var b: Float { get { v.2 } set { v.2 = newValue } }
    public var a: Float { get { v.3 } set { v.3 = newValue } }
    public var s: Float { get { v.0 } set { v.0 = newValue } }
    public var t: Float { get { v.1 } set { v.1 = newValue } }
    public var p: Float { get { v.2 } set { v.2 = newValue } }
    public var q: Float { get { v.3 } set { v.3 = newValue } }
}

/// A 2x2 matrix in column-major order: `m00`, `m01` are the first column.
public struct _GLKMatrix2: Sendable {
    public var m: (Float, Float, Float, Float)

    public init() { m = (0, 0, 0, 0) }
    public init(m: (Float, Float, Float, Float)) { self.m = m }
    public init(m2: ((Float, Float), (Float, Float))) { m = (m2.0.0, m2.0.1, m2.1.0, m2.1.1) }

    /// The matrix as two columns.
    public var m2: ((Float, Float), (Float, Float)) {
        get { ((m.0, m.1), (m.2, m.3)) }
        set { m = (newValue.0.0, newValue.0.1, newValue.1.0, newValue.1.1) }
    }

    public var m00: Float { get { m.0 } set { m.0 = newValue } }
    public var m01: Float { get { m.1 } set { m.1 = newValue } }
    public var m10: Float { get { m.2 } set { m.2 = newValue } }
    public var m11: Float { get { m.3 } set { m.3 = newValue } }
}

/// A 3x3 matrix in column-major order: `m00`, `m01`, `m02` are the first column.
public struct _GLKMatrix3: Sendable {
    public var m: (Float, Float, Float, Float, Float, Float, Float, Float, Float)

    public init() { m = (0, 0, 0, 0, 0, 0, 0, 0, 0) }
    public init(m: (Float, Float, Float, Float, Float, Float, Float, Float, Float)) { self.m = m }

    public var m00: Float { get { m.0 } set { m.0 = newValue } }
    public var m01: Float { get { m.1 } set { m.1 = newValue } }
    public var m02: Float { get { m.2 } set { m.2 = newValue } }
    public var m10: Float { get { m.3 } set { m.3 = newValue } }
    public var m11: Float { get { m.4 } set { m.4 = newValue } }
    public var m12: Float { get { m.5 } set { m.5 = newValue } }
    public var m20: Float { get { m.6 } set { m.6 = newValue } }
    public var m21: Float { get { m.7 } set { m.7 = newValue } }
    public var m22: Float { get { m.8 } set { m.8 = newValue } }
}

/// A 4x4 matrix in column-major order: `m00` to `m03` are the first column, and `m30`, `m31`, `m32` the
/// translation.
public struct _GLKMatrix4: Sendable {
    public var m: (
        Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float
    )

    public init() { m = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0) }
    public init(
        m: (
            Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float,
            Float
        )
    ) {
        self.m = m
    }

    public var m00: Float { get { m.0 } set { m.0 = newValue } }
    public var m01: Float { get { m.1 } set { m.1 = newValue } }
    public var m02: Float { get { m.2 } set { m.2 = newValue } }
    public var m03: Float { get { m.3 } set { m.3 = newValue } }
    public var m10: Float { get { m.4 } set { m.4 = newValue } }
    public var m11: Float { get { m.5 } set { m.5 = newValue } }
    public var m12: Float { get { m.6 } set { m.6 = newValue } }
    public var m13: Float { get { m.7 } set { m.7 = newValue } }
    public var m20: Float { get { m.8 } set { m.8 = newValue } }
    public var m21: Float { get { m.9 } set { m.9 = newValue } }
    public var m22: Float { get { m.10 } set { m.10 = newValue } }
    public var m23: Float { get { m.11 } set { m.11 = newValue } }
    public var m30: Float { get { m.12 } set { m.12 = newValue } }
    public var m31: Float { get { m.13 } set { m.13 = newValue } }
    public var m32: Float { get { m.14 } set { m.14 = newValue } }
    public var m33: Float { get { m.15 } set { m.15 = newValue } }
}

/// A quaternion: the vector part `v` (`x`, `y`, `z`) and the scalar part `s` (`w`).
public struct _GLKQuaternion: Sendable {
    public var q: (Float, Float, Float, Float)

    public init() { q = (0, 0, 0, 0) }
    public init(q: (Float, Float, Float, Float)) { self.q = q }

    public var x: Float { get { q.0 } set { q.0 = newValue } }
    public var y: Float { get { q.1 } set { q.1 = newValue } }
    public var z: Float { get { q.2 } set { q.2 = newValue } }
    public var w: Float { get { q.3 } set { q.3 = newValue } }
    public var v: GLKVector3 {
        get { GLKVector3(v: (q.0, q.1, q.2)) }
        set { q = (newValue.v.0, newValue.v.1, newValue.v.2, q.3) }
    }
    public var s: Float { get { q.3 } set { q.3 = newValue } }
}

public typealias GLKVector2 = _GLKVector2
public typealias GLKVector3 = _GLKVector3
public typealias GLKVector4 = _GLKVector4
public typealias GLKMatrix2 = _GLKMatrix2
public typealias GLKMatrix3 = _GLKMatrix3
public typealias GLKMatrix4 = _GLKMatrix4
public typealias GLKQuaternion = _GLKQuaternion

// Element access by index, for the functions below.

extension _GLKVector2 {
    @usableFromInline init(_ a: [Float]) { v = (a[0], a[1]) }
    @usableFromInline var array: [Float] { [v.0, v.1] }
}

extension _GLKVector3 {
    @usableFromInline init(_ a: [Float]) { v = (a[0], a[1], a[2]) }
    @usableFromInline var array: [Float] { [v.0, v.1, v.2] }
}

extension _GLKVector4 {
    @usableFromInline init(_ a: [Float]) { v = (a[0], a[1], a[2], a[3]) }
    @usableFromInline var array: [Float] { [v.0, v.1, v.2, v.3] }
}

extension _GLKMatrix2 {
    @usableFromInline init(_ a: [Float]) { m = (a[0], a[1], a[2], a[3]) }
    @usableFromInline var array: [Float] { [m.0, m.1, m.2, m.3] }
}

extension _GLKMatrix3 {
    @usableFromInline init(_ a: [Float]) { m = (a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8]) }
    @usableFromInline var array: [Float] { [m.0, m.1, m.2, m.3, m.4, m.5, m.6, m.7, m.8] }
}

extension _GLKMatrix4 {
    @usableFromInline init(_ a: [Float]) {
        m = (a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15])
    }
    @usableFromInline var array: [Float] {
        [m.0, m.1, m.2, m.3, m.4, m.5, m.6, m.7, m.8, m.9, m.10, m.11, m.12, m.13, m.14, m.15]
    }
}

extension _GLKQuaternion {
    @usableFromInline init(_ a: [Float]) { q = (a[0], a[1], a[2], a[3]) }
    @usableFromInline var array: [Float] { [q.0, q.1, q.2, q.3] }
}
