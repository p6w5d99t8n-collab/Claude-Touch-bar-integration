// Sits between Claude Code and the Touch Bar app.
//
// Claude Code starts this program for every hook and hands it JSON on stdin. It passes the JSON to the app over a
// private socket and prints the reply. There is deliberately no other logic in here.
//   touchpet-hook          status message: gives up after 2 s and lets Claude Code carry on
//   touchpet-hook --wait   permission or question: waits for your answer (the dialog in Claude keeps working)
// If the app isn't running it prints nothing, and Claude Code behaves as if there were no hook.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <unistd.h>
#include <libproc.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>

static const size_t kMaxInput = 32u << 20, kMaxReply = 32u << 20;

static char *read_all(int fd, size_t max, size_t *len) {
    size_t cap = 65536, n = 0;
    char *buf = malloc(cap);
    if (!buf) return NULL;
    for (;;) {
        if (n == cap) {
            if (cap >= max) { free(buf); return NULL; }
            char *b = realloc(buf, cap *= 2);
            if (!b) { free(buf); return NULL; }
            buf = b;
        }
        ssize_t r = read(fd, buf + n, cap - n);
        if (r < 0) { free(buf); return NULL; }   // timeouts too: never print half a reply
        if (r == 0) break;
        n += (size_t)r;
    }
    *len = n;
    return buf;
}

static int write_all(int fd, const char *p, size_t n) {
    while (n) {
        ssize_t w = write(fd, p, n);
        if (w <= 0) return -1;
        p += w; n -= (size_t)w;
    }
    return 0;
}

#ifndef PEER
#define PEER "TouchPet"
#endif

// Is the other end really the app that sits right next to this program? Otherwise something else could take its place
// while the app is off and answer "allow".
static int peer_is_app(int fd) {
    uid_t uid; gid_t gid; pid_t pid = 0;
    socklen_t n = sizeof pid;
    char me[PROC_PIDPATHINFO_MAXSIZE], peer[PROC_PIDPATHINFO_MAXSIZE];
    if (getpeereid(fd, &uid, &gid) != 0 || uid != getuid()) return 0;
    if (getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &n) != 0 || pid <= 0) return 0;
    if (proc_pidpath(getpid(), me, sizeof me) <= 0 || proc_pidpath(pid, peer, sizeof peer) <= 0) return 0;
    char *slash = strrchr(me, '/');
    if (!slash) return 0;
    size_t dir = (size_t)(slash - me) + 1;
    return strncmp(me, peer, dir) == 0 && strcmp(peer + dir, PEER) == 0;
}

// When Claude Code compacts a chat can be set at launch, and then it is in no file. Only these four variables are passed
// on, and only if the value is short and made of letters, digits and dots.
static void launch_switches(char *out, size_t max) {
    static const char *const names[] = { "DISABLE_COMPACT", "DISABLE_AUTO_COMPACT", "CLAUDE_CODE_AUTO_COMPACT_WINDOW", "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE" };
    size_t used = 0;
    out[0] = 0;
    for (size_t i = 0; i < sizeof names / sizeof *names; i++) {
        const char *v = getenv(names[i]);
        size_t n = v ? strspn(v, "0123456789.abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ") : 0;
        if (!n || v[n] || n > 12) continue;
        int w = snprintf(out + used, max - used, " %s=%s", names[i], v);
        if (w < 0 || (size_t)w >= max - used) { out[used] = 0; return; }
        used += (size_t)w;
    }
}

int main(int argc, char **argv) {
    signal(SIGPIPE, SIG_IGN);
    int wait = argc > 1 && strcmp(argv[1], "--wait") == 0;

    size_t len = 0;
    char *json = read_all(STDIN_FILENO, kMaxInput, &len);
    if (!json || !len) return 0;

    struct sockaddr_un a = { .sun_family = AF_UNIX };
    const char *home = getenv("HOME");
    int n = home ? snprintf(a.sun_path, sizeof a.sun_path, "%s/Library/Application Support/TouchPet/hook.sock", home) : -1;
#ifdef TOUCHPET_TEST   // test build only: separate folder
    if (getenv("TOUCHPET_DIR")) n = snprintf(a.sun_path, sizeof a.sun_path, "%s/hook.sock", getenv("TOUCHPET_DIR"));
#endif
    if (n < 0 || n >= (int)sizeof a.sun_path) return 0;

    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0 || connect(fd, (struct sockaddr *)&a, sizeof a) != 0) return 0;
    if (!peer_is_app(fd)) return 0;

    struct timeval two = { .tv_sec = 2 };
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &two, sizeof two);
    if (!wait) setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &two, sizeof two);

    // Header "<length> <bundle id of the program Claude runs in>[ NAME=value ...]\n", then the JSON. The connection stays open: if this
    // program ends (because you answered in Claude), the app notices right away.
    const char *app = getenv("__CFBundleIdentifier");
    char head[480], more[200];
    launch_switches(more, sizeof more);
    int h = snprintf(head, sizeof head, "%zu %.200s%s\n", len, app ? app : "-", more);
    if (h < 0 || h >= (int)sizeof head || write_all(fd, head, (size_t)h) || write_all(fd, json, len)) return 0;

    size_t rlen = 0;
    char *reply = read_all(fd, kMaxReply, &rlen);
    if (reply && rlen) fwrite(reply, 1, rlen, stdout);
    return 0;
}
