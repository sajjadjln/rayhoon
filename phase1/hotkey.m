#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
static OSStatus toggle(EventHandlerCallRef handler,EventRef event,void *ctx){
 if(NSApp.hidden){ [NSApp unhide:nil]; [NSApp activateIgnoringOtherApps:YES]; }
 else [NSApp hide:nil];
 return noErr;
}
int install_key(void){
 EventTypeSpec type={kEventClassKeyboard,kEventHotKeyPressed};
 EventHotKeyRef key;
 InstallEventHandler(GetApplicationEventTarget(),toggle,1,&type,NULL,NULL);
 return RegisterEventHotKey(16,controlKey|optionKey|cmdKey,(EventHotKeyID){12345,16},GetApplicationEventTarget(),0,&key);
}
void restore_panel(void){
 [NSApp unhide:nil];
 [NSApp activateIgnoringOtherApps:YES];
 for(NSWindow *w in NSApp.windows) if(w.canBecomeKeyWindow){[w makeKeyAndOrderFront:nil];break;}
}
#include <libproc.h>
#include <mach/mach_time.h>
void measure(int phase){
 struct rusage_info_v4 r={0};
 mach_timebase_info_data_t tb;
 mach_timebase_info(&tb);
 if(proc_pid_rusage(getpid(),RUSAGE_INFO_V4,(rusage_info_t*)&r))abort();
 double ns=1e-9*tb.numer/tb.denom;
 fprintf(stderr,"%d,%.6f,%.6f,%llu,%llu,%llu,%llu\n",phase,mach_absolute_time()*ns,(r.ri_user_time+r.ri_system_time)*ns,r.ri_interrupt_wkups,r.ri_pkg_idle_wkups,r.ri_phys_footprint,r.ri_resident_size);
}
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <stdatomic.h>
static _Atomic int request=0,finished=0;
static double began,submitted,shown;
void mark_start(void){ began=CACurrentMediaTime(); }
void mark_scene(int n){atomic_store(&request,n);if(getenv("RAY_LOG"))fprintf(stderr,"render %d %.3f\n",n,1000*(CACurrentMediaTime()-began));}
int completed(void){return atomic_load(&finished);}
double latency(int stage){return 1000*((stage==0?submitted:shown)-began);}
void tag_drawable(void *d){
 int n=atomic_load(&request);
 if(!n || n<=atomic_load(&finished))return;
 double queued=CACurrentMediaTime(); if(getenv("RAY_LOG"))fprintf(stderr,"queue %d %.3f\n",n,1000*(queued-began));
 [(id<MTLDrawable>)d addPresentedHandler:^(id<MTLDrawable> drawable){
   if(getenv("RAY_LOG"))fprintf(stderr,"present %d %.3f\n",n,drawable.presentedTime); @synchronized([NSApplication class]){if(drawable.presentedTime>0 && n>atomic_load(&finished)){
     submitted=queued;shown=drawable.presentedTime;atomic_store(&finished,n);}
   }
 }];
}
void hide_panel(void *v){
 NSWindow *w=[(NSView *)v window]; [w orderOut:nil];assert(!w.visible);
}
void show_panel(void *v){
 NSWindow *w=[(NSView *)v window];[NSApp activateIgnoringOtherApps:YES];[w makeKeyAndOrderFront:nil];assert(w.visible);
}
double elapsed_start(void){
 const char *s=getenv("RAY_START");
 return s?(shown-strtod(s,NULL))*1000:0;
}

void invalidate_view(void *v){
 NSView *view=(NSView *)v;
 [view setNeedsDisplay:YES];
 [view.layer setNeedsDisplay];
 if(getenv("RAY_LOG"))fprintf(stderr,"visible=%d active=%d occlusion=%lu\n",view.window.visible,view.window.keyWindow,(unsigned long)view.window.occlusionState);
}
static void inspect_tree(id element,int depth){
 if(!element || depth>10)return;
 if([element respondsToSelector:@selector(accessibilityRole)]){
  NSString *role=[element accessibilityRole];
  if(role)printf("%d,%s\n",depth,[role UTF8String]);
 }
 if([element respondsToSelector:@selector(accessibilityChildren)]){
  for(id child in [element accessibilityChildren])inspect_tree(child,depth+1);
 }
}
void inspect_accessibility(void *v){
 printf("depth,role\n");inspect_tree([(NSView *)v window],0);
}
