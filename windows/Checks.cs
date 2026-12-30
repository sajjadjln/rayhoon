using System.Diagnostics;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace Rayhoon;

static class Checks
{
    internal static void Require(bool ok, string description)
    {
        if (!ok) throw new InvalidOperationException(description);
    }
    public static int Run(string directory)
    {
        Directory.CreateDirectory(directory);
        using var report = new StreamWriter(Path.Combine(directory, "checks.txt")) { AutoFlush = true };
        try
        {
            using var panel = new Panel(true);
            if (Environment.GetEnvironmentVariable("GITHUB_ACTIONS") == "true") panel.Start();
            else panel.Show();
            panel.Check(directory, report);
            panel.Hide();
            report.WriteLine("PASS");
            return 0;
        }
        catch (Exception ex) { report.WriteLine(ex); return 1; }
    }

    internal static void Time(TextWriter output, string label, int repetitions, Action<int> run)
    {
        for (int i = 0; i < 10; i++) run(i);
        var times = new double[repetitions];
        for (int i = 0; i < repetitions; i++)
        {
            long start = Stopwatch.GetTimestamp();
            run(i);
            times[i] = Stopwatch.GetElapsedTime(start).TotalMilliseconds;
        }
        Array.Sort(times);
        output.WriteLine($"{label}  n={repetitions}  median={times[repetitions/2]:F4} ms  p95={times[repetitions*95/100-1]:F4} ms");
    }
}

sealed partial class Panel
{
    (string Path, string Verb)? TestDispatch;
    internal void Check(string output, TextWriter report)
    {
        void Assert(bool ok, string detail) => Checks.Require(ok, detail);
        void Type(string text) { SetText(text); Refresh(); }
        void Tab() => SwitchActions(this, new());
        void Capture(string name)
        {
            UpdateLayout();
            var view = (FrameworkElement)Content;
            var bitmap = new RenderTargetBitmap((int)Math.Ceiling(view.ActualWidth), (int)Math.Ceiling(view.ActualHeight),
                96, 96, PixelFormats.Pbgra32);
            bitmap.Render(view);
            var encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(bitmap));
            using var stream = File.Create(Path.Combine(output, name + ".png"));
            encoder.Save(stream);
            // Check the inner curve at a shallow angle, before any footer text.
            var pixel = new byte[4];
            foreach (int x in new[] { 0, bitmap.PixelWidth - 1 })
            foreach (int y in new[] { 0, bitmap.PixelHeight - 1 })
            {
                int alpha = 0;
                for (int i = 0; i <= 23; i++)
                {
                    bitmap.CopyPixels(new Int32Rect(Math.Abs(x - i), Math.Abs(y - Math.Min(i, 2)), 1, 1), pixel, 4, 0);
                    Assert(pixel[3] + 1 >= alpha && (i != 0 || pixel[3] == 0), $"corner {x},{y} step {i}: {alpha} to {pixel[3]}");
                    alpha = pixel[3];
                }
                Assert(alpha >= 254, "opaque panel interior");
            }

        }
        apps = new[] { "Calendar", "Calculator", "Visual Studio Code", "Terminal", "Photos", "Settings" }
            .Select(name => new Item(name, name + ".lnk")).ToArray();
        Rebuild();
        Type("calnedar");
        Assert(Selected?.Name == "Calendar", "shared typo recovery");
        Execute();
        Assert(TestDispatch == ("Calendar.lnk","Open"), "app dispatch");
        Tab(); Type("pin"); Execute();
        Assert(prefs.Pins.SequenceEqual(["Calendar.lnk"]), "pin");
        Tab(); Type("alias"); Execute(); Type("schedule"); Execute();
        Type("schedule"); Assert(Selected?.Name == "Calendar", "alias");
        Assert(!prefs.Alias(apps[2], "SCHEDULE"), "duplicate alias");
        Type("vsc"); Assert(Selected?.Name == "Visual Studio Code", "initials");
        Type("128 * 4"); Execute(); Assert(Query.Text == "512" && Catalog.Calculate("9/0") == null, "calculator");
        Type("timer"); Execute(); Assert(deadline != null, "focus");
        Type(""); Select(3); var chosen = Selected; Tab(); Tab(); Assert(Selected == chosen, "selection restore");
        cpu = .22; CpuText.Text = "22%";
        ToggleMeters(this, new());
        foreach (var value in new[] { .12,.23,.17,.12,.09,.16,.22,.11,.08,.14,.12,.13,.23,.32,.27,.15,.13,.12,.19,.28,.22 }) history.Enqueue(value);
        PaintGraph(); Capture("apps");
        ToggleFocus(this, new()); ToggleMeters(this, new());
        Assert(deadline == null, "focus stopped");
        Assert(FileTerm("/files Project") == "Project" && FileTerm("/filesave") == null, "scope");
        Assert(FileQuery.Parse("Folder/test") == null, "invalid path");
        var sql = FileQuery.Parse("a'b_%[")!.Sql([@"C:\User's Files"]);
        Assert(sql.Contains("a''b[_][%][[]") && sql.Contains("User''s Files"), "query escapes");
        using var sandbox = new Fixtures();
        var root = sandbox.Path;
        Directory.CreateDirectory(Path.Combine(root,"Design system"));
        foreach (var file in new[] { "Design notes.pdf", "Design archive.zip", "Design review.pptx",
            "Product design.png", "Design Café.txt", "Design.xlsx" })
            File.WriteAllText(Path.Combine(root, file), "");
        var query = FileQuery.Parse("design")!;
        // Verify child exclusions even when a test root itself is in the
        // per-user temporary directory under AppData.
        foreach (var hidden in new[] { ".private", "AppData" })
        {
            Directory.CreateDirectory(Path.Combine(root, hidden));
            File.WriteAllText(Path.Combine(root, hidden, "Design hidden.txt"), "");
        }
        var local = FileSearch.Local(query, [root], null, CancellationToken.None);
        report.WriteLine($"Fallback fixtures: {local.Rows.Length} names, {local.Rows.Count(x => x.Kind == Kind.Folder)} folders");
        Assert(local.Rows.Length == 7 && local.Rows.Any(x => x.Kind == Kind.Folder)
            && !local.Rows.Any(x => x.Name.Contains("hidden")), "local fallback");
        Assert(FileQuery.Parse("cafe DESIGN")!.Rank(local).Rows.Single().Name == "Design Café.txt", "accent and multiword");
        Assert(FileQuery.Parse("design notes")!.Rank(local).Rows.First().Name == "Design notes.pdf", "stem match");
        Assert(FileQuery.Parse(".pdf")!.Rank(local).Rows.Length == 1, "extension");
        var demo = query.Rank(local).Rows.Select(x => x with { Detail = @"Documents\Studio" }).ToArray();
        fileMode = true;
        Type("");
        SetText("design");
        Hint.Text = "";
        Results.ItemsSource = rows = demo;
        Empty.Visibility = Visibility.Collapsed;
        Actions.Visibility = Visibility.Visible;
        Footer.Text = "Ctrl+Enter  Show in Explorer     Ctrl+Alt+C  Copy path";
        Select(0); Capture("files");
        Execute(); Assert(TestDispatch == (demo[0].Path, "Open"), "open file");
        Tab(); Assert(rows.Length == 3 && !rows.Any(x => x.Name.Contains("Uninstall")), "file actions");
        Type("copy"); Execute(); Assert(TestDispatch == (demo[0].Path, "Copy path"), "copy file");
        Type("show"); Execute(); Assert(TestDispatch == (demo[0].Path, "Show in Explorer"), "reveal file");
        target = null;
        Type("design"); Type("design review"); Type("invalid/path");
        Assert(rows.Length == 0 && search.Error != null, "discard stale results");
        Type("design"); Dismiss();
        Assert(search.Input == "" && !search.Busy && !pulse.IsEnabled && rows.Length == 0, "dismiss clears state");
        if (Environment.GetEnvironmentVariable("GITHUB_ACTIONS") == "true")
        {
            Assert(hot == new Preferences().Shortcut && tray?.Visible == true, "default global shortcut and tray");
            Toggle();
            Assert(IsVisible && pulse.IsEnabled && Query.Text == "", "reopen");
            Dismiss();
            var oldContext = SynchronizationContext.Current;
            SynchronizationContext.SetSynchronizationContext(new DispatcherSynchronizationContext(Dispatcher));
            try
            {
                var frame = new DispatcherFrame();
                async Task Probe()
                {
                    try
                    {
                        var abandoned = search.Update("discarded-1234", () => { });
                        await search.Update("RayhoonChecks-826390", () => { });
                        await abandoned;
                        Assert(search.Error == null && !search.Busy && search.Input == "RayhoonChecks-826390",
                            "file provider and cancellation");
                        report.WriteLine(search.Current.Fallback ? "Provider: limited filesystem fallback" : "Provider: Windows Search");
                        search.Clear();
                    }
                    finally { frame.Continue = false; }
                }
                var probe = Probe();
                Dispatcher.PushFrame(frame);
                probe.GetAwaiter().GetResult();
            }
            finally { SynchronizationContext.SetSynchronizationContext(oldContext); }
        }
        report.WriteLine("PASS panel, app ranking, actions, aliases, timer, file matching, privacy and fallback");

        var synthetic = Enumerable.Range(0,10000).Select(i => new Item("Studio tool " + i, "app" + i)).ToArray();
        using var index = new Ranking(synthetic, new());
        string[] queries = ["s", "stu", "tool 42", "studio 123", "studo", "qzzzzz", "studio tool 9999"];
        Assert(index.Search("studio tool 9999").First().Path == "app9999", "10k catalog");
        Checks.Time(report, "App ranking (10,000 items)", 500, i => index.Search(queries[i%queries.Length]));
        var candidates = new FilePage(Enumerable.Range(0,256)
            .Select(i => new Item("Design " + i + ".pdf", "file" + i, Kind.File)).ToArray(), true);
        Assert(query.Rank(candidates).Rows.Length == 32, "top 32 cap");
        var mixed = query.Rank(new FilePage([.. candidates.Rows, new Item("design", "exact"),
            new Item("design.pdf", "stem"), new Item("other", "skip")], false));
        Assert(mixed.Limited && mixed.Rows[0].Path == "exact" && mixed.Rows[1].Path == "stem"
            && mixed.Rows.Skip(2).SequenceEqual(candidates.Rows.Take(30)), "stable tier order and cutoff");
        Checks.Time(report, "File ranking (256 candidates)", 500, _ => query.Rank(candidates));
        Checks.Time(report, "File fallback (7 fixtures)", 100, _ => FileSearch.Local(query, [root], null, CancellationToken.None));
        Assert(Catalog.Discover().Any(x => x.Name == "File Explorer"), "shell discovery");
        report.WriteLine("PASS Windows shell discovery");
    }

    // Keep file fixtures outside the hidden .build tree and isolated per run.
    sealed class Fixtures : IDisposable
    {
        readonly DirectoryInfo root = Directory.CreateTempSubdirectory("RayhoonChecks-");
        public string Path => root.FullName;
        public void Dispose() => root.Delete(true);
    }
}
