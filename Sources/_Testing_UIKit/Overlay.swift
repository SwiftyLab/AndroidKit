// Empty on purpose. Swift Testing declares a cross-import overlay named `_Testing_UIKit` for any module named
// `UIKit`, which only Apple's toolchains have; without this module, a file that imports `Testing` and sees
// AndroidKit's `UIKit` through a plain import fails to build with "no such module '_Testing_UIKit'".
