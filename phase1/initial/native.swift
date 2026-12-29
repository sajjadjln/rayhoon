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
 do {try data.write(to:dest ?? file,options:.atomic)} catch {if let r=candidate{UnregisterEventHotKey(r)};throw error}
 if let r=candidate {UnregisterEventHotKey(hot);hot=r}
 current=c;panel!.apply(c)
}
app.setActivationPolicy(.accessory)
app.finishLaunching()
hot=try acquire(current.key)
panel=Panel(current)
if CommandLine.arguments.contains("manual"){
 toggle();app.run()
}else{
 print("session,mode,ms,focus")
 func start()->UInt64 {DispatchTime.now().uptimeNanoseconds}
 func record(_ s:Int,_ mode:String,_ t:UInt64){
 let elapsed=Double(start()-t)/1e6
 let p=panel!
 print("\(s),\(mode),\(elapsed),\(p.isKeyWindow && p.field.currentEditor() != nil)")
 }
 func pump(){RunLoop.main.run(until:Date(timeIntervalSinceNow:0.01))}
 app.activate(ignoringOtherApps:true)
 panel!.showNow();pump()
 for s in 1...3 {
 for i in 0..<20 {
 for rebuild in (i+s)%2==0 ? [true,false]:[false,true] {
 panel!.orderOut(nil);pump()
 let t=start()
 if rebuild {panel=Panel(current)}
 panel!.showNow()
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
 let t=start()
 try fileWrite(data)
 try commit(Data(contentsOf:file),to:nil)
 p.display()
 record(s,"reload",t)
 pump()
 precondition(p.selected==2 && p.field.stringValue==String(repeating:"a",count:i+1))
 let old=hot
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
