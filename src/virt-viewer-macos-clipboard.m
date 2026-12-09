/* SPDX-License-Identifier: GPL-2.0-or-later */

#import <AppKit/AppKit.h>
#include <gtk/gtk.h>

#include "virt-viewer-macos-clipboard.h"

void
virt_viewer_macos_clipboard_sync(gint64 *last_change)
{
#ifdef GDK_WINDOWING_QUARTZ
    @autoreleasepool {
        if (![NSApp isActive])
            return;

        gint64 change = [[NSPasteboard generalPasteboard] changeCount];
        if (*last_change == change)
            return;

        *last_change = change;
        GtkClipboard *clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
        /* Refresh Quartz's ownership state and avoid echoing guest data. */
        if (gtk_clipboard_get_owner(clipboard) != NULL)
            return;

        /* GTK Quartz does not emit this signal for external pasteboard writes. */
        GdkEvent *event = gdk_event_new(GDK_OWNER_CHANGE);
        event->owner_change.reason = GDK_OWNER_CHANGE_NEW_OWNER;
        event->owner_change.selection = GDK_SELECTION_CLIPBOARD;
        g_signal_emit_by_name(clipboard, "owner-change", event);
        gdk_event_free(event);
    }
#else
    (void)last_change;
#endif
}
