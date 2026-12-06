// Xexperiment 25: nonmodal native Grok and local watch history.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

static NSString *const HistoryKey=@"Xexperiment24WatchHistory";
static NSString *const MetadataKey=@"Xexperiment25WatchMetadata";
static NSString *const GrokTray=@"GrokTrayContentViewController";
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
@property(nonatomic,strong) UIView *card,*header,*body,*resizeHandle;
@property(nonatomic,strong) UIButton *minButton;
@property(nonatomic,weak) UIWindow *baseWindow;
@property(nonatomic,strong) X25PanelWindow *overlayWindow;
@property(nonatomic) BOOL minimized,expanded;
@property(nonatomic) CGRect savedFrame;
@property(nonatomic) CGPoint gestureStart;
@property(nonatomic) CGRect gestureFrame;
- (void)closePanel;
- (void)toggleMin;
- (void)toggleExpand;
@end
static X25Overlay *activeOverlay;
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
    CGRect b=self.view.bounds;UIEdgeInsets in=self.view.safeAreaInsets;
    return UIEdgeInsetsInsetRect(b,UIEdgeInsetsMake(in.top+8,8,in.bottom+8,8));
}
- (CGRect)clamp:(CGRect)r{
    CGRect b=[self usableBounds];
    CGFloat minW=MIN(230,CGRectGetWidth(b)),minH=MIN(self.minimized?48:260,CGRectGetHeight(b));
    r.size.width=MIN(CGRectGetWidth(b),MAX(minW,r.size.width));
    r.size.height=MIN(CGRectGetHeight(b),MAX(minH,r.size.height));
    r.origin.x=MAX(CGRectGetMinX(b),MIN(r.origin.x,CGRectGetMaxX(b)-r.size.width));
    r.origin.y=MAX(CGRectGetMinY(b),MIN(r.origin.y,CGRectGetMaxY(b)-r.size.height));
    return r;
}
- (void)viewDidLoad{
    [super viewDidLoad];self.view.backgroundColor=UIColor.clearColor;
    self.card=[[UIView alloc]initWithFrame:CGRectZero];self.card.backgroundColor=UIColor.systemBackgroundColor;
    self.card.layer.cornerRadius=18;self.card.layer.masksToBounds=YES;
    self.card.layer.borderWidth=1;self.card.layer.borderColor=UIColor.separatorColor.CGColor;
    [self.view addSubview:self.card];self.overlayWindow.panel=self.card;
    self.header=[UIView new];self.header.backgroundColor=UIColor.secondarySystemBackgroundColor;
    [self.card addSubview:self.header];
    UILabel *title=[UILabel new];title.text=@"Grok";title.font=[UIFont boldSystemFontOfSize:16];title.accessibilityTraits=UIAccessibilityTraitHeader;
    UIStackView *buttons=[[UIStackView alloc]initWithArrangedSubviews:@[
        title,[UIView new],
        (self.minButton=IconButton(@"minus",@"Minimize or restore Grok",self,@selector(toggleMin))),
        IconButton(@"arrow.up.left.and.arrow.down.right",@"Expand or restore Grok",self,@selector(toggleExpand)),
        IconButton(@"xmark",@"Close Grok",self,@selector(closePanel))
    ]];
    buttons.axis=UILayoutConstraintAxisHorizontal;buttons.alignment=UIStackViewAlignmentCenter;buttons.spacing=10;
    buttons.translatesAutoresizingMaskIntoConstraints=NO;[self.header addSubview:buttons];
    [NSLayoutConstraint activateConstraints:@[[buttons.leadingAnchor constraintEqualToAnchor:self.header.leadingAnchor constant:12],[buttons.trailingAnchor constraintEqualToAnchor:self.header.trailingAnchor constant:-12],[buttons.topAnchor constraintEqualToAnchor:self.header.topAnchor],[buttons.bottomAnchor constraintEqualToAnchor:self.header.bottomAnchor]]];
    for(UIView *v in buttons.arrangedSubviews)if([v isKindOfClass:UIButton.class])[v.widthAnchor constraintEqualToConstant:30].active=YES;
    UIPanGestureRecognizer *pan=[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(drag:)];
    [title addGestureRecognizer:pan];title.userInteractionEnabled=YES;
    [self.header addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(drag:)]];
    self.body=[UIView new];self.body.clipsToBounds=YES;[self.card addSubview:self.body];
    [self addChildViewController:self.content];UIView *v=self.content.view;
    v.frame=self.body.bounds;v.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [self.body addSubview:v];[self.content didMoveToParentViewController:self];
    self.resizeHandle=[UIView new];self.resizeHandle.backgroundColor=UIColor.secondarySystemBackgroundColor;
    [self.card addSubview:self.resizeHandle];self.resizeHandle.accessibilityLabel=@"Drag to resize Grok";
    UIImageView *grip=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:@"arrow.up.left.and.arrow.down.right"]];
    grip.tintColor=UIColor.secondaryLabelColor;grip.contentMode=UIViewContentModeCenter;grip.frame=CGRectMake(0,0,30,30);
    [self.resizeHandle addSubview:grip];[self.resizeHandle addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(resize:)]];
}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];
    if(CGRectIsEmpty(self.card.frame)){CGRect b=[self usableBounds];CGFloat w=MIN(370,CGRectGetWidth(b)*.88),h=MIN(540,CGRectGetHeight(b)*.63);
        self.card.frame=CGRectMake(CGRectGetMaxX(b)-w,CGRectGetMaxY(b)-h,w,h);}
    self.card.frame=[self clamp:self.card.frame];
    CGRect b=self.card.bounds;self.header.frame=CGRectMake(0,0,b.size.width,48);
    self.body.frame=CGRectMake(0,48,b.size.width,MAX(0,b.size.height-48));self.body.hidden=self.minimized;
    self.resizeHandle.frame=CGRectMake(b.size.width-30,b.size.height-30,30,30);self.resizeHandle.hidden=self.minimized||self.expanded;
}
- (void)drag:(UIPanGestureRecognizer*)g{
    if(g.state==UIGestureRecognizerStateBegan){self.gestureFrame=self.card.frame;self.expanded=NO;}
    CGPoint p=[g translationInView:self.view];CGRect r=self.gestureFrame;r.origin.x+=p.x;r.origin.y+=p.y;
    self.card.frame=[self clamp:r];[self.view setNeedsLayout];
}
- (void)resize:(UIPanGestureRecognizer*)g{
    if(g.state==UIGestureRecognizerStateBegan)self.gestureFrame=self.card.frame;
    CGPoint p=[g translationInView:self.view];CGRect r=self.gestureFrame;r.size.width+=p.x;r.size.height+=p.y;
    self.card.frame=[self clamp:r];[self.view setNeedsLayout];
}
- (void)toggleMin{
    if(!self.minimized){self.savedFrame=self.card.frame;self.minimized=YES;self.expanded=NO;
        CGRect r=self.card.frame;r.size.height=48;r.size.width=230;r.origin.y=CGRectGetMaxY(self.savedFrame)-48;
        self.card.frame=[self clamp:r];[self.view endEditing:YES];
        [self.minButton setImage:[UIImage systemImageNamed:@"plus"] forState:UIControlStateNormal];[self.baseWindow makeKeyWindow];}
    else{self.minimized=NO;self.card.frame=[self clamp:self.savedFrame];[self.minButton setImage:[UIImage systemImageNamed:@"minus"] forState:UIControlStateNormal];}
    [self.view setNeedsLayout];
}
- (void)toggleExpand{
    if(self.minimized){[self toggleMin];return;}
    if(!self.expanded){self.savedFrame=self.card.frame;self.expanded=YES;self.card.frame=[self usableBounds];}
    else{self.expanded=NO;self.card.frame=[self clamp:self.savedFrame];}
    [self.view setNeedsLayout];
}
- (void)closePanel{
    if(activeOverlay!=self)return;
    [self.view endEditing:YES];
    [self.content willMoveToParentViewController:nil];[self.content.view removeFromSuperview];[self.content removeFromParentViewController];
    self.overlayWindow.hidden=YES;self.overlayWindow.rootViewController=nil;[self.baseWindow makeKeyWindow];self.overlayWindow=nil;activeOverlay=nil;
}
@end

static BOOL Inside(UIViewController *v,UIViewController *ancestor){
    for(UIViewController *p=v;p;p=p.parentViewController)if(p==ancestor)return YES;
    return NO;
}
static void Present(UIViewController *self,SEL cmd,UIViewController *target,BOOL animated,void(^done)(void)){
    if(!Main()||!target||!self.viewIfLoaded.window||Inside(self,activeOverlay.content)){OrigPresent(self,cmd,target,animated,done);return;}
    BOOL match=ContainsGrok(target,0);
    if(!match&&PossibleHost(target)){[target loadViewIfNeeded];match=ContainsGrok(target,0);}
    if(!match||target.parentViewController||target.presentingViewController){OrigPresent(self,cmd,target,animated,done);return;}
    UIWindowScene *scene=self.view.window.windowScene;UIWindow *base=AppWindow(scene);
    if(!scene||!base||activeOverlay){OrigPresent(self,cmd,target,animated,done);return;}
    X25Overlay *p=[X25Overlay new];p.content=target;p.baseWindow=base;
    X25PanelWindow *w=[[X25PanelWindow alloc]initWithWindowScene:scene];w.backgroundColor=UIColor.clearColor;
    w.windowLevel=UIWindowLevelNormal+1;p.overlayWindow=w;activeOverlay=p;
    w.rootViewController=p;w.hidden=NO;[p loadViewIfNeeded];[p.view setNeedsLayout];[p.view layoutIfNeeded];
    // Keep the timeline's window key until a Grok text input requests focus.
    if(done)done();
    NSLog(@"[Xexperiment25] Floated native %@",ClassName(target));
}
static void Dismiss(UIViewController *self,SEL cmd,BOOL animated,void(^done)(void)){
    X25Overlay *p=activeOverlay;
    if(Main()&&p&&Inside(self,p.content)&&!self.presentedViewController){[p closePanel];if(done)done();return;}
    OrigDismiss(self,cmd,animated,done);
}
static BOOL (*OrigBecome)(UIResponder*,SEL);
static BOOL Become(UIResponder *self,SEL cmd){
    if(Main()&&activeOverlay&&[self isKindOfClass:UIView.class]&&((UIView*)self).window==activeOverlay.overlayWindow)
        [activeOverlay.overlayWindow makeKeyWindow];
    return OrigBecome(self,cmd);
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
static void Play(AVPlayer *p,SEL cmd){OrigPlay(p,cmd);dispatch_async(dispatch_get_main_queue(),^{Capture(p);});}
static void (*OrigRate)(AVPlayer*,SEL,float);
static void Rate(AVPlayer *p,SEL cmd,float rate){OrigRate(p,cmd,rate);if(rate>0)dispatch_async(dispatch_get_main_queue(),^{Capture(p);});}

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
static char HistoryButtonKey;
static void AddHistoryButton(Class c){
    if(!c)return;SEL s=@selector(viewDidAppear:);Method m=class_getInstanceMethod(c,s);if(!m)return;IMP original=method_getImplementation(m);
    class_addMethod(c,NSSelectorFromString(@"x25_showVideoHistory"),(IMP)ShowHistory,"v@:");
    IMP new=imp_implementationWithBlock(^(UIViewController *self,BOOL animated){
        ((void(*)(id,SEL,BOOL))original)(self,s,animated);
        if(objc_getAssociatedObject(self,&HistoryButtonKey))return;
        UIBarButtonItem *b=[[UIBarButtonItem alloc]initWithImage:[UIImage systemImageNamed:@"clock.arrow.circlepath"] style:UIBarButtonItemStylePlain target:self action:NSSelectorFromString(@"x25_showVideoHistory")];b.accessibilityLabel=@"Video Watch History";
        NSMutableArray *a=[self.navigationItem.rightBarButtonItems mutableCopy]?:[NSMutableArray array];[a addObject:b];self.navigationItem.rightBarButtonItems=a;objc_setAssociatedObject(self,&HistoryButtonKey,b,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });class_replaceMethod(c,s,new,method_getTypeEncoding(m));
}
static void Hook(Class c,SEL s,IMP new,IMP *old){
    Method m=class_getInstanceMethod(c,s);if(!m)return;*old=method_getImplementation(m);class_replaceMethod(c,s,new,method_getTypeEncoding(m));
}
__attribute__((constructor))static void Start25(void){
    dispatch_async(dispatch_get_main_queue(),^{
        // Install after build 24's main-queue setup. We chain the existing play/rate
        // hooks without changing their behavior, including the confirmed seek fix.
        dispatch_async(dispatch_get_main_queue(),^{
            Hook(UIViewController.class,@selector(presentViewController:animated:completion:),(IMP)Present,(IMP*)&OrigPresent);
            Hook(UIViewController.class,@selector(dismissViewControllerAnimated:completion:),(IMP)Dismiss,(IMP*)&OrigDismiss);
            Hook(UIResponder.class,@selector(becomeFirstResponder),(IMP)Become,(IMP*)&OrigBecome);
            Hook(AVPlayer.class,@selector(play),(IMP)Play,(IMP*)&OrigPlay);
            Hook(AVPlayer.class,@selector(setRate:),(IMP)Rate,(IMP*)&OrigRate);
            AddHistoryButton(NSClassFromString(@"ModernSettingsViewController"));
            NSLog(@"[Xexperiment25] Floating Grok and local watch history installed");
        });
    });
}
