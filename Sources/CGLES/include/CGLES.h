// OpenGL ES 3.0 and EGL, for the OpenGLES and GLKit modules. Empty on other platforms: there the OpenGLES module
// declares the GL scalar types itself, and no GL calls exist.
#pragma once
#ifdef __ANDROID__
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h>
#endif
