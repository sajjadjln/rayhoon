using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using Forms = System.Windows.Forms;

namespace Rayhoon;

static class Program
{
    [STAThread]
    public static int Main(string[] args)
    {
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        if (args is ["--self-test", var directory]) return Checks.Run(directory);
        const string signal = @"Local\Rayhoon.Show.v1";
        using var wake = new EventWaitHandle(false, EventResetMode.AutoReset, signal, out bool first);
        if (!first) { wake.Set(); return 0; }
        var panel = new Panel();
        var wait = ThreadPool.RegisterWaitForSingleObject(wake, (_, _) =>
            app.Dispatcher.BeginInvoke(() => panel.Present()), null, Timeout.Infinite, false);
        app.MainWindow = panel;
        panel.Start();
        try { return app.Run(); }
        finally { wait.Unregister(null); panel.Dispose(); }
    }
}

sealed partial class Panel
{
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hwnd, int id, uint modifiers, uint key);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hwnd, int id);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int w, int h, uint flags);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd, int key, ref int value, int size);

    static readonly (string Name, uint Mods, uint Key)[] Keys = [
        ("Ctrl + Alt + Shift + Y", 7, 'Y'), ("Alt + Space", 1, 32), ("Ctrl + Space", 2, 32),
        ("Ctrl + Alt + Space", 3, 32), ("Ctrl + Shift + Space", 6, 32)
    ];
    IntPtr hwnd;
    int hot = -1;
    Forms.NotifyIcon? tray;
    readonly Forms.ContextMenuStrip menu = new();
    readonly List<Forms.ToolStripMenuItem> shortcuts = [];
    readonly System.Drawing.Icon? icon = System.Drawing.Icon.ExtractAssociatedIcon(Environment.ProcessPath!);

    public void Start()
    {
        hwnd = new WindowInteropHelper(this).EnsureHandle();
        HwndSource.FromHwnd(hwnd).AddHook(HandleMessage);
        int rounded = 2;
        DwmSetWindowAttribute(hwnd, 33, ref rounded, sizeof(int));
        tray = new Forms.NotifyIcon { Text = "Rayhoon", Icon = icon ?? System.Drawing.SystemIcons.Application,
            ContextMenuStrip = menu, Visible = true };
        tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) Toggle(); };
        menu.Items.Add("Open Rayhoon", null, (_, _) => Present());
        menu.Items.Add("Search files…", null, (_, _) => Present(true));
        var submenu = new Forms.ToolStripMenuItem("Shortcut");
        for (int i = 0; i < Keys.Length; ++i)
        {
            int index = i;
            var option = new Forms.ToolStripMenuItem(Keys[i].Name, null, (_, _) => Bind(index));
            shortcuts.Add(option);
            submenu.DropDownItems.Add(option);
        }
        menu.Items.Add(submenu);
        menu.Items.Add("Refresh applications", null, (_, _) => Scan());
        menu.Items.Add("Clear recent applications", null, (_, _) => {
            prefs.Recents.Clear(); Save(); Rebuild(); Refresh();
        });
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("Quit Rayhoon", null, (_, _) => {
            quitting = true;
            Application.Current.Shutdown();
        });
        Bind(Math.Clamp(prefs.Shortcut, 0, Keys.Length - 1));
        Present();
    }
    void Bind(int index)
    {
        if (index == hot) return;
        var binding = Keys[index];
        if (!RegisterHotKey(hwnd, index + 1, binding.Mods | 0x4000, binding.Key))
        {
            tray?.ShowBalloonTip(3500, "Shortcut unavailable", "Choose another shortcut in the tray menu.", Forms.ToolTipIcon.Warning);
            return;
        }
        if (hot >= 0) UnregisterHotKey(hwnd, hot + 1);
        hot = index;
        for (int i = 0; i < shortcuts.Count; i++) shortcuts[i].Checked = i == hot;
        if (prefs.Shortcut != hot) { prefs.Shortcut = hot; Save(); }
    }
    IntPtr HandleMessage(IntPtr window, int message, IntPtr w, IntPtr l, ref bool handled)
    {
        if (message == 0x0312 && (int)w == hot + 1) { handled = true; Toggle(); }
        if (message == 0x0219 || (message == 0x0218 && (int)w == 18)) lastScan = 0;
        return IntPtr.Zero;
    }
    void Toggle() { if (IsVisible) Dismiss(); else Present(); }
    public void Present(bool files = false)
    {
        if (modal) return;
        if (iconLifetime.IsCancellationRequested) { iconLifetime.Dispose(); iconLifetime = new(); }
        if (deferred != null) { apps = deferred; deferred = null; Rebuild(); }
        if (files) { fileMode = true; target = null; aliasEditor = false; SetText(""); }
        Theme();
        Refresh();
        var area = Forms.Screen.FromPoint(Forms.Cursor.Position).WorkingArea;
        // Move the hidden HWND first to adopt the destination monitor DPI.
        SetWindowPos(hwnd, IntPtr.Zero, area.Left, area.Top, 0, 0, 0x15);
        var scale = GetDpiForWindow(hwnd) / 96.0;
        Width = Math.Min(622, area.Width / scale - 12);
        MaxHeight = area.Height / scale;
        Results.MaxHeight = Math.Clamp(MaxHeight - 260, 48, 288);
        int x = area.Left + (area.Width - (int)(Width * scale)) / 2;
        int y = area.Top + Math.Max(0, area.Height / 2 - (int)(263 * scale));
        SetWindowPos(hwnd, IntPtr.Zero, x, y, 0, 0, 0x15);
        Show();
        SetForegroundWindow(hwnd);
        Activate();
        Query.Focus();
        BeginPulse();
        if (lastScan == 0 || Environment.TickCount64 - lastScan > 120000) Scan();
    }
    public void Dispose()
    {
        if (hot >= 0) UnregisterHotKey(hwnd, hot + 1);
        tray?.Dispose(); menu.Dispose(); icon?.Dispose();
        search.Dispose(); ranking.Dispose();
        pulse.Stop(); iconLifetime.Cancel();
    }
}
