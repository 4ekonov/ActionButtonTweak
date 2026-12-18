#import "ABPrivate.h"

static UIImage *ABRowIcon(void) {
    CGSize sz = CGSizeMake(29, 29);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [[UIColor colorWithRed:0.04 green:0.52 blue:1 alpha:1] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:(CGRect){CGPointZero, sz} cornerRadius:6.5] fill];
        UIImage *g = nil;
        for (NSString *n in @[@"button.programmable", @"switch.2", @"slider.horizontal.3"]) {
            g = [UIImage systemImageNamed:n withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]];
            if (g) break;
        }
        g = [g imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        [g drawInRect:CGRectMake((sz.width - g.size.width)/2, (sz.height - g.size.height)/2, g.size.width, g.size.height)];
    }];
}

%hook PSUIPrefsListController
- (NSMutableArray *)specifiers {
    NSMutableArray *specs = %orig;
    if (![specs isKindOfClass:NSMutableArray.class]) return specs;
    NSUInteger cc = NSNotFound, gen = NSNotFound;
    NSArray *ccNames  = @[@"Control Center", @"Пункт управления"];
    NSArray *genNames = @[@"General", @"Основные"];
    for (NSUInteger i = 0; i < specs.count; i++) {
        PSSpecifier *s = specs[i];
        if ([[s propertyForKey:@"id"] isEqual:@"ABActionButton"]) return specs; // already added
        NSString *ident = [(s.identifier ?: @"") lowercaseString];
        NSString *name = [s valueForKey:@"name"];
        if (![name isKindOfClass:NSString.class]) name = @"";
        if (([ident containsString:@"control"] && [ident containsString:@"center"]) || [ccNames containsObject:name]) cc = i + 1;
        if ([ident isEqualToString:@"general"] || [genNames containsObject:name]) gen = i + 1;
    }
    NSUInteger at = (cc != NSNotFound) ? cc : gen;
    if (at == NSNotFound) at = MIN((NSUInteger)8, specs.count); // last resort: still show the row
    BOOL ru = [[NSLocale preferredLanguages].firstObject hasPrefix:@"ru"];
    PSSpecifier *row = [NSClassFromString(@"PSSpecifier") preferenceSpecifierNamed:(ru ? @"Кнопка действия" : @"Action Button")
                                                      target:self set:nil get:nil
                                                      detail:NSClassFromString(@"ABActionPickerController")
                                                        cell:2 /* PSLinkCell */ edit:nil];
    [row setProperty:@"ABActionButton" forKey:@"id"];
    [row setProperty:ABRowIcon() forKey:@"iconImage"];
    [specs insertObject:row atIndex:at];
    return specs;
}
%end

%ctor { NSLog(@"[ActionButton] Settings part loaded"); }
