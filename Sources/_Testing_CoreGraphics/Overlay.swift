// Empty on purpose. Swift Testing declares a cross-import overlay named `_Testing_CoreGraphics` for any module named
// `CoreGraphics`, which only Apple's toolchains have; without this module, a file that imports `Testing` and sees
// AndroidKit's `CoreGraphics` through a plain import fails to build with "no such module '_Testing_CoreGraphics'".
