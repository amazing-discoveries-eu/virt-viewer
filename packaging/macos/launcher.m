#import <Cocoa/Cocoa.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void
set_bundle_path(const char *name, const char *root, const char *suffix)
{
    char path[PATH_MAX];
    if (snprintf(path, sizeof(path), "%s/%s", root, suffix) >= (int)sizeof(path) ||
        setenv(name, path, 1) != 0) {
        fprintf(stderr, "Unable to set %s\n", name);
        exit(1);
    }
}

static void
start_viewer(const char *file)
{
    char *args[3] = { getenv("REMOTE_VIEWER_EXECUTABLE"), (char *)file, NULL };
    execv(args[0], args);
    perror("Unable to start Remote Viewer");
    exit(1);
}

@interface LauncherDelegate : NSObject <NSApplicationDelegate>
@end

@implementation LauncherDelegate {
    NSString *_connectionFile;
}

- (BOOL)application:(NSApplication *)application openFile:(NSString *)filename
{
    (void)application;
    if (_connectionFile != nil)
        return NO;

    _connectionFile = [filename copy];
    return YES;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification
{
    (void)notification;
    // AppKit delivers the launch document to openFile: before this callback.
    start_viewer([_connectionFile fileSystemRepresentation]);
}
@end

int
main(int argc, char **argv)
{
    char executable[PATH_MAX];
    char resolved[PATH_MAX];
    uint32_t size = sizeof(executable);
    char *slash;

    if (_NSGetExecutablePath(executable, &size) != 0 ||
        realpath(executable, resolved) == NULL ||
        (slash = strrchr(resolved, '/')) == NULL) {
        fprintf(stderr, "Unable to locate the application bundle\n");
        return 1;
    }
    *slash = '\0';

    set_bundle_path("XDG_DATA_DIRS", resolved, "../Resources/share");
    set_bundle_path("REMOTE_VIEWER_LOCALE_DIR", resolved, "../Resources/share/locale");
    set_bundle_path("GTK_DATA_PREFIX", resolved, "../Resources");
    set_bundle_path("GTK_EXE_PREFIX", resolved, "../Resources");
    set_bundle_path("GTK_PATH", resolved, "../Resources");
    set_bundle_path("GDK_PIXBUF_MODULE_FILE", resolved,
                    "../Resources/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache");
    set_bundle_path("GTK_IM_MODULE_FILE", resolved,
                    "../Resources/lib/gtk-3.0/3.0.0/immodules.cache");
    set_bundle_path("GIO_EXTRA_MODULES", resolved, "../Resources/lib/gio/modules");
    set_bundle_path("GSETTINGS_SCHEMA_DIR", resolved, "../Resources/share/glib-2.0/schemas");
    set_bundle_path("FONTCONFIG_FILE", resolved, "../Resources/fonts.conf");
    set_bundle_path("GST_PLUGIN_SYSTEM_PATH_1_0", resolved,
                    "../Resources/opt/gstreamer/lib/gstreamer-1.0");
    set_bundle_path("GST_PLUGIN_SCANNER_1_0", resolved, "gst-plugin-scanner");
    if (getenv("SSL_CERT_FILE") == NULL &&
        setenv("SSL_CERT_FILE", "/etc/ssl/cert.pem", 0) != 0) {
        perror("Unable to set SSL_CERT_FILE");
        return 1;
    }

    set_bundle_path("REMOTE_VIEWER_EXECUTABLE", resolved, "RemoteViewer-bin");
    argv[0] = getenv("REMOTE_VIEWER_EXECUTABLE");
    if (argc > 1 && strncmp(argv[1], "-psn_", 5) != 0) {
        execv(argv[0], argv);
        perror("Unable to start Remote Viewer");
        return 1;
    }

    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        __attribute__((objc_precise_lifetime)) LauncherDelegate *delegate = [LauncherDelegate new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
