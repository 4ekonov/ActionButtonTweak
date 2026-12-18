#import <UIKit/UIKit.h>
@interface PSSpecifier : NSObject
+ (instancetype)preferenceSpecifierNamed:(NSString *)n target:(id)t set:(SEL)s get:(SEL)g detail:(Class)d cell:(long long)c edit:(Class)e;
- (void)setProperty:(id)v forKey:(NSString *)k;
- (id)propertyForKey:(NSString *)k;
@property (nonatomic, retain) NSString *identifier;
@end
@interface PSViewController : UIViewController
- (void)setSpecifier:(PSSpecifier *)s;
@end
@interface PSListController : PSViewController
- (NSMutableArray *)specifiers;
@end
@interface PSUIPrefsListController : PSListController
@end
@interface ABActionPickerController : PSViewController <UIScrollViewDelegate>
@end
