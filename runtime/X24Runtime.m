// Xexperiment build 24 runtime. No login, signing, or account hooks.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>

static void Log(NSString *s) { NSLog(@"[Xexperiment 24] %@", s); }
static BOOL IsBoolType(char c) { return c=='B'||c=='c'; }
static BOOL Returns(Method m, char c) {
    if (!m) return NO;
    char *t=method_copyReturnType(m); BOOL ok=t && (c=='B'?IsBoolType(t[0]):t[0]==c); free(t); return ok;
}
static BOOL Argument(Method m, unsigned i, char c) {
    if (!m || method_getNumberOfArguments(m)<=i) return NO;
    char *t=method_copyArgumentType(m,i); BOOL ok=t && (c=='B'?IsBoolType(t[0]):t[0]==c); free(t); return ok;
}
static BOOL Install(Class c, SEL s, IMP replacement, IMP *old) {
    if (!c) return NO;
    Method m=class_getInstanceMethod(c,s);
    if (!m) return NO;
    IMP before=method_getImplementation(m);
    if (before==replacement) return NO;
    *old=before;
    // Don't replace inherited methods on a superclass.
    class_replaceMethod(c,s,replacement,method_getTypeEncoding(m));
    return YES;
}
static NSNumber *Override(NSString *key) {
    if (![key isKindOfClass:NSString.class]) return nil;
    if ([key isEqualToString:@"grok_ios_analyze_tray_morph_enabled"] ||
        [key isEqualToString:@"ios_jetfuel_grok_force_tray_enabled"] ||
        [key isEqualToString:@"ios_super_awesome_video_cache_activity_history_enabled"]) return @YES;
    // Communities must be available in the editor, but not in the default selection.
    if ([key isEqualToString:@"c9s_tab_visibility"]) return @2;
    if ([key isEqualToString:@"ios_tab_bar_default_show_communities"] ||
        [key isEqualToString:@"ios_tav_autoplay_background_audio_suppression_enabled"]) return @NO;
    return nil;
}
static void InstallSwitch(Class c, SEL s, char kind) {
    Method m=class_getInstanceMethod(c,s);
    if (!Returns(m,kind) || method_getNumberOfArguments(m)!=3 || !Argument(m,2,'@')) return;
    IMP old=method_getImplementation(m);
    IMP new;
    if (kind=='B') new=imp_implementationWithBlock(^BOOL(id self, NSString *key) {
        NSNumber *v=Override(key); return v ? v.boolValue : ((BOOL(*)(id,SEL,id))old)(self,s,key);
    });
    else if (kind=='q') new=imp_implementationWithBlock(^NSInteger(id self, NSString *key) {
        NSNumber *v=Override(key); return v ? v.integerValue : ((NSInteger(*)(id,SEL,id))old)(self,s,key);
    });
    else new=imp_implementationWithBlock(^id(id self, NSString *key) {
        return Override(key) ?: ((id(*)(id,SEL,id))old)(self,s,key);
    });
    class_replaceMethod(c,s,new,method_getTypeEncoding(m));
}
static BOOL ReadBool(id object, SEL s, BOOL *value) {
    if (!object) return NO;
    Method m=class_getInstanceMethod(object_getClass(object),s);
    if (!Returns(m,'B') || method_getNumberOfArguments(m)!=2) return NO;
    *value=((BOOL(*)(id,SEL))objc_msgSend)(object,s); return YES;
}
static BOOL Muted(id p) {
    BOOL b=NO; return (ReadBool(p,@selector(isMuted),&b)||ReadBool(p,@selector(muted),&b)) && b;
}
// Only the current muted TAV video is allowed to request mixing. The existing
// audio categories for microphone, calls, Spaces and other media remain untouched.
static __weak id mutedOwner;
static NSObject *audioLock;
static void SetMutedOwner(id p) {
    @synchronized(audioLock) { mutedOwner=p; }
}
static void ClearOwner(id p) {
    @synchronized(audioLock) { if (mutedOwner==p) mutedOwner=nil; }
}
static BOOL MixingWanted(void) {
    @synchronized(audioLock) { return mutedOwner!=nil; }
}
static AVAudioSessionCategoryOptions MixOptions(NSString *cat, AVAudioSessionCategoryOptions options) {
    if (MixingWanted() && [cat isEqualToString:AVAudioSessionCategoryPlayback])
        return (options | AVAudioSessionCategoryOptionMixWithOthers) &
          ~(AVAudioSessionCategoryOptionDuckOthers|AVAudioSessionCategoryOptionInterruptSpokenAudioAndMixWithOthers);
    return options;
}
static BOOL (*oldCategoryOptions)(AVAudioSession*,SEL,NSString*,AVAudioSessionCategoryOptions,NSError**);
static BOOL NewCategoryOptions(AVAudioSession *self,SEL cmd,NSString *cat,AVAudioSessionCategoryOptions options,NSError **error) {
    return oldCategoryOptions(self,cmd,cat,MixOptions(cat,options),error);
}
static BOOL (*oldCategoryMode)(AVAudioSession*,SEL,NSString*,NSString*,AVAudioSessionCategoryOptions,NSError**);
static BOOL NewCategoryMode(AVAudioSession *self,SEL cmd,NSString *cat,NSString *mode,AVAudioSessionCategoryOptions options,NSError **error) {
    return oldCategoryMode(self,cmd,cat,mode,MixOptions(cat,options),error);
}
static void ApplyMixIfPlayback(void) {
    AVAudioSession *session=AVAudioSession.sharedInstance;
    if ([session.category isEqualToString:AVAudioSessionCategoryPlayback]) {
        AVAudioSessionCategoryOptions next=MixOptions(session.category,session.categoryOptions);
        if (next!=session.categoryOptions) {
            NSError *err=nil;
            if (![session setCategory:session.category withOptions:next error:&err]) Log(@"Muted playback mixing request failed");
        }
    }
}
static void HookTAVPlay(Class c, SEL s) {
    Method m=class_getInstanceMethod(c,s);
    if (!Returns(m,'v')||method_getNumberOfArguments(m)!=2) return;
    IMP old=method_getImplementation(m);
    IMP new=imp_implementationWithBlock(^(id self) {
        if (Muted(self)) { SetMutedOwner(self); ApplyMixIfPlayback(); }
        else ClearOwner(self);
        ((void(*)(id,SEL))old)(self,s);
    });
    class_replaceMethod(c,s,new,method_getTypeEncoding(m));
}
static void HookTAVPause(Class c) {
    SEL s=@selector(pause); Method m=class_getInstanceMethod(c,s);
    if (!Returns(m,'v')||method_getNumberOfArguments(m)!=2) return;
    IMP old=method_getImplementation(m);
    IMP new=imp_implementationWithBlock(^(id self) {
        ClearOwner(self); ((void(*)(id,SEL))old)(self,s);
    });
    class_replaceMethod(c,s,new,method_getTypeEncoding(m));
}
static void HookTAVMute(Class c) {
    SEL s=@selector(setMuted:); Method m=class_getInstanceMethod(c,s);
    if (!Returns(m,'v')||method_getNumberOfArguments(m)!=3||!Argument(m,2,'B')) return;
    IMP old=method_getImplementation(m);
    IMP new=imp_implementationWithBlock(^(id self,BOOL muted) {
        if (!muted) ClearOwner(self);
        ((void(*)(id,SEL,BOOL))old)(self,s,muted);
    });
    class_replaceMethod(c,s,new,method_getTypeEncoding(m));
}
// Preserve playing state across a successful seek only if no later pause, item
// replacement, new seek or background transition superseded the request.
// Off-screen autoplay policy stays native.
static char kPauseSerial,kSeekSerial;
static NSUInteger Serial(id p,const void *k) { return [objc_getAssociatedObject(p,k) unsignedIntegerValue]; }
static NSUInteger Bump(id p,const void *k) {
    @synchronized(p) { NSUInteger n=Serial(p,k)+1; objc_setAssociatedObject(p,k,@(n),OBJC_ASSOCIATION_RETAIN_NONATOMIC); return n; }
}
static void (*oldAVPause)(AVPlayer*,SEL);
static void AVPause(AVPlayer *p,SEL s) { Bump(p,&kPauseSerial); oldAVPause(p,s); }
static void (*oldAVSeek)(AVPlayer*,SEL,CMTime,CMTime,CMTime,void(^)(BOOL));
static void AVSeek(AVPlayer *p,SEL s,CMTime t,CMTime before,CMTime after,void(^completion)(BOOL)) {
    float rate=p.rate;
    AVPlayerItem *item=p.currentItem;
    NSUInteger pause=Serial(p,&kPauseSerial), seek=Bump(p,&kSeekSerial);
    __weak AVPlayer *weak=p;
    oldAVSeek(p,s,t,before,after,^(BOOL finished){
        if (completion) completion(finished);
        if (!finished || rate<=0 || !item) return;
        dispatch_async(dispatch_get_main_queue(),^{
            AVPlayer *player=weak;
            if (!player || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive ||
                player.currentItem!=item || Serial(player,&kPauseSerial)!=pause ||
                Serial(player,&kSeekSerial)!=seek || player.rate!=0 ||
                player.timeControlStatus!=AVPlayerTimeControlStatusPaused) return;
            [player playImmediatelyAtRate:rate];
        });
    });
}
// Local scrobble prototype: records genuine playback deltas, not seek jumps,
// in a bounded private list keyed by a sanitized asset fingerprint. No network
// requests or post-content extraction. A future UI can map this to post IDs.
#import <CommonCrypto/CommonDigest.h>
static char kObserver;
@interface X24WatchState:NSObject
@property(nonatomic,weak) AVPlayer *player;
@property(nonatomic,weak) AVPlayerItem *item;
@property(nonatomic,copy) NSString *assetID;
@property(nonatomic,strong) id token;
@property(nonatomic) double lastPosition,lastWall,watched,maxPosition;
@end
@implementation X24WatchState
- (void)dealloc {
    AVPlayer *p=_player;
    if (p && _token) [p removeTimeObserver:_token];
}
@end
static NSString *AssetID(AVPlayerItem *item) {
    AVAsset *asset=item.asset;
    if (![asset isKindOfClass:AVURLAsset.class]) return nil;
    NSURL *u=((AVURLAsset*)asset).URL;
    if (!u.host.length || !u.path.length) return nil;
    NSData *d=[[NSString stringWithFormat:@"%@%@",u.host.lowercaseString,u.path] dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(d.bytes,(CC_LONG)d.length,hash);
    NSMutableString *s=[NSMutableString string];
    for (NSUInteger i=0;i<sizeof(hash);i++) [s appendFormat:@"%02x",hash[i]];
    return s;
}
static void Persist(X24WatchState *state,double duration) {
    if (!state.assetID || state.watched<2) return;
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    NSMutableDictionary *all=[[d dictionaryForKey:@"Xexperiment24WatchHistory"] mutableCopy]?:[NSMutableDictionary dictionary];
    NSDictionary *prev=all[state.assetID];
    all[state.assetID]=@{@"watchedSeconds":@([prev[@"watchedSeconds"] doubleValue]+state.watched),
       @"maxPosition":@(MAX([prev[@"maxPosition"] doubleValue],state.maxPosition)),
       @"duration":@(isfinite(duration)&&duration>0?duration:0),@"lastWatched":@([NSDate.date timeIntervalSince1970])};
    state.watched=0;
    if (all.count>1000) {
        NSArray *keys=[all keysSortedByValueUsingComparator:^NSComparisonResult(id a,id b){return [a[@"lastWatched"] compare:b[@"lastWatched"]];}];
        for (NSUInteger i=0;i<keys.count-1000;i++) [all removeObjectForKey:keys[i]];
    }
    [d setObject:all forKey:@"Xexperiment24WatchHistory"];
}
static void AttachWatch(AVPlayer *p) {
    if (!p || objc_getAssociatedObject(p,&kObserver)) return;
    X24WatchState *state=[X24WatchState new]; state.player=p;
    __weak X24WatchState *weak=state;
    state.token=[p addPeriodicTimeObserverForInterval:CMTimeMake(1,1) queue:dispatch_get_main_queue() usingBlock:^(CMTime t){
        X24WatchState *s=weak; AVPlayer *player=s.player;
        if (!s || !player) return;
        AVPlayerItem *item=player.currentItem;
        double position=CMTimeGetSeconds(t),wall=NSProcessInfo.processInfo.systemUptime;
        if (item!=s.item) {
            Persist(s,0); s.item=item; s.assetID=AssetID(item);
            s.lastPosition=position; s.lastWall=wall; s.maxPosition=0; s.watched=0; return;
        }
        double delta=position-s.lastPosition,elapsed=wall-s.lastWall;
        if (s.assetID && UIApplication.sharedApplication.applicationState==UIApplicationStateActive &&
            player.timeControlStatus==AVPlayerTimeControlStatusPlaying && player.rate>0 &&
            isfinite(delta) && delta>0 && elapsed>0 && elapsed<=3 &&
            delta<=elapsed*MAX(1.0,player.rate)+0.35) {
            s.watched+=elapsed; s.maxPosition=MAX(s.maxPosition,position);
            if(s.watched>=5) Persist(s,CMTimeGetSeconds(item.duration));
        }
        s.lastPosition=position;s.lastWall=wall;
    }];
    objc_setAssociatedObject(p,&kObserver,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void (*oldAVPlay)(AVPlayer*,SEL);
static void AVPlay(AVPlayer *p,SEL s) { oldAVPlay(p,s); dispatch_async(dispatch_get_main_queue(),^{AttachWatch(p);}); }
static void (*oldAVRate)(AVPlayer*,SEL,float);
static void AVRate(AVPlayer *p,SEL s,float r) {
    oldAVRate(p,s,r);
    if(r>0) dispatch_async(dispatch_get_main_queue(),^{AttachWatch(p);});
}
static void InstallAll(void) {
    audioLock=[NSObject new];
    for (NSString *name in @[@"TFSFeatureSwitches",@"TFSInstrumentedFeatureSwitches"]) {
        Class c=NSClassFromString(name);
        for (NSString *s in @[@"boolForKey:",@"unsafePeekBoolForKey:"]) InstallSwitch(c,NSSelectorFromString(s),'B');
        for (NSString *s in @[@"integerForKey:",@"unsafePeekIntegerForKey:"]) InstallSwitch(c,NSSelectorFromString(s),'q');
        for (NSString *s in @[@"numberForKey:",@"rawValueForKey:"]) InstallSwitch(c,NSSelectorFromString(s),'@');
    }
    // Route the existing settings action to the existing local drag/reorder editor,
    // rather than relying on a server-gated Swift native editor.
    Class util=NSClassFromString(@"CustomTabBarUtility");
    Method editor=class_getClassMethod(util,@selector(usesNativeEditor));
    if (Returns(editor,'B')&&method_getNumberOfArguments(editor)==2)
        method_setImplementation(editor,imp_implementationWithBlock(^BOOL(id cls){return NO;}));
    Class tav=NSClassFromString(@"TAVPlayer");
    HookTAVPlay(tav,@selector(play));HookTAVPlay(tav,NSSelectorFromString(@"playOrReplay"));
    HookTAVPause(tav);HookTAVMute(tav);
    Install(AVAudioSession.class,@selector(setCategory:withOptions:error:),(IMP)NewCategoryOptions,(IMP*)&oldCategoryOptions);
    Install(AVAudioSession.class,@selector(setCategory:mode:options:error:),(IMP)NewCategoryMode,(IMP*)&oldCategoryMode);
    Install(AVPlayer.class,@selector(pause),(IMP)AVPause,(IMP*)&oldAVPause);
    Install(AVPlayer.class,@selector(seekToTime:toleranceBefore:toleranceAfter:completionHandler:),(IMP)AVSeek,(IMP*)&oldAVSeek);
    Install(AVPlayer.class,@selector(play),(IMP)AVPlay,(IMP*)&oldAVPlay);
    Install(AVPlayer.class,@selector(setRate:),(IMP)AVRate,(IMP*)&oldAVRate);
    Log(@"Native UI and playback hooks installed; on-device validation required");
}
__attribute__((constructor)) static void Start(void) {
    dispatch_async(dispatch_get_main_queue(),^{InstallAll();});
}
