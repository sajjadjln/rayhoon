global using System;
global using System.Collections.Generic;
global using System.IO;
global using System.Linq;
global using System.Threading;
global using System.Threading.Tasks;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.Win32.SafeHandles;

namespace Rayhoon;

enum Kind { App, Packaged, File, Folder, Focus, Answer, Action }
sealed record Item(string Name, string Path, Kind Kind = Kind.App, string Detail = "")
{
    public static readonly Item Focus = new("Deep work", "rayhoon.focus", Kind.Focus);
    public bool IsFile => Kind is Kind.File or Kind.Folder;
    public bool IsApp => Kind is Kind.App or Kind.Packaged;
    public string Glyph => Kind switch {
        Kind.Focus => "\uE708", Kind.Answer => "\uE8EF", Kind.Folder => "\uE8D5",
        Kind.Action => "\uE72A", Kind.File => System.IO.Path.GetExtension(Path).ToLowerInvariant() switch {
            ".jpg" or ".jpeg" or ".png" or ".gif" or ".webp" => "\uEB9F",
            ".mp3" or ".flac" or ".wav" => "\uE8D6",
            ".mp4" or ".mov" or ".mkv" => "\uE714",
            _ => "\uE8A5"
        }, _ => "\uECAA"
    };
}

// The same UTF-8 ABI and bounded top-32 ranking as the macOS launcher.
sealed class Ranking : SafeHandleZeroOrMinusOneIsInvalid
{
    const string Library = "rayhoon_core";
    [DllImport(Library)] static extern IntPtr ray_new();
    [DllImport(Library)] static extern void ray_add(Ranking index,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string name, [MarshalAs(UnmanagedType.LPUTF8Str)] string alias);
    [DllImport(Library)] static extern nuint ray_search(Ranking index,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string query, [Out] nuint[] ids);
    [DllImport(Library)] static extern void ray_free(IntPtr index);
    readonly nuint[] ids = new nuint[32];
    public readonly Item[] Items;
    public Ranking(Item[] items, Dictionary<string,string> aliases) : base(true)
    {
        SetHandle(ray_new());
        Items = items;
        foreach (var item in items) ray_add(this, item.Name, aliases.GetValueOrDefault(item.Path, ""));
    }
    public Item[] Search(string text)
    {
        int n = (int)ray_search(this, text, ids);
        var results = new Item[n];
        for (int i = 0; i < n; i++) results[i] = Items[(int)ids[i]];
        return results;
    }
    protected override bool ReleaseHandle() { ray_free(handle); return true; }
}

sealed class Preferences
{
    public int Shortcut { get; set; } = 1;
    public List<string> Pins { get; set; } = [];
    public List<string> Recents { get; set; } = [];
    public Dictionary<string,string> Aliases { get; set; } = [];
    public void Record(Item item)
    {
        if (!item.IsApp) return;
        Recents.Remove(item.Path);
        Recents.Insert(0, item.Path);
        if (Recents.Count > 12) Recents.RemoveRange(12, Recents.Count - 12);
    }
    public bool Alias(Item item, string value)
    {
        static string Fold(string s) => s.Normalize().ToLowerInvariant().Replace('ي','ی').Replace('ك','ک');
        if (value.Length > 48 || Aliases.Any(a => a.Key != item.Path && Fold(a.Value) == Fold(value)))
            return false;
        if (value == "") Aliases.Remove(item.Path);
        else Aliases[item.Path] = value;
        return true;
    }
    public Item[] Order(Item[] apps)
    {
        var entries = apps.Append(Item.Focus).DistinctBy(x => x.Path).ToDictionary(x => x.Path);
        var result = new List<Item>(entries.Count);
        foreach (var key in Pins.Concat(Recents).Append(Item.Focus.Path))
            if (entries.Remove(key, out var item)) result.Add(item);
        result.AddRange(entries.Values);
        return result.Select(item => Aliases.TryGetValue(item.Path, out string? alias)
            ? item with { Detail = alias } : item).ToArray();
    }
}

static class Store
{
    public static readonly string Root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Rayhoon");
    public static T? Read<T>(string name) where T : class
    {
        try { return JsonSerializer.Deserialize<T>(File.ReadAllBytes(Path.Combine(Root, name))); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { return null; }
    }
    public static void Write<T>(string name, T value)
    {
        Directory.CreateDirectory(Root);
        var path = Path.Combine(Root, name);
        File.WriteAllBytes(path + ".tmp", JsonSerializer.SerializeToUtf8Bytes(value));
        File.Move(path + ".tmp", path, true);
    }
}

static class Catalog
{
    public static Item[] Discover()
    {
        var items = new List<Item>();
        var options = new EnumerationOptions {
            IgnoreInaccessible = true, RecurseSubdirectories = true, MaxRecursionDepth = 8,
            AttributesToSkip = FileAttributes.Hidden | FileAttributes.System | FileAttributes.ReparsePoint
        };
        foreach (var location in new[] { Environment.SpecialFolder.Programs, Environment.SpecialFolder.CommonPrograms })
        {
            var dir = Environment.GetFolderPath(location);
            if (!Directory.Exists(dir)) continue;
            try {
                foreach (var file in Directory.EnumerateFiles(dir, "*.lnk", options))
                {
                    var name = Path.GetFileNameWithoutExtension(file);
                    if (name.Equals("Rayhoon", StringComparison.OrdinalIgnoreCase) ||
                        name.StartsWith("Uninstall", StringComparison.OrdinalIgnoreCase)) continue;
                    items.Add(new(name, file));
                }
            } catch (IOException) { }
        }
        // Shell namespace includes packaged applications without a Start Menu shortcut.
        try {
            var type = Type.GetTypeFromProgID("Shell.Application");
            if (type != null)
            {
                dynamic shell = Activator.CreateInstance(type)!;
                dynamic? folder = shell.NameSpace("shell:AppsFolder");
                if (folder != null)
                {
                    foreach (dynamic entry in folder.Items())
                    {
                        string id = entry.Path, name = entry.Name;
                        if (!string.IsNullOrWhiteSpace(name) && id != null && id.Contains('!') &&
                            id.IndexOfAny(['\\', '/', '"', ':']) < 0)
                            items.Add(new(name, @"shell:AppsFolder\" + id, Kind.Packaged, "Windows app"));
                    }
                }
            }
        } catch (COMException) { } catch (UnauthorizedAccessException) { }
        items.Add(new("File Explorer", Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe")));
        var distinct = items.DistinctBy(x => x.Path, StringComparer.OrdinalIgnoreCase).ToArray();
        var duplicates = distinct.GroupBy(x => x.Name).Where(g => g.Count() > 1).Select(g => g.Key).ToHashSet();
        return distinct.OrderBy(x => x.Name, StringComparer.CurrentCultureIgnoreCase)
            .Select(x => duplicates.Contains(x.Name) && x.Kind == Kind.App
                ? x with { Detail = Path.GetDirectoryName(x.Path) ?? "" } : x).ToArray();
    }

    public static Item? Calculate(string query)
    {
        if (query.Length is < 3 or > 64) return null;
        var s = query.Replace(" ", "");
        int i = s.Length < 3 ? -1 : s.IndexOfAny(['+', '-', '*', '/', '×', '÷'], 1);
        if (i < 1 || !double.TryParse(s[..i], NumberStyles.Float, CultureInfo.InvariantCulture, out var a)
            || !double.TryParse(s[(i+1)..], NumberStyles.Float, CultureInfo.InvariantCulture, out var b)) return null;
        var answer = s[i] switch { '+' => a+b, '-' => a-b, '*' or '×' => a*b, _ => a/b };
        return double.IsFinite(answer)
            ? new(answer.ToString("G12", CultureInfo.InvariantCulture), "", Kind.Answer, "Use result") : null;
    }
}
