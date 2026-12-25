#include "SandboxLock.h"

#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <sandbox.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <unistd.h>

// Two independent layers: sandbox rules that the kernel enforces, and a limit of zero bytes on the size of files.

// macOS would note every refusal in its log, which is kept on disk. `no-log` prevents that, although system frameworks
// may still log on their own that something failed. When something does not work for no visible reason, remove
// `(with no-log)` here and look for "Sandbox" in the Console app.
#define DENY(what) "(deny " what " (with no-log))"

// Neither of these stores anything. Whatever is written to the first one is discarded, and the second one is opened by
// the system's loader in every program.
#define ALLOW_HARMLESS_DEVICES "(allow file-write* (literal \"/dev/null\") (literal \"/dev/dtracehelper\"))"

/// The first layer. Everything stays allowed except what is named here, because AppKit and Metal need a great many
/// system services and the list of those changes with every macOS release.
static const char lockRules[] =
    "(version 1)"
    "(allow default)"

    // Nothing leaves this Mac. The system's background downloader would use the network on the app's behalf, so the
    // app cannot reach that either.
    DENY("network*")
    DENY("mach-lookup (global-name \"com.apple.nsurlsessiond\")")

    // Nothing is saved. `file-write*` does not include links, clones and special files.
    DENY("file-write* file-link file-clone file-mknod")

    // AppKit saves some preferences without being asked. It leaves that to a system service, which looks at this rule
    // before it writes the file.
    DENY("user-preference-write")

    // Shared memory is not on disk, but the size limit below would apply to it as well. Refusing to create it is
    // better than leaving behind an empty block that other apps then try to use.
    DENY("ipc-posix-shm-write-create")

    // Nothing in this app looks or listens.
    DENY("device-camera device-microphone")

    // No other program can be started to do any of this instead, and no other app can be opened or given commands. The
    // system's own services, such as its log, can still be reached, because AppKit cannot do without them.
    DENY("process-fork process-exec* lsopen appleevent-send")

    ALLOW_HARMLESS_DEVICES;

/// The essence of `lockRules`, for a macOS version that does not know one of the finer rules. macOS rejects a set of
/// rules as a whole if it contains a name it does not know.
static const char essentialRules[] =
    "(version 1)"
    "(allow default)"
    "(deny network*)"
    "(deny file-write*)"
    "(deny user-preference-write)"
    "(deny process-fork process-exec*)"
    "(deny mach-lookup (global-name \"com.apple.nsurlsessiond\"))"
    ALLOW_HARMLESS_DEVICES;

/// Returns true if macOS accepted the rules. If not, `reason` receives the first line of its explanation.
static bool applyRules(const char *rules, char *reason, size_t reasonSize) {
    char *explanation = NULL;

// Apple deprecated this function in favor of App Sandbox, which cannot do this job (`RuntimeLock.swift` says why). It
// still works, and web browsers confine their helper processes with the same kind of rules.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    // The 0 means that the rules are given as text. Do not replace them with one of the ready-made profiles that
    // sandbox.h names: macOS kills programs that ask for one if they were built with the macOS 27 SDK or a newer one.
    const bool isAccepted = sandbox_init(rules, 0, &explanation) == 0;
    if (!isAccepted) {
        // The explanation can be missing even after a failure.
        snprintf(reason, reasonSize, "%s", explanation != NULL ? explanation : "no reason given");
        reason[strcspn(reason, "\n")] = '\0';
    }
    sandbox_free_error(explanation);
#pragma clang diagnostic pop

    return isAccepted;
}

const char *SandboxLockApply(void) {
    static char reason[200];

    if (!applyRules(lockRules, reason, sizeof reason) && !applyRules(essentialRules, reason, sizeof reason)) {
        return reason;
    }

    // The second layer does not depend on the rules above. With a limit of zero, `write` cannot put a single byte into a
    // regular file, not even into one that was already open. (Only a file that is mapped into memory would escape this,
    // and the app has none that it could change.) Going over the limit normally ends the process. With the signal
    // ignored, the write fails and the app carries on.
    signal(SIGXFSZ, SIG_IGN);
    const struct rlimit nothing = {.rlim_cur = 0, .rlim_max = 0};
    if (setrlimit(RLIMIT_FSIZE, &nothing) != 0) {
        snprintf(reason, sizeof reason, "%s", strerror(errno));
        return reason;
    }
    return NULL;
}

/// Whether the call that just failed was forbidden, as opposed to failing for an ordinary reason.
static bool wasForbidden(void) {
    return errno == EPERM || errno == EACCES;
}

bool SandboxLockRefusesConnections(void) {
    const int probe = socket(AF_INET, SOCK_STREAM, 0);
    if (probe < 0) {
        return wasForbidden();
    }
    // This has to be harmless if the lock does not work. The address is this Mac itself, so nothing leaves it, and the
    // call returns at once instead of waiting for an answer.
    fcntl(probe, F_SETFL, O_NONBLOCK);
    struct sockaddr_in address = {.sin_family = AF_INET, .sin_port = htons(9)};
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    const bool isRefused = connect(probe, (const struct sockaddr *)&address, sizeof address) != 0 && wasForbidden();
    close(probe);
    return isRefused;
}

bool SandboxLockRefusesFiles(void) {
    char path[] = "/tmp/PrivacyScreen.XXXXXX";
    const int probe = mkstemp(path);
    if (probe < 0) {
        return wasForbidden();
    }
    // The lock does not work, so at least leave nothing behind.
    close(probe);
    unlink(path);
    return false;
}
