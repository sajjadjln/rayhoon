use raw_window_handle::{HasWindowHandle, RawWindowHandle};
#[link(name = "user32")]
unsafe extern "system" {
    fn ShowWindow(window: isize, cmd: i32) -> i32;
    fn IsWindowVisible(window: isize) -> i32;
}
pub fn visible(window: &gpui::Window, show: bool) {
    let handle = HasWindowHandle::window_handle(window).unwrap();
    let RawWindowHandle::Win32(win) = handle.as_raw() else {
        panic!("expected HWND")
    };
    unsafe {
        ShowWindow(win.hwnd.get(), if show { 5 } else { 0 });
        assert_eq!(IsWindowVisible(win.hwnd.get()) != 0, show);
    }
}
