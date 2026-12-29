// Checks the native side of the processes (native/process.m). It only ever
// signals children it makes itself: a sleep, one that ignores SIGTERM, one that
// spends a processor and one that listens on a free port of 127.0.0.1, all of
// them ended on the way out. It prints no name nor number of the user's.
#import <AppKit/AppKit.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/wait.h>

#import "vlad.h"

uint64_t vlad_process_watch(uint64_t port);
uint64_t vlad_process_take(uint8_t *out, size_t cap);
uint64_t vlad_process_stop(void);
uint64_t vlad_process_end(uint64_t how, const uint8_t *who, size_t n);
void vlad_process_pretend(int self, double wait);
int vlad_process_spared(const char *path, int pid);
uint64_t vlad_heard(uint64_t *out, size_t cap);

extern char **environ;

static int failed;
static void check(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failed++;
}

static void pump(double seconds) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]]; }

// How many readings were told, and the commands told, since last asked.
static int readings;
static NSMutableArray<NSNumber *> *deeds;

static void listen_to(void) {
    uint64_t news[3];
    while (vlad_heard(news, 3)) {
        if (news[0] == VLAD_PROCESS) readings++;
        if (news[0] == VLAD_DEED) [deeds addObject:@(news[1] / 1000)];
    }
}

static NSArray<NSNumber *> *told(void) {
    pump(0.1);
    listen_to();
    NSArray *out = [deeds copy];
    [deeds removeAllObjects];
    return out;
}

static NSString *text(void) {
    size_t n = vlad_process_take(NULL, 0);
    NSMutableData *data = [NSMutableData dataWithLength:n];
    vlad_process_take(data.mutableBytes, n);
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

// The line of a child in what was read, as its fields, or nil.
static NSArray<NSString *> *line(pid_t pid) {
    for (NSString *one in [text() componentsSeparatedByString:@"\n"]) {
        NSArray *f = [one componentsSeparatedByString:@"\t"];
        if (f.count == 9 && [f[0] intValue] == pid) return f;
    }
    return nil;
}

// Waits up to "seconds" for a new reading that satisfies "is".
static BOOL read_until(double seconds, BOOL (^is)(void)) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    do {
        pump(0.1);
        listen_to();
        if (readings && is()) return YES;
    } while (end.timeIntervalSinceNow > 0);
    return NO;
}

static NSString *who(NSArray<NSString *> *f) { return [NSString stringWithFormat:@"%@\t%@\t%@", f[0], f[1], f[7]]; }

static uint64_t end(uint64_t how, NSString *whom) {
    NSData *data = [whom dataUsingEncoding:NSUTF8StringEncoding];
    return vlad_process_end(how, data.bytes, data.length);
}

static pid_t kids[4];

static pid_t child(const char *const argv[]) {
    pid_t pid = 0;
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&files, 1, "/dev/null", O_WRONLY, 0);
    if (posix_spawn(&pid, argv[0], &files, NULL, (char *const *)argv, environ)) pid = 0;
    posix_spawn_file_actions_destroy(&files);
    return pid;
}

// Only its own children, and only those still there.
static void sweep(void) {
    for (int i = 0; i < 4; i++) {
        if (kids[i] > 1 && waitpid(kids[i], NULL, WNOHANG) == 0) {
            kill(kids[i], SIGKILL);
            waitpid(kids[i], NULL, 0);
        }
        kids[i] = 0;
    }
}

static double now(void) { return (double)clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1e9; }

static BOOL alive(int i) { return kids[i] > 1 && waitpid(kids[i], NULL, WNOHANG) == 0; }

static BOOL gone(int i, double seconds) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (until.timeIntervalSinceNow > 0) {
        if (waitpid(kids[i], NULL, WNOHANG) == kids[i]) {
            kids[i] = 0;
            return YES;
        }
        pump(0.05);
    }
    return NO;
}

static int free_port(void) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in at = { .sin_len = sizeof at, .sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    socklen_t size = sizeof at;
    int port = 0;
    if (bind(fd, (struct sockaddr *)&at, sizeof at) == 0 && getsockname(fd, (struct sockaddr *)&at, &size) == 0) port = ntohs(at.sin_port);
    close(fd);
    return port;
}

static void spared(void) {
    const char *no[] = { "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", "/usr/libexec/rapportd",
        "/usr/sbin/cfprefsd", "/sbin/launchd", "/System/Cryptexes/App/System/Applications/Safari.app/Contents/MacOS/Safari",
        "/Applications/Other.app/Contents/MacOS/Dock", "/tmp/loginwindow", "/tmp/WindowServer", "/tmp/SystemUIServer",
        "/tmp/ControlCenter", "/tmp/cfprefsd", "/tmp/finder", "", "node" };
    BOOL all = YES;
    for (size_t i = 0; i < sizeof no / sizeof *no; i++) all &= vlad_process_spared(no[i], 500) == 1;
    check(all, "what is of macOS, its own apps and what has no path are spared");
    check(!vlad_process_spared("/usr/bin/yes", 500) && !vlad_process_spared("/opt/homebrew/bin/node", 500)
        && !vlad_process_spared("/Applications/Paper.app/Contents/MacOS/Paper", 500) && !vlad_process_spared("/usr/local/bin/redis-server", 500),
        "what the user runs is not");
    check(vlad_process_spared("/usr/bin/yes", 1) && vlad_process_spared("/usr/bin/yes", 0) && vlad_process_spared("/usr/bin/yes", -7),
        "nor a number of 1 or under");
}

int main(void) {
    @autoreleasepool {
        deeds = [NSMutableArray array];
        atexit(sweep);
        spared();

        int port = free_port();
        NSString *ports = [NSString stringWithFormat:@"%d", port];
        const char *sleeps[] = { "/bin/sleep", "60", NULL };
        const char *stays[] = { "/bin/sh", "-c", "trap '' TERM; exec /bin/sleep 60", NULL };
        const char *spends[] = { "/usr/bin/yes", NULL };
        const char *listens[] = { "/usr/bin/nc", "-l", "127.0.0.1", ports.UTF8String, NULL };
        kids[0] = child(sleeps);
        kids[1] = child(stays);
        double born = now();
        kids[2] = child(spends);
        kids[3] = child(listens);
        check(port && alive(0) && alive(1) && alive(2) && alive(3), "four children of its own are running");
        pump(0.5);

        // As Vlad's own, its children are not listed.
        vlad_process_watch((uint64_t)port);
        check(read_until(5, ^BOOL { return text().length > 0; }), "a reading arrives");
        check(!line(kids[0]) && !line(kids[1]) && !line(getpid()), "Vlad and its children are not listed");
        vlad_process_stop();
        check(vlad_process_take(NULL, 0) == 0, "stopping lets go of what was read");

        // From here another number stands for Vlad.
        vlad_process_pretend(99999999, 1.0);
        told();
        readings = 0;
        vlad_process_watch((uint64_t)port);
        check(read_until(5, ^BOOL { return line(kids[0]) && line(kids[1]) && line(kids[2]) && line(kids[3]); }), "then they are listed");
        NSArray *sleeper = line(kids[0]), *stubborn = line(kids[1]), *listener = line(kids[3]);
        if (!sleeper || !stubborn || !listener) return 1;
        check([sleeper[7] isEqualToString:@"/bin/sleep"] && [sleeper[8] isEqualToString:@"sleep"] && [sleeper[2] isEqualToString:@"0"]
            && [sleeper[5] length] == 0 && [sleeper[4] longLongValue] > 0, "with its executable, name and memory");
        check([listener[5] isEqualToString:ports] && [text() hasPrefix:[NSString stringWithFormat:@"1\t%d\t1\n", port]],
            "the port it listens on, which is taken");
        check(![[stubborn componentsJoinedByString:@"\t"] containsString:@"trap"] && ![[listener componentsJoinedByString:@"\t"] containsString:@"-l"],
            "no arguments are read");

        // It spends all it is given, in the units of this Mac: what is read agrees
        // with what the system charges it for when it ends.
        int before = readings;
        check(read_until(8, ^BOOL { return readings >= before + 2; }), "it keeps reading");
        long long spent = [line(kids[2])[3] longLongValue];
        check([line(kids[0])[3] longLongValue] < 30, "one asleep spends about nothing");
        struct rusage use = { 0 };
        double lived = now() - born;
        kill(kids[2], SIGKILL);
        wait4(kids[2], NULL, 0, &use);
        kids[2] = 0;
        double charged = (use.ru_utime.tv_sec + use.ru_stime.tv_sec + (use.ru_utime.tv_usec + use.ru_stime.tv_usec) / 1e6) / lived * 1000;
        check(spent > charged * 0.6 && spent < charged * 1.6 && spent <= 1100, "one that spends a processor says what it is charged");
        printf("     (read %.1f %%, charged %.1f %%)\n", spent / 10.0, charged / 10);

        // Another port, free.
        int other = free_port();
        vlad_process_watch((uint64_t)other);
        check(read_until(3, ^BOOL { return [text() hasPrefix:[NSString stringWithFormat:@"1\t%d\t0\n", other]]; }), "a free port is said to be free");

        told();
        NSString *mine = who(sleeper);
        NSString *later = [NSString stringWithFormat:@"%@\t%lld\t%@", sleeper[0], [sleeper[1] longLongValue] + 1, sleeper[7]];
        NSString *elsewhere = [NSString stringWithFormat:@"%@\t%@\t/bin/cat", sleeper[0], sleeper[1]];
        check(end(0, later) == 0 && [told() isEqualToArray:@[@(VLAD_DEED_PROCESS_GONE)]] && end(1, elsewhere) == 0
            && [told() isEqualToArray:@[@(VLAD_DEED_PROCESS_GONE)]] && alive(0), "another start or executable: left alone and said to be gone");
        check(end(3, mine) == 0 && end(0, @"nonsense") == 0 && end(0, @"0\t1\t/bin/sleep") == 0 && end(0, @"1\t1\t/sbin/launchd") == 0
            && end(1, @"-5\t1\t/bin/sleep") == 0 && alive(0), "what is not understood, and numbers of 1 or under, do nothing");
        told();
        check(end(2, mine) == 1 && alive(0), "watching one sends it nothing");

        check(end(0, mine) == 1 && gone(0, 3), "asked to end, it goes");
        check(end(0, mine) == 0 && [told() containsObject:@(VLAD_DEED_PROCESS_GONE)], "and then it is said to be gone");

        NSString *deaf = who(stubborn);
        check(end(0, deaf) == 1, "one that ignores SIGTERM is asked");
        check(read_until(2, ^BOOL { return ([line(kids[1])[2] intValue] & 2) != 0; }) && !([line(kids[1])[2] intValue] & 4), "and marked as asked");
        check([told() count] == 0, "it is given time");
        pump(1.2);
        check([told() isEqualToArray:@[@(VLAD_DEED_PROCESS_STILL)]] && alive(1), "then it is said to be still running");
        check(read_until(3, ^BOOL { return ([line(kids[1])[2] intValue] & 4) != 0; }), "and marked as such, to offer forcing");
        check(end(1, deaf) == 1 && gone(1, 3), "forced, it goes");

        vlad_process_stop();
        pump(0.3);
        listen_to();
        readings = 0;
        pump(2.5);
        listen_to();
        check(readings == 0 && vlad_process_take(NULL, 0) == 0, "stopped, nothing more is read");

        sweep();
        printf(failed ? "%d failed\n" : "all good\n", failed);
        return failed ? 1 : 0;
    }
}
