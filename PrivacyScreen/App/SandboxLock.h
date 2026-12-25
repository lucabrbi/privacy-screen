#ifndef SandboxLock_h
#define SandboxLock_h

#include <stdbool.h>

// The part of `RuntimeLock` that has to be written in C. Swift does not let code call `sandbox_init`, because Apple
// marked that function as deprecated before the first release of Swift.

/// Cuts this process off from the network and from writing to the disk. Nothing can undo that while the process runs.
///
/// Returns NULL when the lock is in place. Otherwise returns the reason macOS gave, in a buffer that stays valid.
const char *_Nullable SandboxLockApply(void);

/// Tries to open a network connection and returns true if macOS refused.
bool SandboxLockRefusesConnections(void);

/// Tries to create a file and returns true if macOS refused.
bool SandboxLockRefusesFiles(void);

#endif
