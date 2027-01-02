// The `os` module: re-exports OSLog, which on Android also holds what apps use from `os` on Apple's
// platforms (`OSAllocatedUnfairLock`). `import os.log` works too: OSSubmodules' module map declares a C
// module `os` with a `log` submodule, which this module overlays.

@_exported import OSLog
