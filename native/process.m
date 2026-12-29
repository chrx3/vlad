// The processes of the user, for process.blood: what each uses of the processor
// and of memory and which TCP ports it listens on, read with libproc away from
// the main thread and only while asked for, and ending one. Nothing is run, no
// arguments are read, and nothing is written to disk or to a log.
#import <AppKit/AppKit.h>
#include <arpa/inet.h>
#include <errno.h>
#include <libproc.h>
#include <mach/mach_time.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdatomic.h>
#include <string.h>
#include <sys/proc.h>
#include <sys/proc_info.h>
#include <sys/socket.h>

#import "vlad.h"

// As in process.blood.
enum { PROC_SPARED = 1, PROC_ASKED = 2, PROC_STUBBORN = 4 };
// How it is told to end: SIGTERM, SIGKILL, or only watched, for an app that
// quit.m was asked to quit.
enum { PROC_TERM = 0, PROC_KILL = 1, PROC_WATCH = 2 };

// Between two readings of the processor, and between refreshes.
static const double PROC_FIRST = 0.5, PROC_EVERY = 2.0;
// How long a process has to go before it is said to be still running.
static const double PROC_WAIT = 5;
enum { PROC_MOST = 2000, PROC_FDS = 4096, PROC_PORTS = 16 };

static double wait_for = PROC_WAIT;
// What stands for Vlad: its process, whose children are its own.
static pid_t ourselves;

// The main thread's.
static NSData *listed;
static NSString *body;
static uint64_t turn;
// The port asked about, read by the queue too.
static _Atomic uint64_t probed;
static dispatch_source_t clock_of;
// Those asked to end: who, to when, in seconds since boot.
static NSMutableDictionary<NSString *, NSNumber *> *asked;

// The queue's.
static NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *before;

static dispatch_queue_t proc_queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("vlad.process", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    });
    return queue;
}

static pid_t proc_self(void) { return ourselves ? ourselves : getpid(); }

// For tools/check_process.m, whose own children would be spared as Vlad's: with
// "self" this process stands for Vlad, and "wait" are the seconds one is given
// to go. Zero puts the real ones back.
void vlad_process_pretend(int self, double wait) {
    ourselves = self;
    wait_for = wait > 0 ? wait : PROC_WAIT;
}

static uint64_t proc_nanos(uint64_t ticks) {
    static mach_timebase_info_data_t base;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ mach_timebase_info(&base); });
    return (uint64_t)((__uint128_t)ticks * base.numer / base.denom);
}

static double proc_seconds(void) { return (double)clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1e9; }

static BOOL proc_info(pid_t pid, struct proc_bsdinfo *out) {
    return pid > 1 && proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, out, sizeof *out) == sizeof *out;
}

static uint64_t proc_started(const struct proc_bsdinfo *info) {
    return (uint64_t)info->pbi_start_tvsec * 1000000 + info->pbi_start_tvusec;
}

static NSString *proc_path(pid_t pid) {
    char raw[PROC_PIDPATHINFO_MAXSIZE];
    int n = proc_pidpath(pid, raw, sizeof raw);
    if (n <= 0) return @"";
    NSString *path = [[NSString alloc] initWithBytes:raw length:(NSUInteger)n encoding:NSUTF8StringEncoding];
    if (!path || [path rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return @"";
    return path;
}

// Of this user, and not of anyone's on its behalf.
static BOOL proc_mine(const struct proc_bsdinfo *info) { return info->pbi_uid == getuid() && info->pbi_ruid == getuid(); }

// Vlad and everything that came out of it.
static BOOL proc_ours(pid_t pid) {
    pid_t self = proc_self();
    for (int depth = 0; pid > 1 && depth < 64; depth++) {
        if (pid == self) return YES;
        struct proc_bsdinfo info;
        if (!proc_info(pid, &info)) return NO;
        pid = (pid_t)info.pbi_ppid;
    }
    return NO;
}

// What is never ended: the system's own, and what cannot be told.
int vlad_process_spared(const char *path, int pid) {
    if (pid <= 1 || !path || path[0] != '/') return 1;
    static const char *folders[] = { "/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/" };
    for (size_t i = 0; i < 4; i++) if (!strncmp(path, folders[i], strlen(folders[i]))) return 1;
    static const char *names[] = { "launchd", "loginwindow", "WindowServer", "Finder", "Dock", "SystemUIServer",
        "ControlCenter", "cfprefsd" };
    const char *name = strrchr(path, '/') + 1;
    for (size_t i = 0; i < 8; i++) if (!strcasecmp(name, names[i])) return 1;
    return 0;
}

// The TCP ports it listens on, without repeats; says how many.
static int proc_ports(pid_t pid, uint16_t *out) {
    int size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, NULL, 0);
    if (size <= 0) return 0;
    size = MIN(size + 8 * (int)sizeof(struct proc_fdinfo), PROC_FDS * (int)sizeof(struct proc_fdinfo));
    struct proc_fdinfo *fds = malloc((size_t)size);
    if (!fds) return 0;
    int n = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, fds, size) / (int)sizeof *fds, count = 0;
    for (int i = 0; i < n && count < PROC_PORTS; i++) {
        if (fds[i].proc_fdtype != PROX_FDTYPE_SOCKET) continue;
        struct socket_fdinfo socket;
        if (proc_pidfdinfo(pid, fds[i].proc_fd, PROC_PIDFDSOCKETINFO, &socket, sizeof socket) != sizeof socket) continue;
        if (socket.psi.soi_kind != SOCKINFO_TCP || socket.psi.soi_proto.pri_tcp.tcpsi_state != TSI_S_LISTEN) continue;
        uint16_t port = ntohs((uint16_t)socket.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport);
        BOOL had = !port;
        for (int k = 0; k < count; k++) had |= out[k] == port;
        if (!had) out[count++] = port;
    }
    free(fds);
    return count;
}

// The bundle it runs from, the outermost one, or empty.
static NSString *proc_bundle(NSString *path) {
    NSRange end = [path rangeOfString:@".app/Contents/"];
    return end.location == NSNotFound ? @"" : [path substringToIndex:end.location + 4];
}

// One line each: process number, when it started, whether it is spared, tenths of
// a percent of one processor, bytes of memory, its ports, its bundle, its
// executable and its name.
static NSString *proc_read(void) {
    static pid_t pids[PROC_MOST * 2];
    int bytes = proc_listpids(PROC_UID_ONLY, getuid(), pids, sizeof pids);
    NSMutableString *out = [NSMutableString string];
    NSMutableDictionary *now = [NSMutableDictionary dictionary];
    int listed_so_far = 0;
    for (int i = 0; i < bytes / (int)sizeof *pids && listed_so_far < PROC_MOST; i++) {
        pid_t pid = pids[i];
        struct proc_bsdinfo info;
        struct rusage_info_v4 use;
        if (!proc_info(pid, &info) || !proc_mine(&info) || info.pbi_status == SZOMB || proc_ours(pid)) continue;
        if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&use) != 0) continue;
        uint64_t started = proc_started(&info), spent = proc_nanos(use.ri_user_time + use.ri_system_time);
        double at = proc_seconds();
        NSString *mark = [NSString stringWithFormat:@"%d %llu", pid, started];
        NSArray<NSNumber *> *last = before[mark];
        // Too close to the last reading to say: what was said stays.
        uint64_t cpu = last ? last[2].unsignedLongLongValue : 0;
        double since = last ? at - last[1].doubleValue : 0;
        if (since >= PROC_FIRST * 0.8) {
            uint64_t more = spent > last[0].unsignedLongLongValue ? spent - last[0].unsignedLongLongValue : 0;
            cpu = (uint64_t)((double)more / (since * 1e9) * 1000 + 0.5);
            now[mark] = @[@(spent), @(at), @(cpu)];
        } else {
            now[mark] = last ?: @[@(spent), @(at), @0];
        }
        NSString *path = proc_path(pid);
        char own[2 * MAXCOMLEN + 1] = { 0 };
        NSString *name = path.length ? path.lastPathComponent : nil;
        if (!name.length && proc_name(pid, own, sizeof own - 1) > 0) name = [NSString stringWithUTF8String:own];
        name = vlad_reach_clean(name);
        if (!name.length) continue;
        uint16_t ports[PROC_PORTS];
        int held = proc_ports(pid, ports);
        NSMutableString *open = [NSMutableString string];
        for (int k = 0; k < held; k++) [open appendFormat:@"%s%u", k ? "," : "", ports[k]];
        [out appendFormat:@"%d\t%llu\t%d\t%llu\t%llu\t%@\t%@\t%@\t%@\n", pid, started,
            vlad_process_spared(path.UTF8String, pid) ? PROC_SPARED : 0, cpu, use.ri_phys_footprint, open, proc_bundle(path), path, name];
        listed_so_far++;
    }
    before = now;
    return out;
}

// Whether something holds that port, of whoever: it is tried to be taken and let
// go at once. Nothing is sent to it.
static BOOL proc_taken(uint16_t port) {
    BOOL taken = NO;
    for (int i = 0; i < 4 && !taken; i++) {
        BOOL six = i >= 2, any = i % 2;
        int fd = socket(six ? AF_INET6 : AF_INET, SOCK_STREAM, 0), yes = 1;
        if (fd < 0) continue;
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
        struct sockaddr_in four = { .sin_len = sizeof four, .sin_family = AF_INET, .sin_port = htons(port),
            .sin_addr.s_addr = htonl(any ? INADDR_ANY : INADDR_LOOPBACK) };
        struct sockaddr_in6 sixth = { .sin6_len = sizeof sixth, .sin6_family = AF_INET6, .sin6_port = htons(port),
            .sin6_addr = any ? in6addr_any : in6addr_loopback };
        int done = six ? bind(fd, (struct sockaddr *)&sixth, sizeof sixth) : bind(fd, (struct sockaddr *)&four, sizeof four);
        taken = done != 0 && errno == EADDRINUSE;
        close(fd);
    }
    return taken;
}

// ---- publishing ----

// The first line has the port that was asked about and whether something holds
// it; then those of "proc_read", with what is known of those asked to end.
static void proc_publish(uint64_t port, BOOL taken) {
    NSMutableString *out = [NSMutableString stringWithFormat:@"1\t%llu\t%d\n", port, taken];
    for (NSString *line in [body componentsSeparatedByString:@"\n"]) {
        if (!line.length) continue;
        NSMutableArray<NSString *> *f = [[line componentsSeparatedByString:@"\t"] mutableCopy];
        NSNumber *when = asked[[NSString stringWithFormat:@"%@\t%@\t%@", f[0], f[1], f[7]]];
        if (when) {
            int flags = f[2].intValue | PROC_ASKED | (proc_seconds() - when.doubleValue >= wait_for ? PROC_STUBBORN : 0);
            f[2] = [NSString stringWithFormat:@"%d", flags];
        }
        [out appendFormat:@"%@\n", [f componentsJoinedByString:@"\t"]];
    }
    listed = [out dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    vlad_tell(VLAD_PROCESS, 0, 0);
}

static void proc_refresh(uint64_t mine) {
    NSString *text = proc_read();
    uint64_t port = atomic_load(&probed);
    BOOL taken = port && proc_taken((uint16_t)port);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (mine != turn) return;
        body = text;
        proc_publish(port, taken);
    });
}

// Looks again now, while they are being read.
static void proc_soon(void) {
    if (!clock_of) return;
    uint64_t mine = turn;
    dispatch_async(proc_queue(), ^{
        @autoreleasepool { proc_refresh(mine); }
    });
}

// Reads the processes from now until "stop", telling each time, and says whether
// something holds "port", 0 for none.
uint64_t vlad_process_watch(uint64_t port) {
    @autoreleasepool {
        if (port > 65535) port = 0;
        BOOL other = atomic_exchange(&probed, port) != port;
        if (clock_of) {
            if (other && body) proc_soon();
            return 1;
        }
        uint64_t mine = ++turn;
        dispatch_async(proc_queue(), ^{
            @autoreleasepool { before = nil; (void)proc_read(); }
        });
        clock_of = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, proc_queue());
        dispatch_source_set_timer(clock_of, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(PROC_FIRST * NSEC_PER_SEC)),
            (uint64_t)(PROC_EVERY * NSEC_PER_SEC), NSEC_PER_SEC / 10);
        dispatch_source_set_event_handler(clock_of, ^{
            @autoreleasepool { proc_refresh(mine); }
        });
        dispatch_resume(clock_of);
        return 1;
    }
}

// Writes what was read into "out" and says how many bytes it has, fitting or not.
uint64_t vlad_process_take(uint8_t *out, size_t cap) {
    if (listed.length && listed.length <= cap) memcpy(out, listed.bytes, listed.length);
    return listed.length;
}

uint64_t vlad_process_stop(void) {
    @autoreleasepool {
        turn++;
        if (clock_of) dispatch_source_cancel(clock_of);
        clock_of = nil;
        listed = nil;
        body = nil;
        atomic_store(&probed, 0);
        dispatch_async(proc_queue(), ^{ before = nil; });
        return 1;
    }
}

// ---- ending one ----

static void proc_told(uint64_t what) {
    dispatch_async(dispatch_get_main_queue(), ^{ vlad_tell(VLAD_DEED, what * 1000, 0); });
}

// The very one "who" tells of: its number, when it started and its executable.
static BOOL proc_same(pid_t pid, uint64_t started, NSString *path) {
    struct proc_bsdinfo info;
    return proc_info(pid, &info) && info.pbi_status != SZOMB && proc_started(&info) == started && [proc_path(pid) isEqualToString:path];
}

// Ends the process that "who" tells of, if it is still that one, of this user and
// not spared: it is looked at again right before the signal, which only ever goes
// to that one, never to a group. 1 if it was told to.
uint64_t vlad_process_end(uint64_t how, const uint8_t *who, size_t n) {
    @autoreleasepool {
        NSArray<NSString *> *f = [vlad_string(who, n) componentsSeparatedByString:@"\t"];
        if (how > PROC_WATCH || f.count != 3) return 0;
        long long number = f[0].longLongValue;
        if (number <= 1 || number > INT32_MAX) return 0;
        pid_t pid = (pid_t)number;
        uint64_t started = strtoull(f[1].UTF8String, NULL, 10);
        struct proc_bsdinfo info;
        if (!proc_same(pid, started, f[2])) {
            // An app just asked to quit may be gone already, which is as meant.
            if (how == PROC_WATCH) return 0;
            proc_told(VLAD_DEED_PROCESS_GONE);
            proc_soon();
            return 0;
        }
        if (!proc_info(pid, &info) || !proc_mine(&info) || proc_ours(pid) || vlad_process_spared(f[2].UTF8String, pid)) return 0;
        if (how != PROC_WATCH && kill(pid, how == PROC_KILL ? SIGKILL : SIGTERM) != 0) {
            proc_told(errno == ESRCH ? VLAD_DEED_PROCESS_GONE : VLAD_DEED_FAILED);
            proc_soon();
            return 0;
        }
        NSString *mark = [f componentsJoinedByString:@"\t"];
        if (!asked) asked = [NSMutableDictionary dictionary];
        asked[mark] = @(proc_seconds());
        NSString *path = f[2];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((wait_for + 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!proc_same(pid, started, path)) {
                [asked removeObjectForKey:mark];
                return;
            }
            // An app asked to quit is told of by quit.m.
            if (how != PROC_WATCH) proc_told(VLAD_DEED_PROCESS_STILL);
            proc_soon();
        });
        proc_soon();
        return 1;
    }
}
