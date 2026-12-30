using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Diagnostics;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Rayhoon;

sealed partial class Panel : Window, IDisposable
{
    readonly bool testing;
    readonly Preferences prefs;
    readonly FileSearch search = new();
    Ranking ranking = null!;
    Item[] apps, rows = [];
    Item[]? deferred;
    Item? target;
    string previous = "";
    bool modal, setting, fileMode, scanning, aliasEditor, saveFailed, quitting;
    long lastScan;

    public Panel(bool test = false)
    {
        testing = test;
        prefs = test ? new() : Store.Read<Preferences>("preferences.json") ?? new();
        if (prefs.Pins == null || prefs.Recents == null || prefs.Aliases == null) prefs = new();
        apps = test ? [] : Store.Read<Item[]>("catalog.json")?
            .Where(item => item is { IsApp:true, Name:not null, Path:not null }).ToArray() ?? [];
        InitializeComponent();
        Theme();
        SetupPulse();
        Rebuild();
        if (test) Refresh();
    }

    bool darkThemeApplied;
    void Theme()
    {
        if (darkThemeApplied && !SystemParameters.HighContrast) return;
        darkThemeApplied = !SystemParameters.HighContrast;
        void Set(string key, string color, Brush contrast)
        {
            Resources[key] = SystemParameters.HighContrast ? contrast :
                new SolidColorBrush((Color)ColorConverter.ConvertFromString(color));
        }
        Set("Paper","#1B1E20", SystemColors.WindowBrush);
        Set("Ink","#F0F3F4", SystemColors.WindowTextBrush);
        Set("Muted","#ABB6B5", SystemColors.WindowTextBrush);
        Set("Line","#363E40", SystemColors.ActiveBorderBrush);
        Set("Wash","#293B36", SystemColors.ControlBrush);
        Set("Accent","#83E8C3", SystemColors.HotTrackBrush);
        Set("FolderColor","#549BFF", SystemColors.HotTrackBrush);
        Set("Fade","#202A28", SystemColors.ControlBrush);
        Resources["Selection"] = SystemParameters.HighContrast ? SystemColors.ControlBrush :
            new LinearGradientBrush(((SolidColorBrush)Resources["Wash"]).Color,
                ((SolidColorBrush)Resources["Fade"]).Color, 0);
    }

    void Scan()
    {
        if (scanning || testing) return;
        scanning = true;
        var thread = new Thread(() => {
            Item[]? found = null;
            try {
                found = Catalog.Discover();
                Store.Write("catalog.json", found);
            } catch (Exception) { /* Leave the last usable snapshot in place. */ }
            Dispatcher.BeginInvoke(() => {
                scanning = false;
                lastScan = Environment.TickCount64;
                if (found == null) { Footer.Text = "Could not refresh applications"; return; }
                if (IsVisible && (target != null || Query.Text.Length > 0 || Results.SelectedIndex > 0 || IsFiles))
                    deferred = found;
                else {
                    apps = found;
                    Rebuild();
                    if (IsVisible) Refresh();
                }
            });
        }) { IsBackground = true, Name = "Application discovery" };
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
    }
    void Save()
    {
        if (testing) return;
        try { Store.Write("preferences.json", prefs); saveFailed = false; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { saveFailed = true; }
    }
    void Rebuild()
    {
        var old = ranking;
        ranking = new(prefs.Order(apps), prefs.Aliases);
        old?.Dispose();
    }
    static string? FileTerm(string text)
    {
        if (text.Equals("/files", StringComparison.OrdinalIgnoreCase)) return "";
        return text.StartsWith("/files", StringComparison.OrdinalIgnoreCase) && text.Length > 6 && char.IsWhiteSpace(text[6])
            ? text[6..].Trim() : null;
    }
    bool IsFiles => target == null && (fileMode || FileTerm(Query.Text.Trim()) != null);
    Item? Selected => Results.SelectedItem as Item;
    void SetText(string text)
    {
        setting = true;
        Query.Text = text;
        Query.CaretIndex = text.Length;
        setting = false;
    }
    void Edited(object sender, TextChangedEventArgs e)
    {
        if (!setting && IsInitialized) Refresh();
    }
    void Refresh(string? keep = null)
    {
        string q = Query.Text.Trim();
        bool files = IsFiles;
        string heading = "Results", hint = "Search anything…", empty = "No results. Try a different name.";
        string status = "Rayhoon";
        Scope.Visibility = target == null ? Visibility.Visible : Visibility.Collapsed;
        Scope.Content = files ? "Apps   Ctrl+F" : "Files   Ctrl+F";
        Lens.Text = files ? "\uE8B7" : "\uE721";
        if (!files && target == null && search.Input != "") search.Clear();
        if (target is Item item)
        {
            heading = item.Name;
            if (aliasEditor)
            {
                hint = "Enter an alias…";
                empty = "Enter to save  ·  Clear to remove  ·  Esc to cancel";
                rows = [];
            }
            else
            {
                hint = "Search actions…";
                string pin = prefs.Pins.Contains(item.Path) ? "Unpin" : "Pin";
                var actions = new List<string>();
                if (item.Kind == Kind.Focus)
                    actions.AddRange([deadline == null ? "Start focus" : "End focus", pin, "Edit alias"]);
                else
                {
                    actions.Add("Open");
                    actions.Add(item.Kind == Kind.Packaged ? "Show applications folder" : "Show in Explorer");
                    if (item.IsApp) actions.AddRange([pin, "Edit alias"]);
                    actions.Add(item.Kind == Kind.Packaged ? "Copy launch ID" : "Copy path");
                    if (item.IsApp && !item.Path.EndsWith(@"\explorer.exe", StringComparison.OrdinalIgnoreCase))
                        actions.Add("Uninstall via Settings…");
                }
                rows = actions.Where(a => a.Contains(q, StringComparison.CurrentCultureIgnoreCase))
                    .Select(a => new Item(a, a, Kind.Action)).ToArray();
            }
        }
        else if (files)
        {
            string term = fileMode ? q : FileTerm(q)!;
            _ = search.Update(term, () => {
                if (IsVisible && IsFiles) Refresh(search.Hold ? Selected?.Path : null);
            });
            rows = search.Current.Rows;
            heading = "Files and folders" + (search.Busy ? "   ·   Searching…" :
                search.Current.Limited ? "   ·   Top matches" : "");
            hint = "Search files and folders…";
            status = search.Current.Fallback ? "Limited search   ·   Windows Search unavailable"
                : rows.Length > 0 ? "Ctrl+Enter  Show in Explorer     Ctrl+Alt+C  Copy path" : "Windows Search";
            empty = search.Error ?? (term == "" ? "Type a file or folder name, or an extension like .pdf"
                : search.Busy ? "Searching files…" : search.Current.Fallback
                    ? "No matches in the local folders checked." : "No matches in indexed folders.");
        }
        else if (q.Length == 0)
        {
            rows = ranking.Items;
            heading = rows.Any(x => prefs.Pins.Contains(x.Path)) ? "Pinned and suggested" : "Suggestions";
            if (scanning && apps.Length == 0) status = "Finding applications…";
        }
        else
        {
            rows = ranking.Search(q);
            bool alias = rows.Length > 0 && prefs.Aliases.TryGetValue(rows[0].Path, out var value) &&
                string.Equals(value, q, StringComparison.OrdinalIgnoreCase);
            if (!alias && Catalog.Calculate(q) is Item answer) rows = [answer];
            else if (!alias && q.ToLowerInvariant() is "focus" or "timer" or "pomodoro")
                rows = [Item.Focus, .. rows.Where(x => x.Kind != Kind.Focus).Take(31)];
        }
        Hint.Text = Query.Text.Length == 0 ? hint : "";
        AutomationProperties.SetName(Query, hint);
        Heading.Text = heading;
        Footer.Text = saveFailed ? "Could not save preferences" : status;
        Empty.Text = empty;
        Empty.Visibility = rows.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
        Actions.Content = target == null ? "Actions   Tab" : "Back   Esc";
        Actions.Visibility = target == null && (rows.Length == 0 || rows[0].Kind == Kind.Answer)
            ? Visibility.Collapsed : Visibility.Visible;
        // Keep realized containers and icons when typing leaves the results unchanged.
        if (Results.ItemsSource is Item[] current && current.AsSpan().SequenceEqual(rows))
            rows = current;
        else Results.ItemsSource = rows;
        Select(keep == null ? 0 : Math.Max(0, Array.FindIndex(rows, x => x.Path == keep)));
    }
    void Select(int index)
    {
        if (rows.Length == 0) return;
        Results.SelectedIndex = (index + rows.Length) % rows.Length;
        Results.ScrollIntoView(Results.SelectedItem);
    }
    void KeyPressed(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.ImeProcessed || e.IsRepeat && e.Key is Key.Enter or Key.Tab) return;
        bool ctrl = Keyboard.Modifiers.HasFlag(ModifierKeys.Control);
        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        switch (key)
        {
            case Key.Down: case Key.Up:
                search.Hold = true;
                Select(Results.SelectedIndex + (e.Key == Key.Down ? 1 : -1));
                break;
            case Key.Tab: SwitchActions(sender, e); break;
            case Key.Escape:
                if (target != null) SwitchActions(sender, e);
                else if (IsFiles) SwitchScope(sender, e);
                else Dismiss();
                break;
            case Key.F when Keyboard.Modifiers == ModifierKeys.Control && target == null:
                SwitchScope(sender, e); break;
            case Key.Enter when ctrl && IsFiles: if (Selected != null) Act(Selected, "Show in Explorer"); break;
            case Key.C when IsFiles && Keyboard.Modifiers == (ModifierKeys.Control | ModifierKeys.Alt):
                if (Selected != null) Act(Selected, "Copy path"); break;
            case Key.Enter: Execute(); break;
            default: return;
        }
        e.Handled = true;
    }
    Item? Hit(MouseEventArgs e) => ItemsControl.ContainerFromElement(Results, e.OriginalSource as DependencyObject)
        is ListBoxItem { DataContext: Item item } ? item : null;
    void Hover(object sender, MouseEventArgs e)
    {
        if (Hit(e) is Item item && item != Selected) { search.Hold = true; Results.SelectedItem = item; }
    }
    void Choose(object sender, MouseButtonEventArgs e)
    {
        if (Hit(e) is not Item item) return;
        e.Handled = true;
        Results.SelectedItem = item;
        Execute();
    }
    void SwitchScope(object sender, RoutedEventArgs e)
    {
        if (target != null) return;
        bool leave = IsFiles;
        if (leave && !fileMode) SetText(FileTerm(Query.Text.Trim()) ?? "");
        fileMode = !leave;
        Refresh();
        Query.Focus();
    }
    void SwitchActions(object sender, RoutedEventArgs e)
    {
        string? keep = null;
        if (aliasEditor) { aliasEditor = false; SetText(""); }
        else if (target != null) { keep = target.Path; target = null; SetText(previous); previous = ""; }
        else if (Selected is Item item && item.Kind != Kind.Answer)
        {
            search.Hold = true;
            previous = Query.Text;
            target = item;
            SetText("");
        }
        else return;
        Refresh(keep);
        Query.Focus();
    }
    void Execute()
    {
        if (aliasEditor && target != null)
        {
            if (!prefs.Alias(target, Query.Text.Trim()))
            {
                Empty.Text = "Use a unique alias up to 48 characters.";
                return;
            }
            Save(); Rebuild(); aliasEditor = false;
            SwitchActions(this, new());
        }
        else if (Selected is Item item) Act(target ?? item, target != null ? item.Name : "Open");
    }

    void Act(Item item, string verb)
    {
        switch (verb)
        {
            case "Pin": case "Unpin":
                prefs.Pins.Remove(item.Path);
                if (verb == "Pin") prefs.Pins.Insert(0, item.Path);
                Save(); Rebuild(); SwitchActions(this, new()); return;
            case "Edit alias":
                aliasEditor = true;
                SetText(prefs.Aliases.GetValueOrDefault(item.Path,"")); Refresh(); Query.Focus(); Query.SelectAll(); return;
        }
        if (item.Kind == Kind.Focus)
        {
            if (target != null) SwitchActions(this, new());
            ToggleFocus(this, new());
            return;
        }
        if (item.Kind == Kind.Answer)
        {
            SetText(item.Name); Refresh(); Query.Focus(); Query.SelectAll(); return;
        }
        if (testing) { TestDispatch = (item.Path, verb); return; }
        try {
            switch (verb)
            {
                case "Copy path": case "Copy launch ID": Clipboard.SetText(item.Path); break;
                case "Show in Explorer": Explorer("/select,", item.Path); break;
                case "Show applications folder": Explorer("shell:AppsFolder"); break;
                case "Uninstall via Settings…":
                    modal = true;
                    var choice = MessageBox.Show(this, $"Open Installed apps to uninstall {item.Name}?\n\nSelect the app and confirm removal in Windows Settings.",
                        "Rayhoon", MessageBoxButton.OKCancel, MessageBoxImage.Question, MessageBoxResult.Cancel);
                    modal = false;
                    if (choice != MessageBoxResult.OK) { Query.Focus(); return; }
                    Process.Start(new ProcessStartInfo("ms-settings:appsfeatures") { UseShellExecute = true })?.Dispose();
                    lastScan = 0;
                    break;
                case "Open":
                    if (item.Kind == Kind.Packaged) Explorer(item.Path);
                    else
                    {
                        if (!Path.IsPathFullyQualified(item.Path)) throw new IOException("Invalid item path.");
                        Process.Start(new ProcessStartInfo(item.Path) { UseShellExecute = true })?.Dispose();
                    }
                    if (item.IsApp) { prefs.Record(item); Save(); Rebuild(); }
                    break;
            }
            Dismiss();
        } catch (Exception ex) when (ex is Win32Exception or IOException or UnauthorizedAccessException or ExternalException or InvalidOperationException)
        {
            modal = false;
            Footer.Text = "Action failed. Check the path and permissions.";
            lastScan = 0;
        }
    }
    static void Explorer(params string[] args)
    {
        var start = new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"));
        foreach (var arg in args) start.ArgumentList.Add(arg);
        Process.Start(start)?.Dispose();
    }
    void LostActivation(object? sender, EventArgs e) { if (!modal && !testing && IsVisible) Dismiss(); }
    void Dismiss()
    {
        if (modal) return;
        pulse.Stop();
        iconLifetime.Cancel();
        Hide();
        search.Clear();
        target = null; fileMode = aliasEditor = false;
        previous = "";
        Meters.Visibility = Visibility.Collapsed;
        SetText("");
        Results.ItemsSource = null;
        rows = [];
    }
    protected override void OnClosing(CancelEventArgs e)
    {
        if (!quitting && !testing)
        {
            e.Cancel = true;
            Dismiss();
        }
        base.OnClosing(e);
    }
}
