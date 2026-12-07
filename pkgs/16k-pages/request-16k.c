/*
 * SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
 *
 * SPDX-License-Identifier: GPL-3.0-only
 */

/* Request 16K pages with the same switch as request-4k.c: replace this process with a copy of
 * itself (posix_spawn with POSIX_SPAWN_SETEXEC), but without asking for 4K pages, so the copy
 * gets the host's 16K pages. macOS has no attribute to ask for 16K pages; leaving out
 * posix_spawnattr_set_4k_page_size_np is how ntdll-16k.patch forces them on Wine. Built
 * without the cross-architecture entitlement (signed ad-hoc by the linker); prints the page size before
 * and after the switch, or the error if the switch returns. */

#include <crt_externs.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

int main( int argc, char *argv[] )
{
    char exe[PATH_MAX];
    uint32_t size = sizeof(exe);
    char *args[] = { exe, "switched", NULL };
    posix_spawnattr_t attr;
    int ret;

    if (argc > 1 && !strcmp( argv[1], "switched" ))
    {
        printf( "after the switch: %d-byte pages\n", getpagesize() );
        return 0;
    }

    printf( "before the switch: %d-byte pages\n", getpagesize() );
    fflush( stdout );
    if (_NSGetExecutablePath( exe, &size )) return 2;

    posix_spawnattr_init( &attr );
    posix_spawnattr_setflags( &attr, POSIX_SPAWN_SETEXEC );
    ret = posix_spawn( NULL, exe, NULL, &attr, args, *_NSGetEnviron() );
    posix_spawnattr_destroy( &attr );

    printf( "the switch returned: %s\n", strerror( ret ) );
    return 1;
}
