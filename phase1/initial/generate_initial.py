# Adapt the pinned Apache-2.0 input example, preserving its IME implementation.
import os,pathlib
root=next((pathlib.Path(os.environ['CARGO_HOME'])/'registry/src').glob('*/gpui-0.2.2'))
s=(root/'examples/input.rs').read_text()
init=s[s.index('        let window = cx'):s.index('        let view = window')]
keys=s[s.index('        cx.bind_keys'):s.index('        let window = cx')]
prefix=s[:s.index('struct InputExample')]
prefix=prefix.replace('.text_size(px(24.))','.text_size(px(17.))')
pathlib.Path('panel.rs').write_text("""// Modified from GPUI 0.2.2 examples/input.rs, Copyright 2022-2025 Zed Industries, Inc.
// Apache-2.0. Replaced demo, controls, typography and launch loop for Rayhoon.
#![allow(dead_code,unused_imports)]
"""+prefix+"""
struct InputExample{ text_input:Entity<TextInput>,recent_keystrokes:Vec<Keystroke>,focus_handle:FocusHandle }
impl Render for InputExample{
fn render(&mut self,_:&mut Window,_:&mut Context<Self>)->impl IntoElement{
 div().bg(white()).size_full().flex().flex_col().text_size(px(17.)).child(div().h(px(48.)).child(self.text_input.clone())).children(["Calendar","Calculator","Camera","Mail","Maps","Notes","Terminal"].into_iter().map(|name|div().pl(px(12.)).h(px(40.)).text_color(if name=="Camera"{rgb(0x008080)}else{rgb(0x111111)}).child(name)))
}}
fn open(cx:&mut App)->gpui::WindowHandle<InputExample>{
let bounds=Bounds::centered(None,size(px(620.),px(328.)),cx);
"""+init.replace('WindowOptions {','WindowOptions { titlebar:None,')+"""
 window.update(cx,|v,w,cx|{w.focus(&v.text_input.focus_handle(cx));cx.activate(true);}).unwrap();
 window
}
#[cfg(target_os="macos")]
unsafe extern "C"{fn install_key()->i32;}
fn main(){
Application::new().run(|cx:&mut App|{
"""+keys+"""
 cx.on_action(|_: &Quit,cx|cx.quit());
 cx.bind_keys([KeyBinding::new("cmd-q",Quit,None)]);
 #[cfg(target_os="macos")]
 unsafe{assert_eq!(install_key(),0)}
 let mut handle=open(cx);
 if std::env::args().any(|a|a=="manual"){return}
 println!("session,mode,ms,focus");
 cx.spawn(async move |cx|{
 for s in 1..=3{
 for i in 0..20{
 for rebuild in if (i+s)%2==0{[true,false]}else{[false,true]}{
 cx.background_executor().timer(std::time::Duration::from_millis(60)).await;
 handle.update(cx,|_,w,cx|{cx.hide();if rebuild{w.remove_window()}}).unwrap();
 cx.background_executor().timer(std::time::Duration::from_millis(60)).await;
 let start=std::time::Instant::now();
 if rebuild {handle=cx.update(open).unwrap();}
 handle.update(cx,|v,w,cx|{
 cx.activate(true);w.activate_window();
 let f=v.text_input.focus_handle(cx);w.focus(&f);cx.notify();
 w.on_next_frame(move|w,_|println!("{},{},{:.5},{}",s,if rebuild{"rebuild"}else{"retain"},start.elapsed().as_secs_f64()*1000.,w.is_window_active()&&f.is_focused(w)));
 }).unwrap();
 }
 }
 }
 cx.background_executor().timer(std::time::Duration::from_millis(200)).await;
 cx.update(|cx|cx.quit()).unwrap();
 }).detach();
});
}
""")
pathlib.Path('LICENSE-GPUI').write_bytes((root/'LICENSE-APACHE').read_bytes())
