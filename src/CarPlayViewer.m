// CarPlay Viewer — shows one simulator screen in a Mac window with touch input, using
// Xcode's own SimulatorKit display view (the same view the old Simulator app used).
//   CarPlayViewer <udid> [screenID]
// Uses private Xcode frameworks, so it can break with a future Xcode.
#import <AppKit/AppKit.h>
#import <objc/message.h>
#include <dlfcn.h>

// SimulatorKit is a Swift framework built with library evolution. Its Swift-only entry points are
// called with the Swift calling convention: `self` in the swift_context register, thrown errors
// in swift_error_result, and the resilient ScreenInputDevice struct returned/passed indirectly.
typedef void (*ConnectFn)(id screen, const uintptr_t *inputs,
                          __attribute__((swift_context)) id self,
                          __attribute__((swift_error_result)) void **error) __attribute__((swiftcall));
typedef void (*InputGetterFn)(__attribute__((swift_indirect_result)) uintptr_t *out) __attribute__((swiftcall));

@interface NSObject (SimulatorKitDecls)
- (instancetype)initWithDevice:(id)device screenID:(unsigned)screenID;
- (void)setDevice:(id)device;
@end

static id gView, gScreen;

static void fail(NSString *msg) {
  fprintf(stderr, "CarPlay Viewer: %s\n", msg.UTF8String);
  NSAlert *a = [NSAlert new];
  a.messageText = @"CarPlay Viewer";
  a.informativeText = msg;
  [a runModal];
  exit(1);
}

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    if (argc < 2) fail(@"Start it with: simcarplay on");
    unsigned screenID = argc > 2 ? (unsigned)atoi(argv[2]) : 2;

    NSString *devDir = NSProcessInfo.processInfo.environment[@"DEVELOPER_DIR"];
    if (!devDir.length) devDir = @"/Applications/Xcode.app/Contents/Developer";
    NSString *skPath = [devDir stringByAppendingPathComponent:@"../SharedFrameworks/SimulatorKit.framework/SimulatorKit"];
    if (!dlopen("/Library/Developer/PrivateFrameworks/CoreSimulator.framework/CoreSimulator", RTLD_NOW)) fail(@"Cannot load CoreSimulator.");
    void *sk = dlopen(skPath.fileSystemRepresentation, RTLD_NOW);
    if (!sk) fail([NSString stringWithFormat:@"Cannot load SimulatorKit from %@", skPath]);

    NSError *err = nil;
    id ctx = ((id (*)(id, SEL, id, NSError **))objc_msgSend)(NSClassFromString(@"SimServiceContext"), sel_getUid("sharedServiceContextForDeveloperDir:error:"), devDir, &err);
    id set = ((id (*)(id, SEL, NSError **))objc_msgSend)(ctx, sel_getUid("defaultDeviceSetWithError:"), &err);
    id dev = ((NSDictionary *(*)(id, SEL))objc_msgSend)(set, sel_getUid("devicesByUDID"))[[[NSUUID alloc] initWithUUIDString:@(argv[1])]];
    if (!dev) fail([NSString stringWithFormat:@"Simulator %s not found.", argv[1]]);

    gScreen = [[NSClassFromString(@"SimulatorKit.SimDeviceScreen") alloc] initWithDevice:dev screenID:screenID];
    if (!gScreen) fail([NSString stringWithFormat:@"The simulator has no screen %u.", screenID]);

    NSRect frame = NSMakeRect(0, 0, 720, 480);
    gView = [[NSClassFromString(@"SimulatorKit.SimDisplayView") alloc] initWithFrame:frame];
    [gView setDevice:dev];

    InputGetterFn digitizer = (InputGetterFn)dlsym(sk, "$s12SimulatorKit14SimDisplayViewC17ScreenInputDeviceV9digitizerAEvgZ");
    ConnectFn connect = (ConnectFn)dlsym(sk, "$s12SimulatorKit14SimDisplayViewC7connect6screen6inputsyAA0C12DeviceScreenC_AC0j5InputI0VtKFTj");
    if (!digitizer || !connect) fail(@"This Xcode's SimulatorKit doesn't have the expected display API.");
    uintptr_t inputs[4] = {0};
    digitizer(inputs);
    void *swiftErr = NULL;
    connect(gScreen, inputs, gView, &swiftErr);
    if (swiftErr) fail(@"Connecting to the CarPlay screen failed.");

    NSString *name = ((id (*)(id, SEL))objc_msgSend)(dev, sel_getUid("name"));
    NSWindow *w = [[NSWindow alloc] initWithContentRect:frame
                                              styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable
                                                backing:NSBackingStoreBuffered defer:NO];
    w.title = [NSString stringWithFormat:@"CarPlay — %@", name];
    w.contentView = gView;
    w.contentAspectRatio = frame.size;
    w.releasedWhenClosed = NO;
    [w center];
    [w makeKeyAndOrderFront:nil];
    [[NSNotificationCenter defaultCenter] addObserverForName:NSWindowWillCloseNotification object:w queue:nil
                                                  usingBlock:^(NSNotification *n) { [NSApp terminate:nil]; }];
    [NSApp activateIgnoringOtherApps:YES];
    [NSApp run];
  }
  return 0;
}
