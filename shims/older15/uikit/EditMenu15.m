// UIEditMenuInteraction for iOS 15: the bar with an app's own actions over a view. iOS 15 has only UIMenuController, whose items are
// selectors sent to the first responder; the actions here are UIActions, so the bar is a view of our own in the same look.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#pragma clang diagnostic ignored "-Wincomplete-implementation"
#pragma clang diagnostic ignored "-Wobjc-property-implementation"
#pragma clang diagnostic ignored "-Wobjc-designated-initializers"

@interface EncoreEditBar : UIView
@property (nonatomic, copy) void (^closed)(void);
@property (nonatomic, weak) UIView *bar;
- (void)close;
@end

@implementation EncoreEditBar
- (void)close {
    void (^closed)(void) = self.closed;
    self.closed = nil;
    [UIView animateWithDuration:0.15 animations:^{ self.alpha = 0; } completion:^(BOOL done) { [self removeFromSuperview]; }];
    if (closed) closed();
}
// A touch elsewhere ends the menu and still does what it does.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *bar = self.bar;
    if (bar && CGRectContainsPoint(bar.frame, point)) return [super hitTest:point withEvent:event];
    if (self.closed) dispatch_async(dispatch_get_main_queue(), ^{ [self close]; });
    return nil;
}
@end

// What a delegate gets to animate along: its blocks run at once.
@interface EncoreMenuAnimator : NSObject
@end
@implementation EncoreMenuAnimator
- (void)addAnimations:(void (^)(void))animations { if (animations) dispatch_async(dispatch_get_main_queue(), animations); }
- (void)addCompletion:(void (^)(void))completion { if (completion) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5), dispatch_get_main_queue(), completion); }
@end

@implementation UIEditMenuConfiguration {
    id<NSCopying> _encoreIdentifier; CGPoint _encorePoint; UIEditMenuArrowDirection _encoreDirection;
}
+ (instancetype)configurationWithIdentifier:(id<NSCopying>)identifier sourcePoint:(CGPoint)point {
    UIEditMenuConfiguration *made = class_createInstance(self, 0);
    made->_encoreIdentifier = [(id)identifier copy] ?: (id)[NSUUID UUID];
    made->_encorePoint = point;
    return made;
}
- (id<NSCopying>)identifier { return _encoreIdentifier; }
- (CGPoint)sourcePoint { return _encorePoint; }
- (UIEditMenuArrowDirection)preferredArrowDirection { return _encoreDirection; }
- (void)setPreferredArrowDirection:(UIEditMenuArrowDirection)direction { _encoreDirection = direction; }
@end

@implementation UIEditMenuInteraction {
    __weak id<UIEditMenuInteractionDelegate> _encoreDelegate; __weak UIView *_encoreView;
    EncoreEditBar *_encoreBar; UIEditMenuConfiguration *_encoreConfiguration;
}
- (instancetype)initWithDelegate:(id<UIEditMenuInteractionDelegate>)delegate {
    if ((self = [super init])) _encoreDelegate = delegate;
    return self;
}
- (id<UIEditMenuInteractionDelegate>)delegate { return _encoreDelegate; }
- (UIView *)view { return _encoreView; }
- (void)willMoveToView:(UIView *)view { if (!view) [self dismissMenu]; }
- (void)didMoveToView:(UIView *)view { _encoreView = view; }

static void collect(NSArray<UIMenuElement *> *children, NSMutableArray<UIMenuElement *> *into) {
    for (UIMenuElement *element in children) {
        if ([element isKindOfClass:UIMenu.class]) collect(((UIMenu *)element).children, into);
        else if ([element isKindOfClass:UIAction.class] && !(((UIAction *)element).attributes & (UIMenuElementAttributesHidden | UIMenuElementAttributesDisabled))) [into addObject:element];
        else if ([element isKindOfClass:UICommand.class] && !(((UICommand *)element).attributes & (UIMenuElementAttributesHidden | UIMenuElementAttributesDisabled))) [into addObject:element];
    }
}

- (UIButton *)encoreButton:(UIMenuElement *)element {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setTitle:element.title forState:UIControlStateNormal];
    if (!element.title.length) [button setImage:element.image forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [button setTitleColor:[UIColor colorWithWhite:1 alpha:0.5] forState:UIControlStateHighlighted];
    button.tintColor = UIColor.whiteColor;
    button.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
    button.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
    __weak UIEditMenuInteraction *interaction = self;
    [button addAction:[UIAction actionWithHandler:^(UIAction *own) {
        [interaction dismissMenu];
        if ([element isKindOfClass:UIAction.class]) {
            [(UIControl *)own.sender sendAction:(UIAction *)element];      // runs its handler, as a button of that action would
        } else {
            UICommand *command = (UICommand *)element;
            [UIApplication.sharedApplication sendAction:command.action to:nil from:command forEvent:nil];
        }
    }] forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)presentEditMenuWithConfiguration:(UIEditMenuConfiguration *)configuration {
    UIView *view = _encoreView; UIWindow *window = view.window;
    id<UIEditMenuInteractionDelegate> delegate = _encoreDelegate;
    if (!window) return;
    [self dismissMenu];
    UIMenu *menu = nil;
    if ([delegate respondsToSelector:@selector(editMenuInteraction:menuForConfiguration:suggestedActions:)])
        menu = [delegate editMenuInteraction:self menuForConfiguration:configuration suggestedActions:@[]];
    else if ([view canBecomeFirstResponder] || view.isFirstResponder) {     // the standard actions of the view itself
        [view becomeFirstResponder];
        [UIMenuController.sharedMenuController showMenuFromView:view rect:(CGRect){configuration.sourcePoint, {1, 1}}];
        return;
    }
    NSMutableArray<UIMenuElement *> *actions = [NSMutableArray array];
    collect(menu.children, actions);
    if (!actions.count) return;

    CGRect target = (CGRect){configuration.sourcePoint, {0, 0}};
    if ([delegate respondsToSelector:@selector(editMenuInteraction:targetRectForConfiguration:)]) {
        CGRect given = [delegate editMenuInteraction:self targetRectForConfiguration:configuration];
        if (!CGRectIsNull(given)) target = given;
    }
    target = [view convertRect:target toView:window];

    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    for (UIMenuElement *element in actions) {
        if (row.arrangedSubviews.count) {
            UIView *line = [[UIView alloc] init];
            line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
            [line.widthAnchor constraintEqualToConstant:1 / UIScreen.mainScreen.scale].active = YES;
            [row addArrangedSubview:line];
        }
        [row addArrangedSubview:[self encoreButton:element]];
    }
    const CGFloat height = 38, arrow = 8;
    UIEdgeInsets safe = window.safeAreaInsets; CGRect whole = window.bounds;
    CGFloat width = [row systemLayoutSizeFittingSize:UILayoutFittingCompressedSize].width;
    CGFloat shown = MIN(width, whole.size.width - safe.left - safe.right - 16);

    UIVisualEffectView *bar = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    bar.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.6];
    BOOL above = configuration.preferredArrowDirection != UIEditMenuArrowDirectionUp && CGRectGetMinY(target) - height - arrow > safe.top + 4;
    CGFloat y = above ? CGRectGetMinY(target) - height - arrow : MIN(CGRectGetMaxY(target) + arrow, whole.size.height - safe.bottom - height - 4);
    CGFloat x = MIN(MAX(CGRectGetMidX(target) - shown / 2, safe.left + 8), whole.size.width - safe.right - 8 - shown);
    bar.frame = CGRectMake(x, y, shown, height);
    bar.layer.cornerRadius = 8; bar.layer.cornerCurve = kCACornerCurveContinuous; bar.clipsToBounds = YES;
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:bar.bounds];
    scroll.showsHorizontalScrollIndicator = NO; scroll.contentSize = CGSizeMake(width, height);
    row.frame = CGRectMake(0, 0, width, height);
    [scroll addSubview:row]; [bar.contentView addSubview:scroll];

    EncoreEditBar *overlay = [[EncoreEditBar alloc] initWithFrame:whole];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    overlay.bar = bar; [overlay addSubview:bar];
    _encoreBar = overlay; _encoreConfiguration = configuration;
    __weak UIEditMenuInteraction *interaction = self;
    overlay.closed = ^{
        UIEditMenuInteraction *now = interaction;
        if (!now) return;
        now->_encoreBar = nil;
        id<UIEditMenuInteractionDelegate> told = now->_encoreDelegate;
        if ([told respondsToSelector:@selector(editMenuInteraction:willDismissMenuForConfiguration:animator:)])
            [told editMenuInteraction:now willDismissMenuForConfiguration:configuration animator:(id)[EncoreMenuAnimator new]];
    };
    if ([delegate respondsToSelector:@selector(editMenuInteraction:willPresentMenuForConfiguration:animator:)])
        [delegate editMenuInteraction:self willPresentMenuForConfiguration:configuration animator:(id)[EncoreMenuAnimator new]];
    overlay.alpha = 0;
    [window addSubview:overlay];
    [UIView animateWithDuration:0.15 animations:^{ overlay.alpha = 1; }];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, bar);
}
- (void)dismissMenu { [_encoreBar close]; }
- (void)reloadVisibleMenu { if (_encoreBar) [self presentEditMenuWithConfiguration:_encoreConfiguration]; }
- (void)updateVisibleMenuPositionAnimated:(BOOL)animated {}
- (CGPoint)locationInView:(UIView *)view {
    UIView *own = _encoreView;
    return own && _encoreConfiguration ? [own convertPoint:_encoreConfiguration.sourcePoint toView:view] : CGPointZero;
}
@end
