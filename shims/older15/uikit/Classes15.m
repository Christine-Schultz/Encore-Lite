// Classes of UIKit that iOS 16 added, for iOS 15: made of what is there.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

#pragma clang diagnostic ignored "-Wincomplete-implementation"
#pragma clang diagnostic ignored "-Wobjc-property-implementation"
#pragma clang diagnostic ignored "-Wobjc-designated-initializers"
#pragma clang diagnostic ignored "-Wprotocol"

// Their headers say that these have no plain initializer.
static id plain(id object) { return ((id (*)(id, SEL))class_getMethodImplementation(NSObject.class, @selector(init)))(object, @selector(init)); }

// ---- the size and orientation of a window scene ----------------------------------------------------------------------------------
@implementation UIWindowSceneGeometryPreferences
@end
@implementation UIWindowSceneGeometryPreferencesIOS { UIInterfaceOrientationMask _encoreMask; }
- (instancetype)init { return plain(self); }
- (instancetype)initWithInterfaceOrientations:(UIInterfaceOrientationMask)mask { if ((self = plain(self))) _encoreMask = mask; return self; }
- (UIInterfaceOrientationMask)interfaceOrientations { return _encoreMask; }
- (void)setInterfaceOrientations:(UIInterfaceOrientationMask)mask { _encoreMask = mask; }
@end
@implementation UIWindowSceneGeometry { __weak UIWindowScene *_encoreScene; }
+ (instancetype)encoreOf:(UIWindowScene *)scene { UIWindowSceneGeometry *made = class_createInstance(self, 0); made->_encoreScene = scene; return made; }
- (CGRect)systemFrame { return CGRectNull; }
- (UIInterfaceOrientation)interfaceOrientation { return _encoreScene.interfaceOrientation; }
- (id)copyWithZone:(NSZone *)zone { return self; }
@end

// ---- the button that pastes without asking ---------------------------------------------------------------------------------------
@implementation UIPasteControlConfiguration {
    UIPasteControlDisplayMode _encoreMode; UIButtonConfigurationCornerStyle _encoreStyle; CGFloat _encoreRadius; UIColor *_encoreFront, *_encoreBack;
}
- (instancetype)init { if ((self = [super init])) { _encoreStyle = UIButtonConfigurationCornerStyleDynamic; _encoreRadius = -1; } return self; }
- (UIPasteControlDisplayMode)displayMode { return _encoreMode; }
- (void)setDisplayMode:(UIPasteControlDisplayMode)mode { _encoreMode = mode; }
- (UIButtonConfigurationCornerStyle)cornerStyle { return _encoreStyle; }
- (void)setCornerStyle:(UIButtonConfigurationCornerStyle)style { _encoreStyle = style; }
- (CGFloat)cornerRadius { return _encoreRadius; }
- (void)setCornerRadius:(CGFloat)radius { _encoreRadius = radius; }
- (UIColor *)baseForegroundColor { return _encoreFront; }
- (void)setBaseForegroundColor:(UIColor *)color { _encoreFront = color; }
- (UIColor *)baseBackgroundColor { return _encoreBack; }
- (void)setBaseBackgroundColor:(UIColor *)color { _encoreBack = color; }
- (id)copyWithZone:(NSZone *)zone {
    UIPasteControlConfiguration *made = [[UIPasteControlConfiguration alloc] init];
    made->_encoreMode = _encoreMode; made->_encoreStyle = _encoreStyle; made->_encoreRadius = _encoreRadius; made->_encoreFront = _encoreFront; made->_encoreBack = _encoreBack;
    return made;
}
@end
@implementation UIPasteControl { UIButton *_encoreButton; UIPasteControlConfiguration *_encoreConfiguration; __weak id<UIPasteConfigurationSupporting> _encoreTarget; }
- (instancetype)initWithFrame:(CGRect)frame { return [self initWithConfiguration:[UIPasteControlConfiguration new]]; }
- (instancetype)initWithConfiguration:(UIPasteControlConfiguration *)given {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _encoreConfiguration = [given copy];
    UIButtonConfiguration *look = [UIButtonConfiguration filledButtonConfiguration];
    if (given.displayMode != UIPasteControlDisplayModeIconOnly)         // the system's own word for it, in the phone's language
        look.title = [[NSBundle bundleForClass:UIView.class] localizedStringForKey:@"Paste" value:@"Paste" table:nil];
    if (given.displayMode != UIPasteControlDisplayModeLabelOnly) look.image = [UIImage systemImageNamed:@"doc.on.clipboard"];
    look.imagePadding = 5; look.cornerStyle = given.cornerStyle;
    if (given.baseForegroundColor) look.baseForegroundColor = given.baseForegroundColor;
    if (given.baseBackgroundColor) look.baseBackgroundColor = given.baseBackgroundColor;
    if (given.cornerRadius >= 0) look.background.cornerRadius = given.cornerRadius;
    __weak UIPasteControl *control = self;
    _encoreButton = [UIButton buttonWithConfiguration:look primaryAction:[UIAction actionWithHandler:^(UIAction *action) { [control encorePaste]; }]];
    _encoreButton.frame = self.bounds;
    _encoreButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_encoreButton];
    return self;
}
- (void)encorePaste {
    id<UIPasteConfigurationSupporting> target = _encoreTarget;
    if ([target respondsToSelector:@selector(pasteItemProviders:)]) [target pasteItemProviders:UIPasteboard.generalPasteboard.itemProviders];
}
- (UIPasteControlConfiguration *)configuration { return _encoreConfiguration; }
- (id<UIPasteConfigurationSupporting>)target { return _encoreTarget; }
- (void)setTarget:(id<UIPasteConfigurationSupporting>)target { _encoreTarget = target; }
- (CGSize)intrinsicContentSize { return _encoreButton.intrinsicContentSize; }
- (CGSize)sizeThatFits:(CGSize)size { return [_encoreButton sizeThatFits:size]; }
@end

// ---- the calendar ----------------------------------------------------------------------------------------------------------------
@implementation UICalendarSelection
- (void)updateSelectableDates {}
@end
@implementation UICalendarSelectionSingleDate { __weak id<UICalendarSelectionSingleDateDelegate> _encoreDelegate; NSDateComponents *_encoreDate; }
- (instancetype)initWithDelegate:(id<UICalendarSelectionSingleDateDelegate>)delegate { if ((self = plain(self))) _encoreDelegate = delegate; return self; }
- (id<UICalendarSelectionSingleDateDelegate>)delegate { return _encoreDelegate; }
- (NSDateComponents *)selectedDate { return _encoreDate; }
- (void)setSelectedDate:(NSDateComponents *)date { [self setSelectedDate:date animated:NO]; }
- (void)setSelectedDate:(NSDateComponents *)date animated:(BOOL)animated {
    _encoreDate = [date copy];
    [NSNotificationCenter.defaultCenter postNotificationName:@"EncoreCalendarSelection" object:self];
}
@end
@implementation UICalendarSelectionMultiDate { __weak id<UICalendarSelectionMultiDateDelegate> _encoreDelegate; NSArray<NSDateComponents *> *_encoreDates; }
- (instancetype)initWithDelegate:(id<UICalendarSelectionMultiDateDelegate>)delegate { if ((self = plain(self))) { _encoreDelegate = delegate; _encoreDates = @[]; } return self; }
- (id<UICalendarSelectionMultiDateDelegate>)delegate { return _encoreDelegate; }
- (NSArray<NSDateComponents *> *)selectedDates { return _encoreDates; }
- (void)setSelectedDates:(NSArray<NSDateComponents *> *)dates { [self setSelectedDates:dates animated:NO]; }
- (void)setSelectedDates:(NSArray<NSDateComponents *> *)dates animated:(BOOL)animated {
    _encoreDates = [dates copy] ?: @[];
    [NSNotificationCenter.defaultCenter postNotificationName:@"EncoreCalendarSelection" object:self];
}
@end
@implementation UICalendarViewDecoration
+ (instancetype)decorationWithDefaultColor:(UIColor *)color size:(UICalendarViewDecorationSize)size { return [self new]; }
+ (instancetype)decorationWithImage:(UIImage *)image { return [self new]; }
+ (instancetype)decorationWithImage:(UIImage *)image color:(UIColor *)color size:(UICalendarViewDecorationSize)size { return [self new]; }
+ (instancetype)decorationWithCustomViewProvider:(UIView *(^)(void))provider { return [self new]; }
- (instancetype)initWithDefaultColor:(UIColor *)color size:(UICalendarViewDecorationSize)size { return [super init]; }
- (instancetype)initWithImage:(UIImage *)image color:(UIColor *)color size:(UICalendarViewDecorationSize)size { return [super init]; }
- (instancetype)initWithCustomViewProvider:(UIView *(^)(void))provider { return [super init]; }
@end
// iOS 15's date picker in its calendar look. One date at a time; the small marks under dates are not drawn.
@implementation UICalendarView {
    UIDatePicker *_encorePicker; UICalendarSelection *_encoreSelection; __weak id<UICalendarViewDelegate> _encoreDelegate;
    NSDateInterval *_encoreRange; UIFontDescriptorSystemDesign _encoreDesign; BOOL _encoreWants;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _encoreDesign = @"NSCTFontUIFontDesignDefault";       // UIFontDescriptorSystemDesignDefault, which AppKit has too
    _encorePicker = [[UIDatePicker alloc] initWithFrame:self.bounds];
    _encorePicker.datePickerMode = UIDatePickerModeDate; _encorePicker.preferredDatePickerStyle = UIDatePickerStyleInline;
    _encorePicker.translatesAutoresizingMaskIntoConstraints = NO;
    [_encorePicker addTarget:self action:@selector(encorePicked) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_encorePicker];
    NSLayoutConstraint *bottom = [_encorePicker.bottomAnchor constraintEqualToAnchor:self.bottomAnchor]; bottom.priority = 999;
    for (NSLayoutConstraint *one in @[[_encorePicker.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [_encorePicker.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
                                              [_encorePicker.topAnchor constraintEqualToAnchor:self.topAnchor], bottom]) one.active = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(encoreSelected:) name:@"EncoreCalendarSelection" object:nil];
    return self;
}
- (NSCalendar *)calendar { return _encorePicker.calendar ?: NSCalendar.currentCalendar; }
- (void)setCalendar:(NSCalendar *)calendar { _encorePicker.calendar = calendar; }
- (NSLocale *)locale { return _encorePicker.locale ?: NSLocale.currentLocale; }
- (void)setLocale:(NSLocale *)locale { _encorePicker.locale = locale; }
- (NSTimeZone *)timeZone { return _encorePicker.timeZone; }
- (void)setTimeZone:(NSTimeZone *)zone { _encorePicker.timeZone = zone; }
- (UIFontDescriptorSystemDesign)fontDesign { return _encoreDesign; }
- (void)setFontDesign:(UIFontDescriptorSystemDesign)design { _encoreDesign = design; }
- (id<UICalendarViewDelegate>)delegate { return _encoreDelegate; }
- (void)setDelegate:(id<UICalendarViewDelegate>)delegate { _encoreDelegate = delegate; }
- (BOOL)wantsDateDecorations { return _encoreWants; }
- (void)setWantsDateDecorations:(BOOL)wants { _encoreWants = wants; }
- (NSDateInterval *)availableDateRange { return _encoreRange ?: [[NSDateInterval alloc] initWithStartDate:NSDate.distantPast endDate:NSDate.distantFuture]; }
- (void)setAvailableDateRange:(NSDateInterval *)range { _encoreRange = range; _encorePicker.minimumDate = range.startDate; _encorePicker.maximumDate = range.endDate; }
- (UICalendarSelection *)selectionBehavior { return _encoreSelection; }
- (void)setSelectionBehavior:(UICalendarSelection *)selection { _encoreSelection = selection; [self encoreShow]; }
- (NSDateComponents *)visibleDateComponents { return [self.calendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitCalendar fromDate:_encorePicker.date]; }
- (void)setVisibleDateComponents:(NSDateComponents *)components { [self setVisibleDateComponents:components animated:NO]; }
- (void)setVisibleDateComponents:(NSDateComponents *)components animated:(BOOL)animated {
    if (_encoreSelection && ([(id)_encoreSelection respondsToSelector:@selector(selectedDate)] && ((UICalendarSelectionSingleDate *)_encoreSelection).selectedDate)) return;
    NSDate *date = components ? [self.calendar dateFromComponents:components] : nil;
    if (date) [_encorePicker setDate:date animated:animated];
}
- (void)reloadDecorationsForDateComponents:(NSArray<NSDateComponents *> *)dates animated:(BOOL)animated {}
- (void)encoreShow {
    NSDateComponents *shown = nil;
    if ([_encoreSelection isKindOfClass:UICalendarSelectionSingleDate.class]) shown = ((UICalendarSelectionSingleDate *)_encoreSelection).selectedDate;
    else if ([_encoreSelection isKindOfClass:UICalendarSelectionMultiDate.class]) shown = ((UICalendarSelectionMultiDate *)_encoreSelection).selectedDates.lastObject;
    NSDate *date = shown ? [self.calendar dateFromComponents:shown] : nil;
    if (date) [_encorePicker setDate:date animated:NO];
}
- (void)encoreSelected:(NSNotification *)note { if (note.object == _encoreSelection) [self encoreShow]; }
- (void)encorePicked {
    NSDateComponents *date = [self.calendar components:NSCalendarUnitEra | NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitCalendar fromDate:_encorePicker.date];
    if ([_encoreSelection isKindOfClass:UICalendarSelectionSingleDate.class]) {
        UICalendarSelectionSingleDate *single = (id)_encoreSelection; id<UICalendarSelectionSingleDateDelegate> delegate = single.delegate;
        if ([delegate respondsToSelector:@selector(dateSelection:canSelectDate:)] && ![delegate dateSelection:single canSelectDate:date]) { [self encoreShow]; return; }
        [single setSelectedDate:date];
        [delegate dateSelection:single didSelectDate:date];
    } else if ([_encoreSelection isKindOfClass:UICalendarSelectionMultiDate.class]) {
        UICalendarSelectionMultiDate *multi = (id)_encoreSelection; id<UICalendarSelectionMultiDateDelegate> delegate = multi.delegate;
        NSMutableArray *dates = [multi.selectedDates mutableCopy]; NSCalendar *calendar = self.calendar; NSDate *day = [calendar dateFromComponents:date];
        NSUInteger at = [dates indexOfObjectPassingTest:^BOOL(NSDateComponents *one, NSUInteger i, BOOL *stop) { NSDate *d = [calendar dateFromComponents:one]; return d && [calendar isDate:d inSameDayAsDate:day]; }];
        BOOL removes = at != NSNotFound;
        SEL may = removes ? @selector(multiDateSelection:canDeselectDate:) : @selector(multiDateSelection:canSelectDate:);
        if ([delegate respondsToSelector:may] && !((BOOL (*)(id, SEL, id, id))objc_msgSend)(delegate, may, multi, date)) return;
        if (removes) [dates removeObjectAtIndex:at]; else [dates addObject:date];
        [multi setSelectedDates:dates];
        if (removes) [delegate multiDateSelection:multi didDeselectDate:date]; else [delegate multiDateSelection:multi didSelectDate:date];
    }
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
@end
