import os

// This file imports only `os`, and OSLogSubmoduleExports.swift `os.log`: both spellings must work side by side in
// one module.

/// A logger made through `import os`, on `OSLog.disabled` (see OSLogSubmoduleExports.swift); returns its type's name.
func loggingThroughOS() -> String {
    let logger = Logger(OSLog.disabled)
    logger.debug("plain")
    return String(describing: type(of: logger))
}
