/*
 * VORTEX: Linux link-check stand-ins for what Xcode's libclang_rt.cc_kext.a provides to a macOS-target
 * (XNU_TARGET_OS_OSX) kernel link. Used ONLY by scripts/build-sweet-ios26-linux.sh; the CI kernel of
 * DC28088/ios-sweet links Apple's library instead.
 *  - __cxa_atexit: clang registers C++ global destructors with it on Mach-O; the kernel never exits, so
 *    registering nothing is what happens anyway. Returns 0.
 *  - __llvm_profile_*_internal: PGO data export of kexts (OSKextGrabPgoData). No profiling runtime here:
 *    size 0 and an error, so the sysctl reports no data.
 */
typedef unsigned long long u64;
int __cxa_atexit(void (*f)(void *), void *a, void *d) { (void)f; (void)a; (void)d; return 0; }
u64 __llvm_profile_get_size_for_buffer_internal(const char *a, const char *b, const char *c, const char *d,
    const char *e, const char *f, const char *g, const char *h, const char *i, const char *j, const char *k,
    const char *l) { (void)a;(void)b;(void)c;(void)d;(void)e;(void)f;(void)g;(void)h;(void)i;(void)j;(void)k;(void)l; return 0; }
int __llvm_profile_write_buffer_internal(char *buf, ...) { (void)buf; return -1; }
