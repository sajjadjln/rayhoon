using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace Rayhoon;

sealed partial class Panel
{
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out ulong idle, out ulong kernel, out ulong user);
    [StructLayout(LayoutKind.Sequential)] struct MemoryStatus
    {
        public uint Size, Load;
        public ulong Total, Available, Page, AvailablePage, Virtual, AvailableVirtual, Extended;
    }
    [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MemoryStatus status);
    readonly DispatcherTimer pulse = new() { Interval = TimeSpan.FromSeconds(1) };
    DateTime? deadline;
    ulong previousTotal, previousIdle;
    double cpu;
    readonly Queue<double> history = new();
    readonly List<(TextBlock Text, ProgressBar Bar)> meters = [];

    void SetupPulse()
    {
        pulse.Tick += (_, _) => Sample();
        for (int i = 0; i < 3; i++)
        {
            var stack = new StackPanel { Margin = new Thickness(8,0,8,2) };
            var title = new TextBlock { FontSize = 12, Margin = new Thickness(0,0,0,5) };
            var bar = new ProgressBar { Height = 4, BorderThickness = new Thickness(0), Maximum = 1 };
            bar.SetResourceReference(ForegroundProperty,"Accent");
            bar.SetResourceReference(BackgroundProperty,"Line");
            stack.Children.Add(title);
            stack.Children.Add(bar);
            Meters.Children.Add(stack);
            meters.Add((title,bar));
        }
    }
    void BeginPulse()
    {
        previousTotal = 0;
        Sample();
        pulse.Start();
    }
    void ToggleFocus(object sender, RoutedEventArgs e)
    {
        deadline = deadline == null ? DateTime.UtcNow.AddMinutes(25) : null;
        Clock();
        Refresh();
        Query.Focus();
    }
    void Clock()
    {
        if (deadline is DateTime end)
        {
            var seconds = (int)Math.Ceiling((end - DateTime.UtcNow).TotalSeconds);
            if (seconds <= 0) { deadline = null; Refresh(); }
            else Remaining.Text = $"Deep work     {seconds/60:00}:{seconds%60:00}";
        }
        TimerBar.Visibility = deadline == null ? Visibility.Collapsed : Visibility.Visible;
    }
    void ToggleMeters(object sender, RoutedEventArgs e)
    {
        Meters.Visibility = Meters.Visibility == Visibility.Visible ? Visibility.Collapsed : Visibility.Visible;
        if (Meters.Visibility == Visibility.Visible) UpdateMeters();
        Query.Focus();
    }
    void Sample()
    {
        Clock();
        if (GetSystemTimes(out var idle, out var kernel, out var user))
        {
            var total = kernel + user;
            if (previousTotal > 0 && total > previousTotal && idle >= previousIdle)
            {
                cpu = Math.Clamp(1 - (double)(idle - previousIdle)/(total - previousTotal), 0, 1);
                CpuText.Text = $"{cpu:P0}".Replace(" ", "");
                if (history.Count == 21) history.Dequeue();
                history.Enqueue(cpu);
                PaintGraph();
            }
            previousTotal = total;
            previousIdle = idle;
        }
        if (Meters.Visibility == Visibility.Visible) UpdateMeters();
    }
    void PaintGraph()
    {
        var line = new PointCollection();
        double x = (21 - history.Count) * 4;
        if (history.Count > 0) line.Add(new(0, 29 - 25 * Math.Sqrt(history.Peek())));
        foreach (double value in history) { line.Add(new(x, 29 - 25 * Math.Sqrt(value))); x += 4; }
        Chart.Points = line;
        Area.Points = new PointCollection(line) { new(80,32), new(0,32) };
    }
    void UpdateMeters()
    {
        void Set(int i, string text, double amount)
        {
            meters[i].Text.Text = text;
            meters[i].Bar.Value = Math.Clamp(amount, 0, 1);
        }
        Set(0, "CPU   " + CpuText.Text, cpu);
        var memory = new MemoryStatus { Size = (uint)Marshal.SizeOf<MemoryStatus>() };
        if (GlobalMemoryStatusEx(ref memory))
            Set(1, $"Memory   {(memory.Total-memory.Available)/1073741824d:F1} / {memory.Total/1073741824d:F0} GB", memory.Load/100d);
        var power = System.Windows.Forms.SystemInformation.PowerStatus;
        var charge = power.BatteryLifePercent;
        bool absent = power.BatteryChargeStatus.HasFlag(System.Windows.Forms.BatteryChargeStatus.NoSystemBattery);
        Set(2, absent || charge is < 0 or > 1 ? "Battery   —" : $"Battery   {charge:P0}", absent ? 0 : charge);
    }

    readonly Dictionary<string,BitmapSource> icons = new();
    readonly SemaphoreSlim iconSlots = new(2);
    CancellationTokenSource iconLifetime = new();
    void LoadIcon(object sender, RoutedEventArgs e) => ShowIcon((Image)sender);
    void ReplaceIcon(object sender, DependencyPropertyChangedEventArgs e)
    {
        if (sender is Image image && image.IsLoaded) ShowIcon(image);
    }
    async void ShowIcon(Image image)
    {
        image.Source = null;
        if (image.Parent is not Grid grid) return;
        var glyph = (TextBlock)grid.Children[0];
        glyph.Visibility = Visibility.Visible;
        if (image.DataContext is not Item { Kind: Kind.App } item || testing) return;
        if (!icons.TryGetValue(item.Path, out var bitmap))
        {
            var token = iconLifetime.Token;
            try {
                await iconSlots.WaitAsync(token);
                try {
                    if (!ReferenceEquals(image.DataContext, item) || !image.IsLoaded) return;
                    bitmap = await Task.Run(() => {
                        using var icon = System.Drawing.Icon.ExtractAssociatedIcon(item.Path);
                        if (icon == null) return null;
                        var source = Imaging.CreateBitmapSourceFromHIcon(icon.Handle, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions());
                        source.Freeze();
                        return source;
                    }, token);
                } finally { iconSlots.Release(); }
                if (bitmap == null || token.IsCancellationRequested) return;
                if (icons.Count >= 48) icons.Remove(icons.Keys.First());
                icons[item.Path] = bitmap;
            } catch (Exception) { return; } // Keep the type glyph for missing shortcuts.
        }
        if (ReferenceEquals(image.DataContext, item)) { image.Source = bitmap; glyph.Visibility = Visibility.Hidden; }
    }
}
