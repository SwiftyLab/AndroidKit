// iOS's GLKit brings Foundation, OpenGLES (EAGLContext and the GL calls) and UIKit (for GLKView and
// GLKViewController), and Core Foundation's names (`CFAllocator` for GLKMatrixStackCreate) through the frameworks it
// imports; here those come from the same modules, and Core Foundation's from CoreGraphics.

@_exported import CoreGraphics
@_exported import Foundation
@_exported import OpenGLES
@_exported import UIKit
