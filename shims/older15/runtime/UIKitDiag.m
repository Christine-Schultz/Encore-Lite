// Temporary UI visibility diagnostics for the iOS 15 test package.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#include <execinfo.h>
#include <stdio.h>
#include <string.h>

static NSString *diagPath(void) {
    NSString *dir = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [(dir ?: NSHomeDirectory()) stringByAppendingPathComponent:@"encore-diag.log"];
}
static void diagLine(NSString *s) {
    @autoreleasepool {
        NSString *line = [s stringByAppendingString:@"\n"];
        const char *path = diagPath().fileSystemRepresentation;
        FILE *f = fopen(path, "a");
        if (!f) { [[NSFileManager defaultManager] createFileAtPath:diagPath() contents:nil attributes:nil]; f = fopen(path, "a"); }
        if (!f) return;
        fputs(line.UTF8String, f);
        fclose(f);
    }
}
static void diagStack(NSString *why) {
    void *frames[32];
    int n = backtrace(frames, 32);
    NSMutableString *out = [NSMutableString stringWithFormat:@"  STACK %@", why];
    for (int i = 2; i < n && i < 22; i++) {
        Dl_info info;
        if (dladdr(frames[i], &info) && info.dli_fname) {
            uintptr_t off = (uintptr_t)frames[i] - (uintptr_t)info.dli_fbase;
            const char *base = strrchr(info.dli_fname, '/');
            [out appendFormat:@" %s+0x%lx", base ? base + 1 : info.dli_fname, (unsigned long)off];
        }
    }
    diagLine(out);
}
static NSString *diagClass(id obj) {
    if (!obj) return @"nil";
    if (object_isClass(obj)) return [NSString stringWithFormat:@"class:%s", class_getName(obj)];
    return [NSString stringWithFormat:@"%s", object_getClassName(obj)];
}
static NSString *diagSel(SEL sel) {
    const char *name = sel_getName(sel);
    return [NSString stringWithUTF8String:name ? name : "?"];
}
static BOOL looksBar(NSString *name) {
    return [name containsString:@"TabBar"] || [name containsString:@"Bottom"] || [name containsString:@"Docked"] ||
           [name containsString:@"Chrome"] || [name containsString:@"Hamburger"] || [name containsString:@"Menu"] ||
           [name containsString:@"NavBar"];
}
static long diagInt(id obj, const char *selName) {
    if (!obj || object_isClass(obj)) return -999;
    SEL sel = sel_registerName(selName);
    if (![obj respondsToSelector:sel]) return -999;
    @try { return ((long (*)(id, SEL))objc_msgSend)(obj, sel); } @catch (id e) { return -998; }
}
static NSString *diagProbe(id obj) {
    if (!obj) return @"nil";
    return [NSString stringWithFormat:@"%@ screen=%ld flags=%ld hidden=%ld", diagClass(obj),
            diagInt(obj, "aw_screenType"), diagInt(obj, "topNavConfigFlags"), diagInt(obj, "isTabBarHidden")];
}
static void diagSnapshot(NSString *why) {
    NSMutableString *out = [NSMutableString stringWithFormat:@"  SNAPSHOT %@", why];
    NSArray<UIWindow *> *windows = UIApplication.sharedApplication.windows;
    UIWindow *key = nil;
    for (UIWindow *w in windows) if (w.isKeyWindow) { key = w; break; }
    if (!key) key = UIApplication.sharedApplication.keyWindow;
    [out appendFormat:@" keyWindow=%@ frame=%@ root=%@ hidden=%d alpha=%g", diagClass(key), key ? NSStringFromCGRect(key.frame) : @"-",
                     diagClass(key.rootViewController), key.hidden, key.alpha];
    for (UIWindow *w in windows) {
        [out appendFormat:@"\n    window %@ frame=%@ hidden=%d alpha=%g level=%g root=%@", diagClass(w), NSStringFromCGRect(w.frame),
         w.hidden, w.alpha, w.windowLevel, diagClass(w.rootViewController)];
    }
    __block int found = 0;
    __block void (^walk)(UIView *, int);
    walk = ^(UIView *v, int depth) {
        if (!v || depth > 10 || found > 30) return;
        NSString *cn = [NSString stringWithUTF8String:object_getClassName(v)] ?: @"";
        if (looksBar(cn)) {
            [out appendFormat:@"\n    view %@ frame=%@ hidden=%d alpha=%g super=%@ window=%@",
             cn, NSStringFromCGRect(v.frame), v.hidden, v.alpha, diagClass(v.superview), diagClass(v.window)];
            found++;
        }
        for (UIView *child in v.subviews) walk(child, depth + 1);
    };
    if (key) walk(key, 0);
    if (!found) [out appendFormat:@"\n    (no bar views found; rootView=%@)", diagClass(key.rootViewController.view)];
    diagLine(out);
}

typedef void (*Bool1IMP)(id, SEL, BOOL);
typedef void (*Bool2IMP)(id, SEL, BOOL, id);
typedef void (*Bool3IMP)(id, SEL, BOOL, id, id);
typedef void (*Obj1IMP)(id, SEL, id);
typedef void (*Obj2IMP)(id, SEL, id, id);
typedef BOOL (*Ret1IMP)(id, SEL, id);
typedef BOOL (*Ret2IMP)(id, SEL, id, id);
typedef void (*PresentIMP)(id, SEL, id, BOOL, id);
typedef void (*PushIMP)(id, SEL, id, BOOL);
typedef void (*AppearIMP)(id, SEL, BOOL);
typedef void (*RectIMP)(id, SEL, CGRect);
typedef void (*CGFloatIMP)(id, SEL, CGFloat);
typedef void (*HiddenIMP)(id, SEL, BOOL);

#define MAXHOOK 128
static struct { Class cls; SEL sel; IMP orig; } gHooks[MAXHOOK];
static int gHookCount;
static IMP diagOriginal(id self, SEL sel) {
    for (Class cls = object_getClass(self); cls; cls = class_getSuperclass(cls))
        for (int i = 0; i < gHookCount; i++)
            if (gHooks[i].cls == cls && sel_isEqual(gHooks[i].sel, sel)) return gHooks[i].orig;
    return NULL;
}
static void diagHook(Class cls, SEL sel, IMP imp) {
    if (!cls || gHookCount >= MAXHOOK) return;
    unsigned int count = 0;
    Method *list = class_copyMethodList(cls, &count);
    BOOL declared = NO;
    for (unsigned int i = 0; i < count; i++) if (method_getName(list[i]) == sel) { declared = YES; break; }
    free(list);
    if (!declared) return;
    for (int i = 0; i < gHookCount; i++) if (gHooks[i].cls == cls && sel_isEqual(gHooks[i].sel, sel)) return;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    gHooks[gHookCount].cls = cls; gHooks[gHookCount].sel = sel; gHooks[gHookCount].orig = method_getImplementation(m); gHookCount++;
    method_setImplementation(m, imp);
}

static HiddenIMP gOrigUIViewHidden;
static CGFloatIMP gOrigUIViewAlpha;
static RectIMP gOrigUIViewFrame;
static void mySetHidden(id self, SEL _cmd, BOOL hidden) {
    NSString *cn = [NSString stringWithUTF8String:object_getClassName(self)] ?: @"";
    if (looksBar(cn) || [cn containsString:@"Window"]) {
        diagLine([NSString stringWithFormat:@"[%@ setHidden:%d]", cn, hidden]);
        diagStack(@"setHidden");
    }
    if (gOrigUIViewHidden) gOrigUIViewHidden(self, _cmd, hidden);
}
static void mySetAlpha(id self, SEL _cmd, CGFloat alpha) {
    NSString *cn = [NSString stringWithUTF8String:object_getClassName(self)] ?: @"";
    if (looksBar(cn)) {
        diagLine([NSString stringWithFormat:@"[%@ setAlpha:%g]", cn, alpha]);
        diagStack(@"setAlpha");
    }
    if (gOrigUIViewAlpha) gOrigUIViewAlpha(self, _cmd, alpha);
}
static void mySetFrame(id self, SEL _cmd, CGRect frame) {
    NSString *cn = [NSString stringWithUTF8String:object_getClassName(self)] ?: @"";
    if (looksBar(cn)) {
        diagLine([NSString stringWithFormat:@"[%@ setFrame:%@]", cn, NSStringFromCGRect(frame)]);
        diagStack(@"setFrame");
    }
    if (gOrigUIViewFrame) gOrigUIViewFrame(self, _cmd, frame);
}

static BOOL myShould1(id self, SEL _cmd, id a) {
    BOOL r = NO;
    IMP o = diagOriginal(self, _cmd);
    if (o) r = ((Ret1IMP)o)(self, _cmd, a);
    diagLine([NSString stringWithFormat:@"%@ %@(%@) = %d %@", diagClass(self), diagSel(_cmd), diagProbe(a), r, diagProbe(self)]);
    if (r) { diagStack(diagSel(_cmd)); diagSnapshot(@"shouldHide=YES"); }
    return r;
}
static BOOL myShould2(id self, SEL _cmd, id a, id b) {
    BOOL r = NO;
    IMP o = diagOriginal(self, _cmd);
    if (o) r = ((Ret2IMP)o)(self, _cmd, a, b);
    diagLine([NSString stringWithFormat:@"%@ %@(%@, %@) = %d %@", diagClass(self), diagSel(_cmd), diagProbe(a), diagProbe(b), r, diagProbe(self)]);
    if (r) { diagStack(diagSel(_cmd)); diagSnapshot(@"shouldHide=YES"); }
    return r;
}
static void myBool3(id self, SEL _cmd, BOOL hidden, id a, id b) {
    diagLine([NSString stringWithFormat:@"%@ %@(%d, %@, %@) %@", diagClass(self), diagSel(_cmd), hidden, diagProbe(a), diagProbe(b), diagProbe(self)]);
    diagStack(diagSel(_cmd));
    diagSnapshot(@"before visibility");
    IMP o = diagOriginal(self, _cmd);
    if (o) ((Bool3IMP)o)(self, _cmd, hidden, a, b);
    diagSnapshot(@"after visibility");
}
static void myBool2(id self, SEL _cmd, BOOL hidden, id a) {
    diagLine([NSString stringWithFormat:@"%@ %@(%d, %@) %@", diagClass(self), diagSel(_cmd), hidden, diagProbe(a), diagProbe(self)]);
    diagStack(diagSel(_cmd));
    IMP o = diagOriginal(self, _cmd);
    if (o) ((Bool2IMP)o)(self, _cmd, hidden, a);
}
static void myBool1(id self, SEL _cmd, BOOL value) {
    diagLine([NSString stringWithFormat:@"%@ %@(%d)", diagClass(self), diagSel(_cmd), value]);
    if (value) { diagStack(diagSel(_cmd)); diagSnapshot(@"before bool"); }
    IMP o = diagOriginal(self, _cmd);
    if (o) ((Bool1IMP)o)(self, _cmd, value);
    if (value) diagSnapshot(@"after bool");
}
static void myObj1(id self, SEL _cmd, id a) {
    diagLine([NSString stringWithFormat:@"%@ %@(%@)", diagClass(self), diagSel(_cmd), diagClass(a)]);
    diagStack(diagSel(_cmd));
    IMP o = diagOriginal(self, _cmd);
    if (o) ((Obj1IMP)o)(self, _cmd, a);
}
static void myObj2(id self, SEL _cmd, id a, id b) {
    diagLine([NSString stringWithFormat:@"%@ %@(%@, %@)", diagClass(self), diagSel(_cmd), diagClass(a), diagClass(b)]);
    diagStack(diagSel(_cmd));
    IMP o = diagOriginal(self, _cmd);
    if (o) ((Obj2IMP)o)(self, _cmd, a, b);
}

static PresentIMP gOrigPresent;
static AppearIMP gOrigWillAppear, gOrigDidAppear;
static PushIMP gOrigPush, gOrigSetVCs;
static void (*gOrigKeyWindow)(id, SEL);
static void myPresent(id self, SEL _cmd, id vc, BOOL animated, id completion) {
    diagLine([NSString stringWithFormat:@"present %@ from %@ animated=%d", diagClass(vc), diagClass(self), animated]);
    diagStack(@"present");
    if (gOrigPresent) gOrigPresent(self, _cmd, vc, animated, completion);
    diagSnapshot(@"after present");
}
static void myPush(id self, SEL _cmd, id vc, BOOL animated) {
    diagLine([NSString stringWithFormat:@"push %@ on %@ animated=%d", diagClass(vc), diagClass(self), animated]);
    diagStack(@"push");
    if (gOrigPush) gOrigPush(self, _cmd, vc, animated);
}
static void mySetVCs(id self, SEL _cmd, id vcs, BOOL animated) {
    diagLine([NSString stringWithFormat:@"setViewControllers on %@ animated=%d", diagClass(self), animated]);
    diagStack(@"setVCs");
    if (gOrigSetVCs) gOrigSetVCs(self, _cmd, vcs, animated);
}
static void diagAppear(id self, SEL _cmd, BOOL animated, AppearIMP orig) {
    NSString *cn = [NSString stringWithUTF8String:object_getClassName(self)] ?: @"";
    if ([cn containsString:@"Hamburger"] || [cn containsString:@"Menu"] || [cn containsString:@"TabBar"] ||
        [cn containsString:@"BottomNav"] || [cn containsString:@"DockedTab"]) {
        UIViewController *vc = (UIViewController *)self;
        UIViewController *tab = nil;
        @try { tab = vc.tabBarController; } @catch (id e) {}
        diagLine([NSString stringWithFormat:@"%@ %@ parent=%@ nav=%@ tab=%@ hidesBottom=%d %@",
                  diagSel(_cmd), diagClass(self), diagClass(vc.parentViewController), diagClass(vc.navigationController),
                  diagClass(tab), vc.hidesBottomBarWhenPushed, diagProbe(self)]);
        diagStack(diagSel(_cmd));
        diagSnapshot(@"appear");
    }
    if (orig) orig(self, _cmd, animated);
}
static void myWillAppear(id self, SEL _cmd, BOOL animated) { diagAppear(self, _cmd, animated, gOrigWillAppear); }
static void myDidAppear(id self, SEL _cmd, BOOL animated) { diagAppear(self, _cmd, animated, gOrigDidAppear); }
static void myKeyWindow(id self, SEL _cmd) {
    diagLine([NSString stringWithFormat:@"makeKeyAndVisible %@ frame=%@ root=%@", diagClass(self), NSStringFromCGRect(((UIWindow *)self).frame), diagClass(((UIWindow *)self).rootViewController)]);
    diagStack(@"makeKeyAndVisible");
    if (gOrigKeyWindow) gOrigKeyWindow(self, _cmd);
    diagSnapshot(@"after makeKeyAndVisible");
}

__attribute__((constructor))
static void installDiag(void) {
    @autoreleasepool {
        diagLine([NSString stringWithFormat:@"=== diag %@ ===", NSBundle.mainBundle.bundleIdentifier]);
        Class view = UIView.class;
        Method m = class_getInstanceMethod(view, sel_registerName("setHidden:"));
        if (m) gOrigUIViewHidden = (HiddenIMP)method_setImplementation(m, (IMP)mySetHidden);
        m = class_getInstanceMethod(view, sel_registerName("setAlpha:"));
        if (m) gOrigUIViewAlpha = (CGFloatIMP)method_setImplementation(m, (IMP)mySetAlpha);
        m = class_getInstanceMethod(view, sel_registerName("setFrame:"));
        if (m) gOrigUIViewFrame = (RectIMP)method_setImplementation(m, (IMP)mySetFrame);
        Class vc = UIViewController.class;
        m = class_getInstanceMethod(vc, sel_registerName("presentViewController:animated:completion:"));
        if (m) gOrigPresent = (PresentIMP)method_setImplementation(m, (IMP)myPresent);
        m = class_getInstanceMethod(vc, sel_registerName("viewWillAppear:"));
        if (m) gOrigWillAppear = (AppearIMP)method_setImplementation(m, (IMP)myWillAppear);
        m = class_getInstanceMethod(vc, sel_registerName("viewDidAppear:"));
        if (m) gOrigDidAppear = (AppearIMP)method_setImplementation(m, (IMP)myDidAppear);
        Class nav = UINavigationController.class;
        m = class_getInstanceMethod(nav, sel_registerName("pushViewController:animated:"));
        if (m) gOrigPush = (PushIMP)method_setImplementation(m, (IMP)myPush);
        m = class_getInstanceMethod(nav, sel_registerName("setViewControllers:animated:"));
        if (m) gOrigSetVCs = (PushIMP)method_setImplementation(m, (IMP)mySetVCs);
        Method key = class_getInstanceMethod(UIWindow.class, sel_registerName("makeKeyAndVisible"));
        if (key) gOrigKeyWindow = (void (*)(id, SEL))method_setImplementation(key, (IMP)myKeyWindow);
        int n = objc_getClassList(NULL, 0);
        Class *classes = (Class *)malloc(sizeof(Class) * n);
        n = objc_getClassList(classes, n);
        struct { const char *sel; IMP imp; } hooks[] = {
            {"tabBarShouldHideForUrl:", (IMP)myShould1},
            {"tabBarShouldHideForUrl:context:", (IMP)myShould2},
            {"tabBarShouldHideForViewController:andContext:", (IMP)myShould2},
            {"shouldAlwaysHideForContext:viewController:", (IMP)myShould2},
            {"setBottomTabsVisibilityHidden:forViewController:details:", (IMP)myBool3},
            {"updateVisibilityState:viewController:details:", (IMP)myBool3},
            {"setTabBarVisibilityHidden:details:", (IMP)myBool2},
            {"setBottomChromeHidden:", (IMP)myBool1},
            {"setStoreModeTabBarVisibilityHidden:", (IMP)myBool1},
            {"hideBottomTabBar:", (IMP)myBool1},
            {"hideBottomTabs:withViewController:", (IMP)myObj2},
            {"tabBarWillHide:", (IMP)myObj1},
            {"tabBarWillShow:", (IMP)myObj1},
            {"hideBottomTabsFromOverlayEvent:", (IMP)myObj1},
        };
        for (int i = 0; i < n; i++) {
            for (size_t j = 0; j < sizeof hooks / sizeof *hooks; j++)
                diagHook(classes[i], sel_registerName(hooks[j].sel), hooks[j].imp);
        }
        free(classes);
        diagLine([NSString stringWithFormat:@"diag hooks=%d", gHookCount]);
        diagSnapshot(@"installed");
    }
}
