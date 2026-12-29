import Foundation
// Mock bundles contain metadata only. Never open or launch an app.
let fm=FileManager.default
let dir=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at:dir,withIntermediateDirectories:false)
defer { try? fm.removeItem(at:dir) }
let startID=10000
for i in 0..<1000 {
 let folder=dir.appendingPathComponent("Test \(i).app/Contents")
 try fm.createDirectory(at:folder,withIntermediateDirectories:true)
 let plist=["CFBundleIdentifier":"org.fixture.\(startID+i)","CFBundleName":"Example \(i)","CFBundlePackageType":"APPL"]
 try PropertyListSerialization.data(fromPropertyList:plist,format:.binary,options:0).write(to:folder.appendingPathComponent("Info.plist"))
}
print("sample,ms99,msAll,unique")
for run in 1...100 {
 let t=DispatchTime.now().uptimeNanoseconds
 func ms()->Double{Double(DispatchTime.now().uptimeNanoseconds-t)/1e6}
 var ids=Set<String>()
 var partial=0.0
 for url in try fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) where url.pathExtension=="app" {
  let data=try Data(contentsOf:url.appendingPathComponent("Contents/Info.plist"))
  let plist=try PropertyListSerialization.propertyList(from:data,format:nil) as! [String:String]
  guard let id=plist["CFBundleIdentifier"],let name=plist["CFBundleName"],!name.isEmpty else{continue}
  ids.insert(id)
  if ids.count==990 {partial=ms()}
 }
 precondition(ids.count==1000)
 print("\(run),\(partial),\(ms()),\(ids.count)")
}
