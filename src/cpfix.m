// cpfix.dylib — loaded into the iOS simulator's processes by simcarplay. It only acts inside
// Apple's CarPlay processes, and only adds methods that are missing.
//
// iOS 27.x simulator runtimes ship CarPlay components that call methods the simulator's copy of
// CarKit doesn't implement, so they crash with "unrecognized selector":
//
// 1. CarPlay (DashBoard): -[DBEnvironmentConfiguration effectiveVehicleAppearancePreference] calls
//    -[CARSession appearancePreference]. Added here, returning 0 (follow the system appearance).
// 2. CarPlayTemplateUIHost (draws third-party CarPlay templates): -[CPSMapTemplateViewController
//    _updateShareButtonVisibility] calls -vehicleSupportsDestinationSharing on its
//    CPSDestinationSharingDelegate. Added to classes that adopt that protocol but lack it,
//    returning NO (the simulated car doesn't support destination sharing).
//
// On runtimes that already have these methods nothing is changed.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <dlfcn.h>
#include <mach/mach_time.h>
#include <os/log.h>

static NSInteger cpfix_appearancePreference(id self, SEL _cmd) { return 0; }
static BOOL cpfix_no(id self, SEL _cmd) { return NO; }

static BOOL addIfMissing(Class cls, SEL sel, IMP imp, const char *types) {
  return cls && !class_getInstanceMethod(cls, sel) && class_addMethod(cls, sel, imp, types);
}

static void fixDashBoard(void) {
  dlopen("/System/Library/PrivateFrameworks/CarKit.framework/CarKit", RTLD_LAZY);
  BOOL added = addIfMissing(NSClassFromString(@"CARSession"), sel_registerName("appearancePreference"),
                            (IMP)cpfix_appearancePreference, "q16@0:8");
  os_log(OS_LOG_DEFAULT, "cpfix: CARSession appearancePreference %{public}s", added ? "added" : "not needed");
}

static void fixTemplateHost(void) {
  dlopen("/System/Library/PrivateFrameworks/CarPlaySupport.framework/CarPlaySupport", RTLD_LAZY);
  Protocol *proto = objc_getProtocol("CPSDestinationSharingDelegate");
  SEL sel = sel_registerName("vehicleSupportsDestinationSharing");
  if (!proto) { os_log(OS_LOG_DEFAULT, "cpfix: CPSDestinationSharingDelegate not found"); return; }
  unsigned count = 0;
  Class *classes = objc_copyClassList(&count);
  for (unsigned i = 0; i < count; i++) {
    if (class_conformsToProtocol(classes[i], proto) && addIfMissing(classes[i], sel, (IMP)cpfix_no, "B16@0:8"))
      os_log(OS_LOG_DEFAULT, "cpfix: %{public}s vehicleSupportsDestinationSharing added", class_getName(classes[i]));
  }
  free(classes);
}

// 3. carkitd busy loop (all runtimes): -[CRCarPlayCapabilitiesManager _worker_queue_reloadSessionIfNeeded]
//    treats a session whose configuration has no accessory as "partial" and forces
//    -[CARSessionStatus _handleConfigurationUpdated], which builds a new session object that again has
//    no accessory, which triggers another reload: hundreds of times a second, 1-2 CPU cores. A
//    simulated car never has an accessory, so without one we allow one forced reload per 10 seconds.
static IMP origReload;
static uint64_t lastForcedReload;   // mach continuous time of the last reload we let through
static Ivar sessionIvar;            // the manager's current session (the ivar the original method reads)
#define RELOAD_INTERVAL_SECONDS 10

// Returns the (possibly reloaded) session; its caller, -_worker_queue_setSession:, then skips a
// session that still has no accessory ("skipping partial session").
static id cpfix_reloadSessionIfNeeded(id self, SEL _cmd) {
  id session = sessionIvar ? object_getIvar(self, sessionIvar) : nil;
  id config = [session respondsToSelector:sel_registerName("configuration")]
                  ? ((id (*)(id, SEL))objc_msgSend)(session, sel_registerName("configuration")) : nil;
  BOOL hasAccessory = [config respondsToSelector:sel_registerName("hasAccessory")] &&
                      ((BOOL (*)(id, SEL))objc_msgSend)(config, sel_registerName("hasAccessory"));
  if (hasAccessory) return ((id (*)(id, SEL))origReload)(self, _cmd);   // real accessory: untouched

  // No accessory (always the case in the simulator): let one forced reload through per interval.
  // Returning the current session (possibly nil) makes the caller log "skipping partial session".
  static mach_timebase_info_data_t tb;
  if (!tb.denom) mach_timebase_info(&tb);
  uint64_t now = mach_continuous_time();
  uint64_t elapsedNs = (now - lastForcedReload) * tb.numer / tb.denom;
  if (lastForcedReload && elapsedNs < (uint64_t)RELOAD_INTERVAL_SECONDS * NSEC_PER_SEC) return session;
  lastForcedReload = now;
  return ((id (*)(id, SEL))origReload)(self, _cmd);
}

static void fixCarKitDaemon(void) {
  Class cls = NSClassFromString(@"CRCarPlayCapabilitiesManager");
  unsigned n = 0;
  Ivar *ivars = class_copyIvarList(cls, &n);
  for (unsigned i = 0; i < n; i++) {
    const char *type = ivar_getTypeEncoding(ivars[i]);
    // Prefer the ivar typed CARSession; fall back to one named like "session".
    if (type && strstr(type, "CARSession\"")) { sessionIvar = ivars[i]; break; }
    if (!sessionIvar && strcasestr(ivar_getName(ivars[i]), "session") && type && type[0] == '@') sessionIvar = ivars[i];
  }
  free(ivars);
  Method m = class_getInstanceMethod(cls, sel_registerName("_worker_queue_reloadSessionIfNeeded"));
  if (m && sessionIvar) origReload = method_setImplementation(m, (IMP)cpfix_reloadSessionIfNeeded);
  os_log(OS_LOG_DEFAULT, "cpfix: carkitd reload loop guard %{public}s (session ivar %{public}s)",
         (m && sessionIvar) ? "installed" : "not installed", sessionIvar ? ivar_getName(sessionIvar) : "none");
}

__attribute__((constructor)) static void cpfix_init(void) {
  NSString *proc = NSProcessInfo.processInfo.processName;
  if ([proc isEqualToString:@"carkitd"]) fixCarKitDaemon();
  else if ([proc isEqualToString:@"CarPlay"]) fixDashBoard();
  else if ([proc isEqualToString:@"CarPlayTemplateUIHost"]) {
    // Classes from the host executable and frameworks it loads later register after we run,
    // so fix once now and again once the app has finished launching.
    fixTemplateHost();
    dispatch_async(dispatch_get_main_queue(), ^{ fixTemplateHost(); });
  }
}
