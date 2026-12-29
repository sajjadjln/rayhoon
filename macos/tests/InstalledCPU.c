#include <CoreGraphics/CoreGraphics.h>
#include <libproc.h>
#include <mach/mach_time.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// The accessory app's menu bar icon stays visible when its panel is hidden.
static int panel_visible(int pid) {
    CFArrayRef windows = CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID);
    if (!windows) return -1;
    int visible = 0;
    for (CFIndex i = 0; i < CFArrayGetCount(windows); ++i) {
        CFDictionaryRef win = CFArrayGetValueAtIndex(windows, i);
        CFNumberRef owner = CFDictionaryGetValue(win, kCGWindowOwnerPID);
        int value;
        if (!owner || !CFNumberGetValue(owner, kCFNumberIntType, &value) || value != pid) continue;
        CFDictionaryRef bounds = CFDictionaryGetValue(win, kCGWindowBounds);
        CGRect rect;
        if (bounds && CGRectMakeWithDictionaryRepresentation(bounds, &rect)
            && rect.size.width > 100 && rect.size.height > 100) {
            visible = 1;
            break;
        }
    }
    CFRelease(windows);
    return visible;
}

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    int pid = atoi(argv[1]);
    char path[PROC_PIDPATHINFO_MAXSIZE];
    if (pid <= 0 || proc_pidpath(pid, path, sizeof(path)) <= 0 ||
        strcmp(path, "/Applications/Rayhoon.app/Contents/MacOS/Rayhoon")) return 2;

    struct rusage_info_v4 first = {0}, r = {0};
    uint64_t start = 0;
    mach_timebase_info_data_t tb;
    mach_timebase_info(&tb);
    puts("seconds,avg_cpu_percent,footprint_MiB,resident_MiB,interrupt_wakeups,idle_wakeups");
    for (int i = 0; i <= 60; ++i) {
        if (i) sleep(1);
        if (panel_visible(pid) != 0) {
            fprintf(stderr, "Panel visible or visibility unknown. Discard this run.\n");
            return 3;
        }
        if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&r)) return 4;
        uint64_t now = mach_absolute_time();
        if (!i) {
            start = now;
            first = r;
        }
        if (r.ri_proc_start_abstime != first.ri_proc_start_abstime) return 5;
        double seconds = (now - start) * 1e-9 * tb.numer / tb.denom;
        uint64_t cpu = (r.ri_user_time - first.ri_user_time) + (r.ri_system_time - first.ri_system_time);
        printf("%.3f,%.6f,%.3f,%.3f,%llu,%llu\n", seconds, i ? 100.0 * cpu / (now - start) : 0,
            r.ri_phys_footprint / 1048576., r.ri_resident_size / 1048576.,
            r.ri_interrupt_wkups - first.ri_interrupt_wkups,
            r.ri_pkg_idle_wkups - first.ri_pkg_idle_wkups);
        fflush(stdout);
    }
}
