// simcarplayctl — host-side helper used by the simcarplay script.
//   simcarplayctl session <udid> on|off   start/stop the simulator's CarPlay session (-[SimDevice enableCarPlay:error:])
//   simcarplayctl touch <udid>            register the CarPlay touch input device (IndigoHIDMessageToCreateCarPlayService)
// Uses Xcode's private CoreSimulator and SimulatorKit frameworks, so it can break with a future Xcode.
#import <Foundation/Foundation.h>
#import <objc/message.h>
#include <dlfcn.h>

#define CORESIM "/Library/Developer/PrivateFrameworks/CoreSimulator.framework/CoreSimulator"

// The Xcode to use: $DEVELOPER_DIR, else whatever `xcode-select -p` points to (Xcode may be
// installed under any name, e.g. Xcode-beta.app), else the default location.
static NSString *developerDir(void) {
  NSString *d = NSProcessInfo.processInfo.environment[@"DEVELOPER_DIR"];
  if (d.length) return d;
  FILE *p = popen("/usr/bin/xcode-select -p 2>/dev/null", "r");
  char buf[PATH_MAX] = {0};
  if (p) { if (!fgets(buf, sizeof buf, p)) buf[0] = 0; pclose(p); }
  NSString *sel = [@(buf) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  return [sel hasSuffix:@".app/Contents/Developer"] ? sel : @"/Applications/Xcode.app/Contents/Developer";
}

static id findDevice(const char *udid) {
  NSError *err = nil;
  id ctx = ((id (*)(id, SEL, id, NSError **))objc_msgSend)(NSClassFromString(@"SimServiceContext"), sel_getUid("sharedServiceContextForDeveloperDir:error:"), developerDir(), &err);
  id set = ctx ? ((id (*)(id, SEL, NSError **))objc_msgSend)(ctx, sel_getUid("defaultDeviceSetWithError:"), &err) : nil;
  NSDictionary *byUDID = set ? ((id (*)(id, SEL))objc_msgSend)(set, sel_getUid("devicesByUDID")) : nil;
  NSUUID *u = [[NSUUID alloc] initWithUUIDString:@(udid)];
  return u ? byUDID[u] : nil;
}

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    if (argc < 3) { fprintf(stderr, "usage: simcarplayctl session <udid> on|off | touch <udid>\n"); return 2; }
    if (!dlopen(CORESIM, RTLD_NOW)) { fprintf(stderr, "cannot load CoreSimulator: %s\n", dlerror()); return 1; }
    id dev = findDevice(argv[2]);
    if (!dev) { fprintf(stderr, "simulator %s not found\n", argv[2]); return 1; }

    if (!strcmp(argv[1], "session") && argc == 4) {
      BOOL on = !strcmp(argv[3], "on");
      NSError *err = nil;
      BOOL ok = ((BOOL (*)(id, SEL, BOOL, NSError **))objc_msgSend)(dev, sel_getUid("enableCarPlay:error:"), on, &err);
      if (!ok) { fprintf(stderr, "CarPlay session %s failed: %s\n", on ? "start" : "stop", err.localizedDescription.UTF8String); return 1; }
      return 0;
    }

    if (!strcmp(argv[1], "touch")) {
      NSString *sk = [developerDir() stringByAppendingPathComponent:@"../SharedFrameworks/SimulatorKit.framework/SimulatorKit"];
      void *h = dlopen(sk.fileSystemRepresentation, RTLD_NOW);
      if (!h) { fprintf(stderr, "cannot load SimulatorKit: %s\n", dlerror()); return 1; }
      void *(*make)(BOOL) = dlsym(h, "IndigoHIDMessageToCreateCarPlayService");
      Class hidClass = NSClassFromString(@"SimulatorKit.SimDeviceLegacyHIDClient");
      if (!make || !hidClass) { fprintf(stderr, "SimulatorKit is missing the CarPlay HID API\n"); return 1; }
      NSError *err = nil;
      id client = ((id (*)(id, SEL, id, NSError **))objc_msgSend)([hidClass alloc], sel_getUid("initWithDevice:error:"), dev, &err);
      if (!client) { fprintf(stderr, "HID client: %s\n", err.localizedDescription.UTF8String); return 1; }
      dispatch_semaphore_t done = dispatch_semaphore_create(0);
      __block NSError *sendErr = nil;
      ((void (*)(id, SEL, void *, BOOL, id, id))objc_msgSend)(client, sel_getUid("sendWithMessage:freeWhenDone:completionQueue:completion:"),
          make(NO), YES, dispatch_get_global_queue(0, 0), ^(NSError *e) { sendErr = e; dispatch_semaphore_signal(done); });
      if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) { fprintf(stderr, "touch device: timed out\n"); return 1; }
      if (sendErr) { fprintf(stderr, "touch device: %s\n", sendErr.localizedDescription.UTF8String); return 1; }
      return 0;
    }
    fprintf(stderr, "unknown command\n");
    return 2;
  }
}
