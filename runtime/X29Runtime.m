// Xexperiment 28: scoped tray geometry, clean native handoff, view counts, browser and video buffering.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <string.h>
#import <stdlib.h>
#import <SafariServices/SafariServices.h>
#import <WebKit/WebKit.h>

static NSString *const HistoryKey=@"Xexperiment24WatchHistory";
static NSString *const MetadataKey=@"Xexperiment25WatchMetadata";
static NSString *const GrokTray=@"GrokTrayContentViewController";
static NSString *const ModeKey=@"Xexperiment26GrokPresentation";
static BOOL Main(void){return NSThread.isMainThread;}
static UIViewController *Top(UIViewController *v){
    while(v){UIViewController *n=v.presentedViewController;
        if(!n && [v isKindOfClass:UINavigationController.class]) n=((UINavigationController*)v).visibleViewController;
        if(!n && [v isKindOfClass:UITabBarController.class]) n=((UITabBarController*)v).selectedViewController;
        if(!n||n==v) return v; v=n;
    }return nil;
}
static UIWindow *AppWindow(UIWindowScene *scene){
    for(UIWindow *w in scene.windows) if(w.isKeyWindow && w.windowLevel==UIWindowLevelNormal) return w;
    for(UIWindow *w in scene.windows) if(!w.hidden && w.windowLevel==UIWindowLevelNormal && w.rootViewController) return w;
    return nil;
}
static NSString *ClassName(id o){return o?NSStringFromClass([o class]):@"";}
static BOOL IsGrokRoot(UIViewController *v){
    NSString *n=ClassName(v);
    return [n hasSuffix:GrokTray]||[n hasSuffix:@"GrokNavigationController"]||[n hasSuffix:@"GrokContainerViewController"];
}
static BOOL ContainsGrok(UIViewController *v,NSUInteger depth){
    if(!v||depth>7)return NO;
    if(IsGrokRoot(v))return YES;
    for(UIViewController *c in v.childViewControllers)if(ContainsGrok(c,depth+1))return YES;
    if([v isKindOfClass:UINavigationController.class])for(UIViewController *c in ((UINavigationController*)v).viewControllers)if(ContainsGrok(c,depth+1))return YES;
    return NO;
}
static BOOL PossibleHost(UIViewController *v){
    NSString *n=ClassName(v);
    return [n containsString:@"TrayHostingViewController"]||[n containsString:@"TrayManagerViewController"]||
        [n containsString:@"TrayNavigationViewController"]||[n containsString:@"ModalSheetViewController"]||
        [n containsString:@"BottomSheetViewController"]||[n containsString:@"JetfuelTrayContentViewController"];
}

@interface X25PanelWindow:UIWindow
@property(nonatomic,weak) UIView *panel;
@end
@implementation X25PanelWindow
- (UIView*)hitTest:(CGPoint)p withEvent:(UIEvent*)e{
    UIView *v=self.panel;
    if(self.hidden||!self.userInteractionEnabled||self.alpha<.01)return nil;
    if(!v||v.hidden||!CGRectContainsPoint([v convertRect:v.bounds toView:self],p)) {
        // The separate window has no modal relationship to X's timeline.
        // Return nil for all points outside the floating card.
        if(!self.rootViewController.presentedViewController)return nil;
    }
    return [super hitTest:p withEvent:e];
}
@end

@interface X25Overlay:UIViewController
@property(nonatomic,strong) UIViewController *content;
@property(nonatomic,strong) UIViewController *nativeOwner;
@property(nonatomic,weak) UIViewController *source;
@property(nonatomic,strong) UIVisualEffectView *chrome;
@property(nonatomic,strong) UIButton *bubble;
@property(nonatomic) BOOL switching;
@property(nonatomic) CGSize originalPreferredSize;
@property(nonatomic) CGRect originalFrame;
@property(nonatomic) UIViewAutoresizing originalAutoresizing;
@property(nonatomic) BOOL originalTranslates;
@property(nonatomic,strong) NSArray<NSLayoutConstraint*> *panelConstraints;
@property(nonatomic,strong) NSMapTable<UIView*,NSValue*> *originalFrames;
@property(nonatomic) BOOL layoutBusy;
@property(nonatomic,strong) UIView *card,*header,*body,*resizeHandle;
@property(nonatomic,strong) UIButton *minButton;
@property(nonatomic,weak) UIWindow *baseWindow;
@property(nonatomic,strong) X25PanelWindow *overlayWindow;
@property(nonatomic) BOOL minimized,expanded;
@property(nonatomic) CGRect savedFrame;
@property(nonatomic) CGRect floatingFrame;
@property(nonatomic) CGPoint gestureStart;
@property(nonatomic) CGRect gestureFrame;
- (void)closePanel;
- (void)toggleMin;
- (void)toggleExpand;
- (void)returnToNative;
- (void)releasePanel;
- (void)normalizeTray;
@end
static X25Overlay *activeOverlay;
static BOOL transitioningGrok;
static UIViewController *GrokSurface(UIViewController*,NSUInteger);
static void Native(UIViewController*,SEL,UIViewController*,BOOL,void(^)(void));
static void (*OrigPresent)(UIViewController*,SEL,UIViewController*,BOOL,void(^)(void));
static void (*OrigDismiss)(UIViewController*,SEL,BOOL,void(^)(void));
static UIButton *IconButton(NSString *symbol,NSString *label,id target,SEL sel){
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
    [b setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    b.tintColor=UIColor.labelColor;b.accessibilityLabel=label;
    [b addTarget:target action:sel forControlEvents:UIControlEventTouchUpInside];return b;
}
@implementation X25Overlay
- (CGRect)usableBounds{
    CGRect b=self.baseWindow.bounds;UIEdgeInsets in=self.baseWindow.safeAreaInsets;
    return UIEdgeInsetsInsetRect(b,UIEdgeInsetsMake(in.top+8,8,in.bottom+8,8));
}
- (CGRect)clamp:(CGRect)r{
    CGRect b=[self usableBounds];
    CGFloat minW=MIN(self.minimized?52:270,CGRectGetWidth(b)),minH=MIN(self.minimized?52:300,CGRectGetHeight(b));
    r.size.width=MIN(CGRectGetWidth(b),MAX(minW,r.size.width));
    r.size.height=MIN(CGRectGetHeight(b),MAX(minH,r.size.height));
    r.origin.x=MAX(CGRectGetMinX(b),MIN(r.origin.x,CGRectGetMaxX(b)-r.size.width));
    r.origin.y=MAX(CGRectGetMinY(b),MIN(r.origin.y,CGRectGetMaxY(b)-r.size.height));
    return r;
}
- (void)viewDidLoad{
    [super viewDidLoad];self.view.backgroundColor=UIColor.clearColor;
    CGRect b=[self usableBounds];
    if(CGRectGetWidth(b)<230||CGRectGetHeight(b)<260)b=CGRectInset(self.overlayWindow.bounds,8,24);
    CGFloat w=MIN(370,CGRectGetWidth(b)*.88),h=MIN(540,CGRectGetHeight(b)*.70);
    CGRect initial=CGRectMake(CGRectGetMaxX(b)-w,CGRectGetMaxY(b)-h,w,h);
    self.floatingFrame=initial;
    self.overlayWindow.frame=initial;
    self.card=[[UIView alloc]initWithFrame:(CGRect){CGPointZero,initial.size}];self.card.backgroundColor=UIColor.systemBackgroundColor;
    self.card.layer.cornerRadius=24;self.card.layer.cornerCurve=kCACornerCurveContinuous;self.card.layer.masksToBounds=YES;
    self.card.layer.borderWidth=0.5;self.card.layer.borderColor=UIColor.separatorColor.CGColor;
    [self.view addSubview:self.card];self.overlayWindow.panel=self.card;
    self.header=[UIView new];self.header.backgroundColor=UIColor.clearColor;
    self.chrome=[[UIVisualEffectView alloc]initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    self.chrome.frame=self.header.bounds;self.chrome.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [self.header addSubview:self.chrome];[self.card addSubview:self.header];
    UILabel *title=[UILabel new];title.text=@"Grok";title.font=[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];title.accessibilityTraits=UIAccessibilityTraitHeader;
    UIStackView *buttons=[[UIStackView alloc]initWithArrangedSubviews:@[
        title,[UIView new],
        (self.minButton=IconButton(@"pip.enter",@"Minimize Grok to bubble",self,@selector(toggleMin))),
        IconButton(@"pip.exit",@"Return to native Grok tray",self,@selector(returnToNative)),
        IconButton(@"xmark",@"Close Grok",self,@selector(closePanel))
    ]];
    buttons.axis=UILayoutConstraintAxisHorizontal;buttons.alignment=UIStackViewAlignmentCenter;buttons.spacing=7;
    buttons.translatesAutoresizingMaskIntoConstraints=NO;[self.header addSubview:buttons];
    [NSLayoutConstraint activateConstraints:@[[buttons.leadingAnchor constraintEqualToAnchor:self.header.leadingAnchor constant:12],[buttons.trailingAnchor constraintEqualToAnchor:self.header.trailingAnchor constant:-12],[buttons.topAnchor constraintEqualToAnchor:self.header.topAnchor],[buttons.bottomAnchor constraintEqualToAnchor:self.header.bottomAnchor]]];
    for(UIView *v in buttons.arrangedSubviews)if([v isKindOfClass:UIButton.class])[v.widthAnchor constraintEqualToConstant:30].active=YES;
    UIPanGestureRecognizer *pan=[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(drag:)];
    [self.header addGestureRecognizer:pan];
    [self.header addGestureRecognizer:[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(headerDoubleTap:)]];
    ((UITapGestureRecognizer*)self.header.gestureRecognizers.lastObject).numberOfTapsRequired=2;
    self.body=[[UIView alloc]initWithFrame:CGRectMake(0,38,initial.size.width,MAX(0,initial.size.height-38))];self.body.clipsToBounds=YES;[self.card addSubview:self.body];
    // Keep the complete build-25 controller hierarchy intact. Do not detach
    // an inner navigation controller: its native tray coordinator owns it.
    self.originalPreferredSize=self.content.preferredContentSize;
    UIView *v=self.content.view;
    self.originalFrame=v.frame;self.originalAutoresizing=v.autoresizingMask;self.originalTranslates=v.translatesAutoresizingMaskIntoConstraints;
    self.originalFrames=[NSMapTable weakToStrongObjectsMapTable];
    self.content.preferredContentSize=self.body.bounds.size;
    [self addChildViewController:self.content];
    v.frame=self.body.bounds;v.translatesAutoresizingMaskIntoConstraints=NO;
    [self.body addSubview:v];
    self.panelConstraints=@[
        [v.topAnchor constraintEqualToAnchor:self.body.topAnchor],
        [v.leadingAnchor constraintEqualToAnchor:self.body.leadingAnchor],
        [v.trailingAnchor constraintEqualToAnchor:self.body.trailingAnchor],
        [v.bottomAnchor constraintEqualToAnchor:self.body.bottomAnchor]];
    [NSLayoutConstraint activateConstraints:self.panelConstraints];
    [self.content didMoveToParentViewController:self];
    [self.body setNeedsLayout];[self.body layoutIfNeeded];
    self.bubble=IconButton(@"sparkle",@"Restore Grok conversation",self,@selector(toggleMin));
    self.bubble.backgroundColor=UIColor.clearColor;self.bubble.hidden=YES;
    [self.card addSubview:self.bubble];
    [self.bubble addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(drag:)]];
    self.resizeHandle=[UIView new];self.resizeHandle.backgroundColor=UIColor.clearColor;
    [self.card addSubview:self.resizeHandle];self.resizeHandle.accessibilityLabel=@"Drag to resize Grok";
    UIImageView *grip=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:@"arrow.down.right.and.arrow.up.left"]];
    grip.tintColor=UIColor.secondaryLabelColor;grip.contentMode=UIViewContentModeCenter;grip.frame=CGRectMake(0,0,30,30);
    [self.resizeHandle addSubview:grip];[self.resizeHandle addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(resize:)]];
}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];
    self.floatingFrame=[self clamp:self.floatingFrame];
    if(!CGRectEqualToRect(self.overlayWindow.frame,self.floatingFrame))self.overlayWindow.frame=self.floatingFrame;
    self.card.frame=self.view.bounds;
    CGRect b=self.card.bounds;
    self.card.layer.cornerRadius=self.minimized?26:24;
    self.header.hidden=self.minimized;self.bubble.hidden=!self.minimized;self.bubble.frame=b;
    self.header.frame=CGRectMake(0,0,b.size.width,38);
    CGRect body=CGRectMake(0,38,b.size.width,MAX(0,b.size.height-38));
    BOOL resized=!CGRectEqualToRect(self.body.frame,body);
    // While minimized, leave the conversation's last nonzero layout intact.
    self.body.hidden=self.minimized;
    if(!self.minimized){
        self.body.frame=body;
        if(resized){
            self.content.preferredContentSize=body.size;
            [self.body setNeedsLayout];[self.body layoutIfNeeded];
            [self.content.view setNeedsLayout];[self.content.view layoutIfNeeded];
        }
    }
    self.resizeHandle.frame=CGRectMake(b.size.width-30,b.size.height-30,30,30);self.resizeHandle.hidden=self.minimized||self.expanded;
    [self normalizeTray];
}
// Grok's own layout engine now sees a real compact window; never overwrite
// private child frames or preferred sizes after it performs native layout.
- (void)normalizeTray{}
- (void)drag:(UIPanGestureRecognizer*)g{
    if(g.state==UIGestureRecognizerStateBegan){self.gestureFrame=self.floatingFrame;self.expanded=NO;}
    if(g.state!=UIGestureRecognizerStateBegan&&g.state!=UIGestureRecognizerStateChanged&&g.state!=UIGestureRecognizerStateEnded)return;
    CGPoint p=[g translationInView:self.baseWindow];CGRect r=self.gestureFrame;r.origin.x+=p.x;r.origin.y+=p.y;
    self.floatingFrame=[self clamp:r];self.overlayWindow.frame=self.floatingFrame;[self.view setNeedsLayout];
}
- (void)resize:(UIPanGestureRecognizer*)g{
    if(g.state==UIGestureRecognizerStateBegan)self.gestureFrame=self.floatingFrame;
    CGPoint p=[g translationInView:self.baseWindow];CGRect r=self.gestureFrame;r.size.width+=p.x;r.size.height+=p.y;
    self.floatingFrame=[self clamp:r];self.overlayWindow.frame=self.floatingFrame;[self.view setNeedsLayout];
}
- (void)toggleMin{
    if(!self.minimized){self.savedFrame=self.floatingFrame;self.minimized=YES;self.expanded=NO;
        CGRect r=self.floatingFrame;r.size.height=52;r.size.width=52;r.origin.x=CGRectGetMaxX(self.savedFrame)-52;r.origin.y=CGRectGetMaxY(self.savedFrame)-52;
        self.floatingFrame=[self clamp:r];[self.view endEditing:YES];
        [self.baseWindow makeKeyWindow];}
    else{self.minimized=NO;self.floatingFrame=[self clamp:self.savedFrame];}
    self.overlayWindow.frame=self.floatingFrame;[self.view setNeedsLayout];
}
- (void)headerDoubleTap:(UITapGestureRecognizer*)g{if(g.state==UIGestureRecognizerStateRecognized)[self toggleExpand];}
- (void)toggleExpand{
    if(self.minimized){[self toggleMin];return;}
    if(!self.expanded){self.savedFrame=self.floatingFrame;self.expanded=YES;self.floatingFrame=[self usableBounds];}
    else{self.expanded=NO;self.floatingFrame=[self clamp:self.savedFrame];}
    self.overlayWindow.frame=self.floatingFrame;[self.view setNeedsLayout];
}
- (void)closePanel{[self releasePanel];}
- (void)returnToNative{
    if(activeOverlay!=self||transitioningGrok)return;
    UIViewController *target=self.content;
    UIViewController *originalSource=self.source;
    UIWindow *base=self.baseWindow;
    if(!base.rootViewController||!base.windowScene)return;
    transitioningGrok=YES;self.switching=YES;
    // Stop accepting touches before anything can trigger native presentation.
    self.overlayWindow.userInteractionEnabled=NO;self.overlayWindow.panel=nil;
    [self.view endEditing:YES];
    [self releasePanel];
    dispatch_async(dispatch_get_main_queue(),^{
        UIViewController *source=originalSource.viewIfLoaded.window==base&&!originalSource.presentedViewController?originalSource:Top(base.rootViewController);
        transitioningGrok=NO;
        if(!source||!source.viewIfLoaded.window||source.presentedViewController||target.parentViewController||target.presentingViewController){
            NSLog(@"[Xexperiment28] Native restore unavailable");return;
        }
        Native(source,@selector(presentViewController:animated:completion:),target,YES,nil);
    });
}
- (void)releasePanel{
    if(activeOverlay!=self)return;
    X25PanelWindow *window=self.overlayWindow;
    UIWindow *base=self.baseWindow;
    self.switching=YES;window.userInteractionEnabled=NO;window.panel=nil;
    [self.view endEditing:YES];
    [NSLayoutConstraint deactivateConstraints:self.panelConstraints?:@[]];
    self.panelConstraints=nil;
    for(UIView *v in self.originalFrames.keyEnumerator){
        NSValue *frame=[self.originalFrames objectForKey:v];if(frame)v.frame=frame.CGRectValue;
    }
    UIViewController *child=self.content;
    child.preferredContentSize=self.originalPreferredSize;
    [child willMoveToParentViewController:nil];[child.view removeFromSuperview];[child removeFromParentViewController];
    child.view.translatesAutoresizingMaskIntoConstraints=self.originalTranslates;
    child.view.autoresizingMask=self.originalAutoresizing;
    child.view.frame=self.originalFrame;
    window.hidden=YES;window.alpha=0;window.rootViewController=nil;window.windowScene=nil;
    if(base&&!base.isKeyWindow)[base makeKeyWindow];
    self.overlayWindow=nil;self.nativeOwner=nil;self.content=nil;activeOverlay=nil;
}

@end

static BOOL Inside(UIViewController *v,UIViewController *ancestor){
    for(UIViewController *p=v;p;p=p.parentViewController)if(p==ancestor)return YES;
    return NO;
}
// Native mode is the default; migrate the former ask-every-time preference.
static NSString *Mode(void){
    NSString *mode=[NSUserDefaults.standardUserDefaults stringForKey:ModeKey];
    return [mode isEqualToString:@"floating"]?@"floating":@"native";
}
static void SetMode(NSString *mode){[NSUserDefaults.standardUserDefaults setObject:mode forKey:ModeKey];}
static UIViewController *GrokSurface(UIViewController *v,NSUInteger depth){
    if(!v||depth>12)return nil;
    for(UIViewController *child in v.childViewControllers){UIViewController *f=GrokSurface(child,depth+1);if(f)return f;}
    return IsGrokRoot(v)?v:nil;
}
static void Float(UIViewController*,SEL,UIViewController*,BOOL,void(^)(void));
static char NativeSwitchKey;
static void Native(UIViewController *source,SEL cmd,UIViewController *target,BOOL animated,void(^done)(void)){
    if(activeOverlay&&!activeOverlay.minimized)[activeOverlay toggleMin];
    OrigPresent(source,cmd,target,animated,^{
        UIViewController *surface=GrokSurface(target,0)?:target;
        UIView *view=surface.viewIfLoaded;
        if(view&&view.window&&!objc_getAssociatedObject(target,&NativeSwitchKey)){
            // A compact UIKit material control, separate from native Grok actions.
            UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
            UIButtonConfiguration *cfg=[UIButtonConfiguration grayButtonConfiguration];
            cfg.image=[UIImage systemImageNamed:@"pip.enter"];
            cfg.cornerStyle=UIButtonConfigurationCornerStyleCapsule;
            cfg.contentInsets=NSDirectionalEdgeInsetsMake(8,9,8,9);
            button.configuration=cfg;button.tintColor=UIColor.labelColor;
            button.accessibilityLabel=@"Float this Grok conversation";
            button.translatesAutoresizingMaskIntoConstraints=NO;
            __weak UIViewController *weakTarget=target;
            __weak UIViewController *weakSource=source;
            __weak UIButton *weakButton=button;
            [button addAction:[UIAction actionWithHandler:^(UIAction *action){
                UIViewController *t=weakTarget,*p=weakSource;
                if(!t||!p||transitioningGrok||!t.presentingViewController)return;
                transitioningGrok=YES;[weakButton removeFromSuperview];
                objc_setAssociatedObject(t,&NativeSwitchKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [t.view endEditing:YES];
                // Retain the same native controller across dismissal. No new
                // query or replacement conversation is issued by this code.
                OrigDismiss(t,@selector(dismissViewControllerAnimated:completion:),YES,^{
                    transitioningGrok=NO;
                    if(!t.presentingViewController&&!t.parentViewController)Float(p,cmd,t,NO,nil);
                    else NSLog(@"[Xexperiment27] Native controller remained attached; switch cancelled");
                });
            }] forControlEvents:UIControlEventTouchUpInside];
            [view addSubview:button];
            [NSLayoutConstraint activateConstraints:@[
                [button.trailingAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.trailingAnchor constant:-12],
                [button.topAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.topAnchor constant:48],
                [button.heightAnchor constraintEqualToConstant:36]]];
            objc_setAssociatedObject(target,&NativeSwitchKey,button,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if(done)done();
    });
}
static void Float(UIViewController *source,SEL cmd,UIViewController *target,BOOL animated,void(^done)(void)){
    UIWindowScene *scene=source.viewIfLoaded.window.windowScene;UIWindow *base=AppWindow(scene);
    if(!scene||!base||target.parentViewController||target.presentingViewController){Native(source,cmd,target,animated,done);return;}
    if(activeOverlay)[activeOverlay closePanel];
    // Restore the build 25 proven presentation route. Do not extract a child
    // from a live native tray or navigation controller.
    UIButton *old=objc_getAssociatedObject(target,&NativeSwitchKey);
    [old removeFromSuperview];objc_setAssociatedObject(target,&NativeSwitchKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    X25Overlay *p=[X25Overlay new];p.content=target;p.source=source;p.baseWindow=base;
    X25PanelWindow *w=[[X25PanelWindow alloc]initWithWindowScene:scene];CGRect bounds=UIEdgeInsetsInsetRect(base.bounds,UIEdgeInsetsMake(base.safeAreaInsets.top+8,8,base.safeAreaInsets.bottom+8,8));
    CGFloat width=MIN(370,bounds.size.width*.88),height=MIN(540,bounds.size.height*.70);
    w.frame=CGRectMake(CGRectGetMaxX(bounds)-width,CGRectGetMaxY(bounds)-height,width,height);w.backgroundColor=UIColor.clearColor;
    w.windowLevel=UIWindowLevelNormal+1;p.overlayWindow=w;activeOverlay=p;
    w.rootViewController=p;w.hidden=NO;[p loadViewIfNeeded];[p.view setNeedsLayout];[p.view layoutIfNeeded];
    if(done)done();
    NSLog(@"[Xexperiment27] Floating complete native %@",ClassName(target));
}
static void Present(UIViewController *self,SEL cmd,UIViewController *target,BOOL animated,void(^done)(void)){
    if(!Main()||transitioningGrok||!target||!self.viewIfLoaded.window||Inside(self,activeOverlay.content)){OrigPresent(self,cmd,target,animated,done);return;}
    BOOL match=ContainsGrok(target,0);
    if(!match&&PossibleHost(target)){[target loadViewIfNeeded];match=ContainsGrok(target,0);}
    if(!match||target.parentViewController||target.presentingViewController){OrigPresent(self,cmd,target,animated,done);return;}
    if([Mode() isEqualToString:@"floating"])Float(self,cmd,target,animated,done);
    else Native(self,cmd,target,animated,done);
}
static void Dismiss(UIViewController *self,SEL cmd,BOOL animated,void(^done)(void)){
    X25Overlay *p=activeOverlay;
    if(Main()&&p&&(Inside(self,p.content)||self==p.nativeOwner)&&!self.presentedViewController){[p closePanel];if(done)done();return;}
    OrigDismiss(self,cmd,animated,done);
}
static BOOL (*OrigBecome)(UIResponder*,SEL);
static BOOL Become(UIResponder *self,SEL cmd){
    if(Main()&&activeOverlay&&[self isKindOfClass:UIView.class]&&((UIView*)self).window==activeOverlay.overlayWindow)
        [activeOverlay.overlayWindow makeKeyWindow];
    return OrigBecome(self,cmd);
}

// Only exact t.co URLs may be substituted, and only with an HTTP(S) destination
// explicitly supplied in the same native routing call or URL entity.
static NSCache<NSString*,NSURL*> *LinkCache;
static NSURL *HTTPURL(id value){
    NSURL *u=[value isKindOfClass:NSURL.class]?value:([value isKindOfClass:NSString.class]?[NSURL URLWithString:value]:nil);
    NSString *scheme=u.scheme.lowercaseString;
    return u.host.length&&([scheme isEqualToString:@"http"]||[scheme isEqualToString:@"https"])&&!u.user&&!u.password?u:nil;
}
static NSString *ShortKey(id value){
    NSURL *u=HTTPURL(value);
    if(![u.host.lowercaseString isEqualToString:@"t.co"]||u.port||u.query||u.fragment)return nil;
    NSString *p=u.path;
    if(p.length<2||p.length>65||[[p substringFromIndex:1] rangeOfCharacterFromSet:NSCharacterSet.alphanumericCharacterSet.invertedSet].location!=NSNotFound)return nil;
    return p;
}
static NSURL *RememberLink(id shortURL,id expanded){
    NSString *key=ShortKey(shortURL);NSURL *dest=HTTPURL(expanded);
    if(!key||!dest||[dest.host.lowercaseString isEqualToString:@"t.co"])return nil;
    [LinkCache setObject:dest forKey:key];return dest;
}
static id ExpandLink(id input,id supplied){
    NSString *key=ShortKey(input);if(!key)return input;
    NSURL *dest=RememberLink(input,supplied)?:[LinkCache objectForKey:key];
    if(!dest)return input;
    return [input isKindOfClass:NSString.class]?dest.absoluteString:dest;
}
static void ReadLinkEntities(id node,NSUInteger depth,NSUInteger *budget){
    if(!node||depth>32||!*budget)return;--*budget;
    if([node isKindOfClass:NSDictionary.class]){
        NSDictionary *d=node;
        id expanded=d[@"expanded_url"]?:d[@"expandedUrl"]?:d[@"expandedURL"];
        if(expanded)RememberLink(d[@"url"]?:d[@"shortened_url"],expanded);
        for(id value in d.allValues)ReadLinkEntities(value,depth+1,budget);
    }else if([node isKindOfClass:NSArray.class]){
        for(id value in node){ReadLinkEntities(value,depth+1,budget);if(!*budget)break;}
    }
}
static id (*OrigJSON)(id,SEL,NSData*,NSJSONReadingOptions,NSError**);
static id LinkJSON(id self,SEL cmd,NSData *data,NSJSONReadingOptions options,NSError **error){
    id result=OrigJSON(self,cmd,data,options,error);
    if(result && data.length<16*1024*1024){
        static NSData *needle;static dispatch_once_t once;dispatch_once(&once,^{needle=[@"expanded" dataUsingEncoding:NSUTF8StringEncoding];});
        if([data rangeOfData:needle options:0 range:NSMakeRange(0,data.length)].location!=NSNotFound){
            NSUInteger budget=100000;ReadLinkEntities(result,0,&budget);
        }
    }
    return result;
}
static WKNavigation *(*OrigWebLoad)(WKWebView*,SEL,NSURLRequest*);
static WKNavigation *LinkWebLoad(WKWebView *self,SEL cmd,NSURLRequest *request){
    NSURL *expanded=ExpandLink(request.URL,nil);
    if(![expanded isEqual:request.URL]&&[request.HTTPMethod.uppercaseString isEqualToString:@"GET"]&&!request.HTTPBody&&!request.HTTPBodyStream){
        // Never send headers (especially auth/cookies) intended for t.co to a
        // different origin. WebKit supplies its own destination cookies.
        request=[NSURLRequest requestWithURL:expanded cachePolicy:request.cachePolicy timeoutInterval:request.timeoutInterval];
    }
    return OrigWebLoad(self,cmd,request);
}
static id (*OrigSafari)(id,SEL,NSURL*,SFSafariViewControllerConfiguration*);
static id LinkSafari(id self,SEL cmd,NSURL *url,SFSafariViewControllerConfiguration *cfg){
    return OrigSafari(self,cmd,ExpandLink(url,nil),cfg);
}
static id (*OrigSafariSimple)(id,SEL,NSURL*);
static id LinkSafariSimple(id self,SEL cmd,NSURL *url){
    return OrigSafariSimple(self,cmd,ExpandLink(url,nil));
}
static void (*OrigOpenExternal)(UIApplication*,SEL,NSURL*,NSDictionary*,void(^)(BOOL));
static void LinkOpenExternal(UIApplication *app,SEL cmd,NSURL *url,NSDictionary *opts,void(^done)(BOOL)){
    OrigOpenExternal(app,cmd,ExpandLink(url,nil),opts,done);
}
static BOOL ObjectArgs(Method m,unsigned count){
    if(method_getNumberOfArguments(m)!=count+2)return NO;
    for(unsigned i=2;i<count+2;i++){char *t=method_copyArgumentType(m,i);BOOL valid=t&&t[0]=='@';free(t);if(!valid)return NO;}
    return YES;
}
// Verified selector names in the X 12.44 T1Twitter Mach-O. Only hook actual
// implementations with matching object ABI (not inherited copies).
static void InstallNativeLinkRoutes(void){
    unsigned n=0;Class *classes=objc_copyClassList(&n);
    for(unsigned i=0;i<n;i++){
        for(unsigned meta=0;meta<2;meta++){
            Class c=meta?object_getClass(classes[i]):classes[i];
            unsigned methods=0;Method *list=class_copyMethodList(c,&methods);
            for(unsigned j=0;j<methods;j++){
                Method m=list[j];SEL sel=method_getName(m);const char *name=sel_getName(sel);
                IMP original=method_getImplementation(m);IMP replacement=NULL;
                char *ret=method_copyReturnType(m);char r=ret?ret[0]:0;free(ret);
                if(!strcmp(name,"t1_openURL:account:scribeContext:expandedURL:")&&ObjectArgs(m,4)&&r=='v'){
                    replacement=imp_implementationWithBlock(^(id self,id url,id account,id context,id expanded){
                        ((void(*)(id,SEL,id,id,id,id))original)(self,sel,ExpandLink(url,expanded),account,context,expanded);
                    });
                }else if(!strcmp(name,"handlerForURL:account:scribeContext:expandedURL:")&&ObjectArgs(m,4)&&r=='@'){
                    replacement=imp_implementationWithBlock(^id(id self,id url,id account,id context,id expanded){
                        return ((id(*)(id,SEL,id,id,id,id))original)(self,sel,ExpandLink(url,expanded),account,context,expanded);
                    });
                }else if(!strcmp(name,"handlerForURL:account:scribeContext:expandedURL:sourceViewController:")&&ObjectArgs(m,5)&&r=='@'){
                    replacement=imp_implementationWithBlock(^id(id self,id url,id account,id context,id expanded,id source){
                        return ((id(*)(id,SEL,id,id,id,id,id))original)(self,sel,ExpandLink(url,expanded),account,context,expanded,source);
                    });
                }else if(!strcmp(name,"_t1_handlerForURL:expandedURL:account:scribeContext:sourceViewController:")&&ObjectArgs(m,5)&&r=='@'){
                    replacement=imp_implementationWithBlock(^id(id self,id url,id expanded,id account,id context,id source){
                        return ((id(*)(id,SEL,id,id,id,id,id))original)(self,sel,ExpandLink(url,expanded),expanded,account,context,source);
                    });
                }else if(!strcmp(name,"_t1_handlerForURL:expandedURL:account:scribeContext:sourceViewController:webviewFactory:")&&ObjectArgs(m,6)&&r=='@'){
                    replacement=imp_implementationWithBlock(^id(id self,id url,id expanded,id account,id context,id source,id factory){
                        return ((id(*)(id,SEL,id,id,id,id,id,id))original)(self,sel,ExpandLink(url,expanded),expanded,account,context,source,factory);
                    });
                }
                if(replacement)method_setImplementation(m,replacement);
            }
            free(list);
        }
    }
    free(classes);
}
static void Hook(Class c,SEL s,IMP new,IMP *old);
static void InstallLinkRepair(void){
    LinkCache=[NSCache new];LinkCache.countLimit=4096;
    Hook(object_getClass(NSJSONSerialization.class),@selector(JSONObjectWithData:options:error:),(IMP)LinkJSON,(IMP*)&OrigJSON);
    Hook(WKWebView.class,@selector(loadRequest:),(IMP)LinkWebLoad,(IMP*)&OrigWebLoad);
    Hook(SFSafariViewController.class,@selector(initWithURL:configuration:),(IMP)LinkSafari,(IMP*)&OrigSafari);
    Hook(SFSafariViewController.class,@selector(initWithURL:),(IMP)LinkSafariSimple,(IMP*)&OrigSafariSimple);
    Hook(UIApplication.class,@selector(openURL:options:completionHandler:),(IMP)LinkOpenExternal,(IMP*)&OrigOpenExternal);
    InstallNativeLinkRoutes();
}

static void MigrateSettings(void){
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    if(![d boolForKey:@"Xexperiment28Migrated"]){
        // The old default hid all view counts. Restore visible counts once;
        // subsequent user changes in tweak settings remain respected.
        [d setBool:NO forKey:@"hide_view_count"];
        [d setBool:YES forKey:@"Xexperiment28Migrated"];
    }
    if(![d boolForKey:@"Xexperiment29BrowserMigrated"]){
        [d setBool:NO forKey:@"always_open_safari"];
        [d setBool:NO forKey:@"alwaysOpenSafari"];
        [d setBool:YES forKey:@"Xexperiment29BrowserMigrated"];
    }
}
// Cap only X's ordinary HTTP(S) video CDN items when no lower cap is
// already configured. Preserve user quality restrictions and AVPlayer state.
static BOOL IsXVideo(AVPlayerItem *item){
    if(![item.asset isKindOfClass:AVURLAsset.class])return NO;
    NSURL *u=((AVURLAsset*)item.asset).URL;
    NSString *h=u.host.lowercaseString;
    return [h isEqualToString:@"video.twimg.com"]||[h hasSuffix:@".video.twimg.com"];
}
static void TuneVideo(AVPlayer *p){
    AVPlayerItem *item=p.currentItem;
    if(!IsXVideo(item))return;
    double cap=item.preferredPeakBitRate;
    if(cap==0||cap>1800000)item.preferredPeakBitRate=1800000;
    NSTimeInterval buffer=item.preferredForwardBufferDuration;
    if(buffer<8)item.preferredForwardBufferDuration=8;
}
static void (*OrigReplaceItem)(AVPlayer*,SEL,AVPlayerItem*);
static void ReplaceItem(AVPlayer *p,SEL cmd,AVPlayerItem *item){
    OrigReplaceItem(p,cmd,item);
    dispatch_async(dispatch_get_main_queue(),^{if(p.currentItem==item)TuneVideo(p);});
}

// Private history uses the existing build 24 duration store. Supplement it with
// thumbnails and verified post identifiers only when a visible AVPlayerLayer
// can be associated with a native post model. Never persist signed URLs.
static NSString *AssetKey(AVPlayerItem *item){
    if(![item.asset isKindOfClass:AVURLAsset.class])return nil;
    NSURL *u=((AVURLAsset*)item.asset).URL;
    if(!u.host.length||!u.path.length)return nil;
    NSData *d=[[NSString stringWithFormat:@"%@%@",u.host.lowercaseString,u.path] dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];CC_SHA256(d.bytes,(CC_LONG)d.length,hash);
    NSMutableString *s=[NSMutableString string];for(NSUInteger i=0;i<sizeof(hash);i++)[s appendFormat:@"%02x",hash[i]];return s;
}
static id ReadObject(id o,NSString *name){
    if(!o)return nil;SEL s=NSSelectorFromString(name);Method m=class_getInstanceMethod(object_getClass(o),s);
    if(!m||method_getNumberOfArguments(m)!=2)return nil;
    char *t=method_copyReturnType(m);BOOL ok=t&&t[0]=='@';free(t);
    return ok?((id(*)(id,SEL))objc_msgSend)(o,s):nil;
}
static NSString *ReadID(id o){
    if(!o)return nil;
    for(NSString *name in @[@"statusID",@"statusId",@"tweetID"]){
        SEL s=NSSelectorFromString(name);Method m=class_getInstanceMethod(object_getClass(o),s);
        if(!m||method_getNumberOfArguments(m)!=2)continue;
        char *t=method_copyReturnType(m);char c=t?t[0]:0;free(t);
        NSString *value=nil;
        if(c=='q'||c=='Q'){unsigned long long n=((unsigned long long(*)(id,SEL))objc_msgSend)(o,s);if(n>0)value=[NSString stringWithFormat:@"%llu",n];}
        else if(c=='@'){id v=ReadObject(o,name);if([v isKindOfClass:NSString.class])value=v;else if([v isKindOfClass:NSNumber.class])value=[v stringValue];}
        if(value.length>=15&&value.length<=22&&[value rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location==NSNotFound)return value;
    }return nil;
}
static NSString *PostIDForView(UIView *v){
    for(UIView *p=v;p;p=p.superview){
        for(NSString *n in @[@"status",@"tweet",@"twitterStatus",@"sourceStatus"]){
            id obj=ReadObject(p,n);NSString *sid=ReadID(obj);if(sid)return sid;
        }
        NSString *sid=ReadID(p);if(sid)return sid;
    }return nil;
}
static BOOL LayerMatches(CALayer *layer,AVPlayer *p,NSUInteger depth){
    if(depth>5)return NO;
    if([layer isKindOfClass:AVPlayerLayer.class]&&((AVPlayerLayer*)layer).player==p)return YES;
    for(CALayer *l in layer.sublayers)if(LayerMatches(l,p,depth+1))return YES;
    return NO;
}
static UIView *FindPlayer(UIView *v,AVPlayer *p,NSUInteger depth){
    if(depth>28||v.hidden||v.alpha<.05||!v.window)return nil;
    for(UIView *c in v.subviews){UIView *found=FindPlayer(c,p,depth+1);if(found)return found;}
    if([v.layer isKindOfClass:AVPlayerLayer.class]&&((AVPlayerLayer*)v.layer).player==p)return v;
    for(CALayer *l in v.layer.sublayers)if(![l.delegate isKindOfClass:UIView.class]&&LayerMatches(l,p,0))return v;
    return nil;
}
static NSURL *ThumbFolder(void){
    NSURL *dir=[NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    dir=[dir URLByAppendingPathComponent:@"X25WatchThumbs" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];return dir;
}
static NSDictionary *Meta(void){return [NSUserDefaults.standardUserDefaults dictionaryForKey:MetadataKey]?:@{};}
static void MergeMeta(NSString *key,NSDictionary *entry){
    if(!Main()||!key)return;
    NSMutableDictionary *all=[Meta() mutableCopy];NSMutableDictionary *m=[all[key] mutableCopy]?:[NSMutableDictionary dictionary];[m addEntriesFromDictionary:entry];all[key]=m;
    if(all.count>1000){NSDictionary *history=[NSUserDefaults.standardUserDefaults dictionaryForKey:HistoryKey]?:@{};for(NSString *k in [all.allKeys copy])if(!history[k]&&![k isEqualToString:key]&&all.count>1000)[all removeObjectForKey:k];}
    [NSUserDefaults.standardUserDefaults setObject:all forKey:MetadataKey];
}
@interface X25MetaState:NSObject
@property(nonatomic,weak) AVPlayer *player;
@property(nonatomic,weak) AVPlayerItem *item;
@property(nonatomic,strong) id token;
@property(nonatomic,copy) NSString *key;
@property(nonatomic) double lastPosition,lastWall;
@property(nonatomic) BOOL thumbnailAttempted;
@end
@implementation X25MetaState
- (void)dealloc{if(_player&&_token)[_player removeTimeObserver:_token];}
@end
static char MetaStateKey;
static void Capture(AVPlayer *p){
    if(!p||objc_getAssociatedObject(p,&MetaStateKey))return;
    X25MetaState *s=[X25MetaState new];s.player=p;
    __weak X25MetaState *weak=s;
    s.token=[p addPeriodicTimeObserverForInterval:CMTimeMake(2,1) queue:dispatch_get_main_queue() usingBlock:^(CMTime t){
        X25MetaState *state=weak;AVPlayer *player=state.player;if(!state||!player)return;
        AVPlayerItem *item=player.currentItem;double pos=CMTimeGetSeconds(t),wall=NSProcessInfo.processInfo.systemUptime;
        if(item!=state.item){state.item=item;state.key=AssetKey(item);state.lastPosition=pos;state.lastWall=wall;state.thumbnailAttempted=NO;return;}
        double delta=pos-state.lastPosition,elapsed=wall-state.lastWall;state.lastPosition=pos;state.lastWall=wall;
        if(!state.key||!isfinite(pos)||delta<=0||elapsed<=0||elapsed>4||delta>elapsed*MAX(1,player.rate)+.4||player.timeControlStatus!=AVPlayerTimeControlStatusPlaying||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
        NSDictionary *history=[NSUserDefaults.standardUserDefaults dictionaryForKey:HistoryKey];if(!history[state.key])return;
        UIView *visible=nil;for(UIScene *scene in UIApplication.sharedApplication.connectedScenes)if([scene isKindOfClass:UIWindowScene.class]&&scene.activationState==UISceneActivationStateForegroundActive){
            UIWindow *win=AppWindow((UIWindowScene*)scene);visible=FindPlayer(win.rootViewController.viewIfLoaded,player,0);if(visible)break;}
        if(!visible)return;
        CGRect rect=[visible convertRect:visible.bounds toView:visible.window];if(CGRectIsEmpty(CGRectIntersection(rect,visible.window.bounds)))return;
        NSString *key=state.key;NSString *sid=PostIDForView(visible);
        NSMutableDictionary *entry=[@{@"lastPosition":@(pos),@"lastSeen":@([NSDate.date timeIntervalSince1970])} mutableCopy];if(sid)entry[@"postID"]=sid;MergeMeta(key,entry);
        if(!state.thumbnailAttempted){state.thumbnailAttempted=YES;NSURL *dest=[ThumbFolder() URLByAppendingPathComponent:[key stringByAppendingString:@".jpg"]];
            if([NSFileManager.defaultManager fileExistsAtPath:dest.path])return;
            AVAssetImageGenerator *gen=[[AVAssetImageGenerator alloc]initWithAsset:item.asset];gen.appliesPreferredTrackTransform=YES;gen.maximumSize=CGSizeMake(220,140);
            [gen generateCGImagesAsynchronouslyForTimes:@[[NSValue valueWithCMTime:t]] completionHandler:^(CMTime requested,CGImageRef image,CMTime actual,AVAssetImageGeneratorResult result,NSError *error){
                if(result==AVAssetImageGeneratorSucceeded&&image){NSData *data=UIImageJPEGRepresentation([UIImage imageWithCGImage:image],.72);[data writeToURL:dest atomically:YES];}
                (void)gen;
            }];
        }
    }];
    objc_setAssociatedObject(p,&MetaStateKey,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void (*OrigPlay)(AVPlayer*,SEL);
static void Play(AVPlayer *p,SEL cmd){OrigPlay(p,cmd);dispatch_async(dispatch_get_main_queue(),^{TuneVideo(p);Capture(p);});}
static void (*OrigRate)(AVPlayer*,SEL,float);
static void Rate(AVPlayer *p,SEL cmd,float rate){OrigRate(p,cmd,rate);if(rate>0)dispatch_async(dispatch_get_main_queue(),^{TuneVideo(p);Capture(p);});}

@interface X25History:UITableViewController<UISearchResultsUpdating>
@property(nonatomic,strong) NSArray<NSString*> *keys,*filtered;
@property(nonatomic,strong) NSDictionary *history,*metadata;
@end
@implementation X25History
- (void)viewDidLoad{
    [super viewDidLoad];self.title=@"Video Watch History";
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
    self.navigationItem.rightBarButtonItems=@[[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemAction target:self action:@selector(exportHistory)],[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(reload)]];
    UISearchController *s=[[UISearchController alloc]initWithSearchResultsController:nil];s.searchResultsUpdater=self;s.obscuresBackgroundDuringPresentation=NO;s.searchBar.placeholder=@"Search video or post ID";self.navigationItem.searchController=s;
    self.tableView.rowHeight=84;[self reload];
}
- (void)done{[self dismissViewControllerAnimated:YES completion:nil];}
- (void)reload{
    self.history=[NSUserDefaults.standardUserDefaults dictionaryForKey:HistoryKey]?:@{};self.metadata=Meta();
    self.keys=[self.history keysSortedByValueUsingComparator:^NSComparisonResult(id a,id b){return [b[@"lastWatched"] compare:a[@"lastWatched"]];}];
    [self updateSearchResultsForSearchController:self.navigationItem.searchController];
}
- (void)updateSearchResultsForSearchController:(UISearchController*)s{
    NSString *q=s.searchBar.text.lowercaseString;
    if(!q.length)self.filtered=self.keys;
    else{NSMutableArray *a=[NSMutableArray array];for(NSString *k in self.keys)if([k containsString:q]||[self.metadata[k][@"postID"] containsString:q])[a addObject:k];self.filtered=a;}
    if(!self.filtered.count){UILabel *l=[UILabel new];l.text=self.keys.count?@"No matching videos":@"No recorded videos yet.\nPlay a video for several seconds.";l.textAlignment=NSTextAlignmentCenter;l.numberOfLines=0;l.textColor=UIColor.secondaryLabelColor;self.tableView.backgroundView=l;}else self.tableView.backgroundView=nil;
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView*)t numberOfRowsInSection:(NSInteger)s{return self.filtered.count;}
- (UITableViewCell*)tableView:(UITableView*)t cellForRowAtIndexPath:(NSIndexPath*)p{
    UITableViewCell *cell=[t dequeueReusableCellWithIdentifier:@"watch"];if(!cell)cell=[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"watch"];
    NSString *key=self.filtered[p.row];NSDictionary *v=self.history[key],*m=self.metadata[key];NSString *sid=m[@"postID"];
    double watched=[v[@"watchedSeconds"] doubleValue],pos=[m[@"lastPosition"] doubleValue],duration=[v[@"duration"] doubleValue];
    if(!m[@"lastPosition"])pos=[v[@"maxPosition"] doubleValue];
    cell.textLabel.text=sid?[NSString stringWithFormat:@"Post %@",sid]:[NSString stringWithFormat:@"Video %@",[key substringToIndex:MIN(8,key.length)]];
    NSString *date=[NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:[v[@"lastWatched"] doubleValue]] dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
    cell.detailTextLabel.numberOfLines=2;cell.detailTextLabel.text=[NSString stringWithFormat:@"Watched %.0fs · Position %.0fs%@\n%@",watched,pos,duration>0?[NSString stringWithFormat:@" / %.0fs",duration]:@"",date];
    UIImage *image=[UIImage imageWithContentsOfFile:[[ThumbFolder() URLByAppendingPathComponent:[key stringByAppendingString:@".jpg"]] path]];
    cell.imageView.image=image?:[UIImage systemImageNamed:@"film"];cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;return cell;
}
- (void)tableView:(UITableView*)t didSelectRowAtIndexPath:(NSIndexPath*)p{
    [t deselectRowAtIndexPath:p animated:YES];NSString *key=self.filtered[p.row];NSString *sid=self.metadata[key][@"postID"];
    double pos=[self.metadata[key][@"lastPosition"] doubleValue];
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Watched video" message:sid?[NSString stringWithFormat:@"Last recorded position %.0fs. Open the original post; automatic seek is not available yet.",pos]:@"This older entry has no verified post ID. Playback time is retained." preferredStyle:UIAlertControllerStyleAlert];
    if(sid){NSURL *url=[NSURL URLWithString:[NSString stringWithFormat:@"https://x.com/i/status/%@",sid]];
        [a addAction:[UIAlertAction actionWithTitle:@"Open post" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){[self dismissViewControllerAnimated:YES completion:^{[UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];}];}]];
        [a addAction:[UIAlertAction actionWithTitle:@"Copy post link" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){UIPasteboard.generalPasteboard.string=url.absoluteString;BOOL ok=[UIPasteboard.generalPasteboard.string isEqualToString:url.absoluteString];UIAlertController *notice=[UIAlertController alertControllerWithTitle:ok?@"Copied":@"Copy failed" message:url.absoluteString preferredStyle:UIAlertControllerStyleAlert];[notice addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:notice animated:YES completion:nil];}]];
    }[a addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:a animated:YES completion:nil];
}
- (void)exportHistory{
    NSMutableArray *rows=[NSMutableArray array];for(NSString *key in self.keys){NSMutableDictionary *v=[self.history[key] mutableCopy];v[@"assetFingerprint"]=key;[v addEntriesFromDictionary:self.metadata[key]?:@{}];[rows addObject:v];}
    NSData *d=[NSJSONSerialization dataWithJSONObject:rows options:NSJSONWritingPrettyPrinted error:nil];NSURL *u=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"Xexperiment-watch-history.json"]];if(![d writeToURL:u atomically:YES])return;
    UIActivityViewController *a=[[UIActivityViewController alloc]initWithActivityItems:@[u] applicationActivities:nil];a.popoverPresentationController.barButtonItem=self.navigationItem.rightBarButtonItems.firstObject;[self presentViewController:a animated:YES completion:nil];
}
@end
static void ShowHistory(id self,SEL cmd){
    if(![self isKindOfClass:UIViewController.class])return;
    UINavigationController *nav=[[UINavigationController alloc]initWithRootViewController:[X25History new]];
    nav.modalPresentationStyle=UIModalPresentationPageSheet;[(UIViewController*)self presentViewController:nav animated:YES completion:nil];
}
static void ShowGrokMode(id self,SEL cmd){
    if(![self isKindOfClass:UIViewController.class])return;
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Grok Presentation" message:@"Choose the default for post queries. Switch modes from the active conversation." preferredStyle:UIAlertControllerStyleAlert];
    for(NSArray *entry in @[@[@"native",@"Native popup"],@[@"floating",@"Floating window"]]){
        NSString *key=entry[0],*title=entry[1];if([Mode() isEqualToString:key])title=[title stringByAppendingString:@" ✓"];
        [a addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){SetMode(key);}]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];[(UIViewController*)self presentViewController:a animated:YES completion:nil];
}
static void ShowBrowserMode(id self,SEL cmd){
    if(![self isKindOfClass:UIViewController.class])return;
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    BOOL external=[d boolForKey:@"always_open_safari"];
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Link Browser" message:@"Default for post links. The native Open in browser action remains available." preferredStyle:UIAlertControllerStyleAlert];
    for(NSNumber *choice in @[@NO,@YES]){
        BOOL safari=choice.boolValue;NSString *title=safari?@"Safari":@"In-app browser";
        if(safari==external)title=[title stringByAppendingString:@" ✓"];
        [a addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
            [d setBool:safari forKey:@"always_open_safari"];
            [d setBool:safari forKey:@"alwaysOpenSafari"];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [(UIViewController*)self presentViewController:a animated:YES completion:nil];
}
static void AddSettingsRows(id self){
    SEL get=NSSelectorFromString(@"sections"),set=NSSelectorFromString(@"setSections:");
    if(![self respondsToSelector:get]||![self respondsToSelector:set])return;
    id current=((id(*)(id,SEL))objc_msgSend)(self,get);if(![current isKindOfClass:NSArray.class])return;
    NSMutableArray *rows=[current mutableCopy];
    for(NSDictionary *row in rows)if([row[@"action"] isEqualToString:@"x26_showVideoHistory"])return;
    NSArray *newRows=@[
      @{@"title":@"Video Watch History",@"subtitle":@"Watched videos, playback positions and post links",@"icon":@"media_tab_stroke",@"action":@"x26_showVideoHistory"},
      @{@"title":@"Link Browser",@"subtitle":@"Choose in-app browser or Safari",@"icon":@"globe",@"action":@"x29_showBrowserMode"},
      @{@"title":@"Grok Presentation",@"subtitle":@"Default native popup or floating window",@"icon":@"grok_icon_stroke",@"action":@"x26_showGrokMode"}];
    [rows insertObjects:newRows atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0,newRows.count)]];
    ((void(*)(id,SEL,id))objc_msgSend)(self,set,rows);
    id table=ReadObject(self,@"tableView");if([table isKindOfClass:UITableView.class])[table reloadData];
}
static void AddSettingsMenu(Class c){
    if(!c)return;
    class_addMethod(c,NSSelectorFromString(@"x26_showVideoHistory"),(IMP)ShowHistory,"v@:");
    class_addMethod(c,NSSelectorFromString(@"x29_showBrowserMode"),(IMP)ShowBrowserMode,"v@:");
    class_addMethod(c,NSSelectorFromString(@"x26_showGrokMode"),(IMP)ShowGrokMode,"v@:");
    for(NSString *name in @[@"setupSections",@"viewDidLoad"]){
        SEL sel=NSSelectorFromString(name);Method m=class_getInstanceMethod(c,sel);if(!m)continue;
        IMP original=method_getImplementation(m);
        IMP replacement=imp_implementationWithBlock(^(id self){((void(*)(id,SEL))original)(self,sel);AddSettingsRows(self);});
        class_replaceMethod(c,sel,replacement,method_getTypeEncoding(m));
    }
}
static void Hook(Class c,SEL s,IMP new,IMP *old){
    Method m=class_getInstanceMethod(c,s);if(!m)return;*old=method_getImplementation(m);class_replaceMethod(c,s,new,method_getTypeEncoding(m));
}
__attribute__((constructor))static void Start25(void){
    dispatch_async(dispatch_get_main_queue(),^{
        // Install after build 24's main-queue setup. We chain the existing play/rate
        // hooks without changing their behavior, including the confirmed seek fix.
        dispatch_async(dispatch_get_main_queue(),^{
            MigrateSettings();
            InstallLinkRepair();
            Hook(UIViewController.class,@selector(presentViewController:animated:completion:),(IMP)Present,(IMP*)&OrigPresent);
            Hook(UIViewController.class,@selector(dismissViewControllerAnimated:completion:),(IMP)Dismiss,(IMP*)&OrigDismiss);
            Hook(UIResponder.class,@selector(becomeFirstResponder),(IMP)Become,(IMP*)&OrigBecome);
            Hook(AVPlayer.class,@selector(play),(IMP)Play,(IMP*)&OrigPlay);
            Hook(AVPlayer.class,@selector(setRate:),(IMP)Rate,(IMP*)&OrigRate);
            Hook(AVPlayer.class,@selector(replaceCurrentItemWithPlayerItem:),(IMP)ReplaceItem,(IMP*)&OrigReplaceItem);
            AddSettingsMenu(NSClassFromString(@"ModernSettingsViewController"));
            NSLog(@"[Xexperiment29] Compact Grok window and link repair installed");
        });
    });
}

