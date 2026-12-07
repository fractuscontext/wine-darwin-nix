/*
 * SPDX-FileCopyrightText: 2026 Claire Tam <claire2026t@posteo.net>
 *
 * SPDX-License-Identifier: GPL-3.0-only
 */

/* Which addresses a program without the cross-architecture entitlement can map memory at.
 * Asks for one page at fixed addresses from 0 to 2TB, every 4GB, plus the addresses Wine and
 * Hadron use, with mach_vm_allocate(VM_FLAGS_FIXED). That returns an error instead of
 * replacing what's there, and unlike mmap(MAP_FIXED) it doesn't get the process killed.
 * Prints each run of addresses with the same result, then the single addresses. */

#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <stdio.h>
#include <unistd.h>

static kern_return_t try_map( mach_vm_address_t addr )
{
    mach_vm_address_t at = addr;
    kern_return_t kr = mach_vm_allocate( mach_task_self(), &at, getpagesize(), VM_FLAGS_FIXED );

    if (kr == KERN_SUCCESS) mach_vm_deallocate( mach_task_self(), at, getpagesize() );
    return kr;
}

static const char *result( kern_return_t kr )
{
    return kr == KERN_SUCCESS ? "mapped" : mach_error_string( kr );
}

int main( void )
{
    static const struct { mach_vm_address_t addr; const char *what; } named[] =
    {
        { 0x10000,       "start of Windows memory (stock Wine)" },
        { 0x7ffe0000,    "KUSER_SHARED_DATA (Windows)" },
        { 0x200000000,   "end of Wine's low allocation range" },
        { 0x6ffffe0000,  "just below 0x7000000000" },
        { 0x7000000000,  "start of Windows memory (Hadron 0001)" },
        { 0x1007ffe0000, "KUSER_SHARED_DATA (Hadron 0001)" },
    };
    const mach_vm_address_t step = 0x100000000, end = 0x20000000000;
    mach_vm_address_t addr, run_start = 0;
    kern_return_t run_kr = try_map( 0 ), kr;
    unsigned int i;

    printf( "%d-byte pages, one page every 4GB:\n", getpagesize() );
    for (addr = step; addr <= end; addr += step)
    {
        kr = addr < end ? try_map( addr ) : run_kr + 1;
        if (kr == run_kr) continue;
        printf( "  %#14llx-%#14llx  %s\n", run_start, addr - step, result( run_kr ) );
        run_start = addr;
        run_kr = kr;
    }

    printf( "single addresses:\n" );
    for (i = 0; i < sizeof(named) / sizeof(named[0]); i++)
        printf( "  %#14llx  %-12s  %s\n", named[i].addr, result( try_map( named[i].addr )),
                named[i].what );
    return 0;
}
