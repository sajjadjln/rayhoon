import Cocoa
import Carbon
struct Settings: Codable, Equatable {
 var dark = false, size = 17, rows = 7, width = 620, key = 16
}
let app = NSApplication.shared
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
let file = dir.appendingPathComponent("settings.json")
defer { try? FileManager.default.removeItem(at:dir) }
var current = Settings(), hot:EventHotKeyRef?
func acquire(_ key:Int) throws -> EventHotKeyRef {
 var ref:EventHotKeyRef?
 let rc = RegisterEventHotKey(UInt32(key),UInt32(controlKey|optionKey|cmdKey),EventHotKeyID(signature:12345,id:UInt32(key)),GetApplicationEventTarget(),0,&ref)
 guard rc == noErr, let r = ref else { throw NSError(domain:"binding",code:Int(rc)) }
 return r
}
class Panel:NSPanel {
 override var canBecomeKey:Bool {true}
 let field = NSTextField()
 let labels = ["Calendar","Calculator","Camera","Mail","Maps","Notes","Terminal"].map{NSTextField(labelWithString:$0)}
 var selected = 2
 init(_ c:Settings){
 super.init(contentRect:.zero,styleMask:[.borderless],backing:.buffered,defer:false)
 isReleasedWhenClosed=false
 hidesOnDeactivate=false
 field.placeholderString="Type here..."
 contentView!.addSubview(field)
 for l in labels {contentView!.addSubview(l)}
 apply(c)
 center()
 }
 func apply(_ c:Settings){
 appearance=NSAppearance(named:c.dark ? .darkAqua:.aqua)
 let w=CGFloat(c.width)
 setContentSize(NSSize(width:w,height:CGFloat(48+40*c.rows)))
 field.frame=NSRect(x:8,y:CGFloat(c.rows*40+5),width:w-16,height:38)
 field.font = .systemFont(ofSize:CGFloat(c.size))
 for (i,l) in labels.enumerated(){
 l.isHidden=i>=c.rows
 l.frame=NSRect(x:12,y:CGFloat((c.rows-i-1)*40),width:w-24,height:35)
 l.font=field.font
 l.textColor=i==selected ? .systemTeal:.labelColor
 }
 }
 func showNow(){
 makeKeyAndOrderFront(nil)
 makeFirstResponder(field)
 display()
 }
}
var panel:Panel?
func toggle(){
 if let p=panel,p.isVisible {p.orderOut(nil)}
 else {app.activate(ignoringOtherApps:true);panel?.showNow()}
}
InstallEventHandler(GetApplicationEventTarget(),{_,_,_ in toggle();return noErr},1,[EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))],nil,nil)
func commit(_ data:Data,to dest:URL?) throws {
 let c=try JSONDecoder().decode(Settings.self,from:data)
 guard (14...26).contains(c.size),(3...7).contains(c.rows),(420...720).contains(c.width),[16,17,18].contains(c.key) else {throw CocoaError(.fileReadCorruptFile)}
 let candidate = c.key == current.key ? nil : try acquire(c.key)
 do {if let target=dest{try data.write(to:target,options:.atomic)}} catch {if let r=candidate{UnregisterEventHotKey(r)};throw error}
 if let r=candidate {UnregisterEventHotKey(hot);hot=r}
 current=c;panel!.apply(c)
}
app.setActivationPolicy(.accessory)
app.finishLaunching()
if !CommandLine.arguments.contains("input"){hot=try acquire(current.key)}
panel=Panel(current)
if CommandLine.arguments.contains("input"){
 let p=panel!
 p.field.setAccessibilityLabel("Search commands")
 app.activate(ignoringOtherApps:true)
 p.showNow()
 func dispatch(_ delay:TimeInterval){
  let until=Date(timeIntervalSinceNow:delay)
  while Date()<until,let event=app.nextEvent(matching:.any,until:until,inMode:.default,dequeue:true){app.sendEvent(event)}
  app.updateWindows()
 }
 dispatch(0.15)
 let tv=p.field.currentEditor() as! NSTextView
 var missed=0,compositions=0,focusMiss=0
 for n in 0..<10000 {
  autoreleasepool{
   tv.selectAll(nil)
   let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:p.windowNumber,context:nil,characters:"a",charactersIgnoringModifiers:"a",isARepeat:false,keyCode:0)!
   app.sendEvent(event)
   if tv.string != "a" {missed+=1}
   tv.setMarkedText("とう",selectedRange:NSRange(location:2,length:0),replacementRange:NSRange(location:NSNotFound,length:0))
   tv.setMarkedText("東京",selectedRange:NSRange(location:2,length:0),replacementRange:NSRange(location:NSNotFound,length:0))
   let wasMarked=tv.hasMarkedText()
   tv.insertText("東京",replacementRange:NSRange(location:NSNotFound,length:0))
   if !wasMarked || tv.hasMarkedText() || tv.string != "a東京" {compositions+=1}
   if !p.isKeyWindow || p.field.currentEditor() == nil {focusMiss+=1}
   if n%100==0 {dispatch(0.001)}
  }
 }
 print("syntheticEvents,wrongKey,wrongComposition,unfocused,axField,axRows")
 print("10000,\(missed),\(compositions),\(focusMiss),\(p.field.accessibilityRole() == .textField),\(p.labels.filter{$0.accessibilityRole() == .staticText}.count)")
}else if CommandLine.arguments.contains("manual"){

 toggle();app.run()
}else{
 print("session,mode,ms,focus")
 func start()->UInt64 {DispatchTime.now().uptimeNanoseconds}
 func record(_ s:Int,_ mode:String,_ t:UInt64){
 let elapsed=Double(start()-t)/1e6
 let p=panel!
 print("\(s),\(mode),\(elapsed),\(p.isKeyWindow && p.field.currentEditor() != nil)")
 }
 func pump(){
 let until=Date(timeIntervalSinceNow:0.01)
 while Date()<until,let event=app.nextEvent(matching:.any,until:until,inMode:.default,dequeue:true){app.sendEvent(event)}
 app.updateWindows()
 }
 func awaitFocus(){
 let limit=start()+100_000_000
 while !panel!.isKeyWindow && start()<limit {pump()}
 }
 app.activate(ignoringOtherApps:true)
 panel!.showNow();pump();awaitFocus()
 let changed=DispatchSemaphore(value:0)
 let fd=open(dir.path,O_EVTONLY)
 let source=DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:.write,queue:.global())
 source.setEventHandler { changed.signal() }
 source.resume()
 defer {source.cancel();close(fd)}
 for s in 1...3 {
 for i in 0..<20 {
 for rebuild in (i+s)%2==0 ? [true,false]:[false,true] {
 panel!.orderOut(nil);pump()
 let t=start()
 if rebuild {panel=Panel(current)}
 panel!.showNow();awaitFocus()
 record(s,rebuild ? "rebuild":"retain",t)
 pump()
 }
 }
 let p=panel!
 p.field.stringValue=""
 p.showNow()
 for i in 0..<50 {
 let editor=p.field.currentEditor()!
 editor.selectedRange=NSRange(location:i,length:0)
 (editor as! NSTextView).insertText("a",replacementRange:editor.selectedRange)
 var c=Settings(); c.dark=i%2==0; c.size=16+i%4; c.rows=5+i%3; c.width=c.dark ? 600:620; c.key=c.dark ? 17:16
 let data=try JSONEncoder().encode(c)
 while changed.wait(timeout:.now()) == .success {}
 try fileWrite(data)
 let t=start()
 precondition(changed.wait(timeout:.now()+1) == .success)
 Thread.sleep(forTimeInterval:0.020)
 try commit(Data(contentsOf:file),to:nil)
 p.display()
 record(s,"reload",t)
 pump()
 precondition(p.selected==2 && p.field.stringValue==String(repeating:"a",count:i+1))
 let old=hot
 p.apply(Settings()); p.apply(current)
 precondition(p.selected==2 && p.field.stringValue.count==i+1)
 var bad=c;bad.key=c.key==17 ? 16:17
 let change=try JSONEncoder().encode(bad)
 for (bytes,dest) in [(Data("{".utf8),file),(change,dir)]{
 do{try commit(bytes,to:dest);fatalError()}catch{}
 }
 let held=try acquire(bad.key)
 do{try commit(change,to:file);fatalError()}catch{}
 UnregisterEventHotKey(held)
 precondition(current==c && hot==old)
 }
 }
}
func fileWrite(_ data:Data)throws{try data.write(to:file,options:.atomic)}
