#import <Foundation/Foundation.h>
#define AB_DOMAIN CFSTR("com.actionbtn.tweak")

static inline id ABGet(NSString *key) {
    CFPreferencesAppSynchronize(AB_DOMAIN);
    return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, AB_DOMAIN));
}
static inline void ABSet(NSString *key, id val) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)val, AB_DOMAIN);
    CFPreferencesAppSynchronize(AB_DOMAIN);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.actionbtn.tweak/changed"), NULL, NULL, YES);
}
static inline NSString *ABAction(void) {
    id v = ABGet(@"action");
    return [v isKindOfClass:NSString.class] ? v : @"silent";
}
// "down" (default) = switch in the muted position (orange visible) triggers the action
static inline BOOL ABTriggerOnMuted(void) {
    id v = ABGet(@"position");
    return ![v isKindOfClass:NSString.class] || [v isEqualToString:@"down"];
}
