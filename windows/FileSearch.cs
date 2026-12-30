using System.Data.OleDb;
using System.Globalization;
using System.Runtime.InteropServices;

namespace Rayhoon;

sealed record FilePage(Item[] Rows, bool Limited, bool Fallback = false);
sealed record FileQuery(string Text, string[] Terms)
{
    static readonly CompareInfo Compare = CultureInfo.InvariantCulture.CompareInfo;
    const CompareOptions Options = CompareOptions.IgnoreNonSpace | CompareOptions.IgnoreCase;
    public static FileQuery? Parse(string text)
    {
        if (text.Length > 1024 || text.IndexOfAny(['/', '\\', '\0']) >= 0) return null;
        var terms = text.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
        return terms.Length is > 0 and <= 32 ? new(string.Join(' ', terms), terms) : null;
    }
    public bool Matches(string name)
    {
        foreach (var term in Terms)
            if (Compare.IndexOf(name, term, Options) < 0) return false;
        return true;
    }
    public bool Refines(FileQuery prefix) =>
        prefix.Terms.All(old => Terms.Any(term => term.Contains(old, StringComparison.OrdinalIgnoreCase)));

    int Tier(string name)
    {
        if (Compare.Compare(name, Text, Options) == 0) return 0;
        if (Compare.Compare(Path.GetFileNameWithoutExtension(name.AsSpan()), Text.AsSpan(), Options) == 0) return 1;
        if (Compare.IsPrefix(name, Text, Options)) return 2;
        if (Compare.IsPrefix(name, Terms[0], Options)) return 3;
        return Compare.IndexOf(name, Text, Options) >= 0 ? 4 : 5;
    }
    public FilePage Rank(FilePage page)
    {
        // Stable buckets preserve the provider's recency order within each tier.
        Span<int> counts = stackalloc int[6];
        counts.Clear();
        Span<byte> tiers = page.Rows.Length <= 256 ? stackalloc byte[page.Rows.Length] : new byte[page.Rows.Length];
        int total = 0;
        for (int i = 0; i < page.Rows.Length; i++)
        {
            string name = page.Rows[i].Name;
            if (!Matches(name)) { tiers[i] = byte.MaxValue; continue; }
            int tier = Tier(name);
            tiers[i] = (byte)tier;
            counts[tier]++;
            total++;
        }
        var matches = new Item[Math.Min(total, 32)];
        int offset = 0;
        for (int i = 0; i < counts.Length; i++)
        {
            int size = counts[i];
            counts[i] = offset;
            offset += size;
        }
        for (int i = 0; i < tiers.Length; i++)
        {
            int tier = tiers[i];
            if (tier != byte.MaxValue && counts[tier] < matches.Length)
                matches[counts[tier]++] = page.Rows[i];
        }
        return new(matches, page.Limited || total > 32, page.Fallback);
    }

    // Windows Search SQL uses bracket escapes for literal LIKE wildcards.
    static string Literal(string value) => value.Replace("'", "''");
    static string Pattern(string value) => Literal(value).Replace("[", "[[]").Replace("%", "[%]").Replace("_", "[_]");
    public string Sql(IEnumerable<string> roots)
    {
        var scope = string.Join(" OR ", roots.Select(p => "SCOPE='file:" + Literal(p.Replace('\\', '/')) + "'"));
        var names = string.Join(" AND ", Terms.Select(t => "System.FileName LIKE '%" + Pattern(t) + "%'"));
        return "SELECT TOP 256 System.ItemPathDisplay, System.FileAttributes FROM SystemIndex WHERE (" +
               scope + ") AND " + names + " ORDER BY System.DateModified DESC";
    }
}

sealed class FileSearch : IDisposable
{
    const int Limit = 256;
    static readonly string Home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    static readonly string[] Common = [
        Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),
        Path.Combine(Home, "Downloads"), Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
        Environment.GetFolderPath(Environment.SpecialFolder.MyPictures),
        Environment.GetFolderPath(Environment.SpecialFolder.MyMusic),
        Environment.GetFolderPath(Environment.SpecialFolder.MyVideos)
    ];
    static readonly string[] Roots = Common.Append(Home).Where(Path.IsPathFullyQualified)
        .Distinct(StringComparer.OrdinalIgnoreCase).ToArray();
    readonly SemaphoreSlim worker = new(1,1);
    readonly List<(FileQuery Query, FilePage Page, long Expiry)> cache = [];
    CancellationTokenSource? active;
    public string Input { get; private set; } = "";
    public FilePage Current { get; private set; } = new([], false);
    public bool Busy { get; private set; }
    public bool Hold { get; set; }
    public string? Error { get; private set; }

    public void Clear()
    {
        Cancel();
        Input = "";
        Current = new([], false);
        cache.Clear();
        Busy = Hold = false;
        Error = null;
    }
    void Cancel()
    {
        var old = active;
        active = null;
        if (old != null) _ = CancelWorker(old);
    }
    static async Task CancelWorker(CancellationTokenSource source)
    {
        try { await source.CancelAsync(); }
        finally { source.Dispose(); }
    }
    public void Dispose() => Clear();

    // Called on the dispatcher. Only re-rank the visible page synchronously.
    // The semaphore also bounds work if a provider is slow to honor Cancel.
    public async Task Update(string input, Action changed)
    {
        if (Input == input) return;
        if (input.Length == 0) { Clear(); return; }
        Cancel();
        Input = input;
        Hold = false;
        Error = null;
        Busy = false;
        var query = FileQuery.Parse(input);
        if (query == null)
        {
            Error = "Try a shorter name without a folder path.";
            Current = new([], false);
            return;
        }
        cache.RemoveAll(x => x.Expiry < Environment.TickCount64);
        var hit = cache.LastOrDefault(x => x.Query.Text == query.Text ||
            (!x.Page.Limited && query.Refines(x.Query)));
        if (hit.Page != null) { Current = query.Rank(hit.Page); return; }

        Current = query.Rank(Current);
        Busy = true;
        var request = active = new CancellationTokenSource();
        var token = request.Token;
        var progress = new Progress<FilePage>(page => {
            if (active == request && Busy && Current.Rows.Length == 0) { Current = page; changed(); }
        });
        try
        {
            await Task.Delay(20, token);
            await worker.WaitAsync(token);
            FilePage items;
            try { items = await Task.Run(() => Read(query, progress, token), token); }
            finally { worker.Release(); }
            if (request != active) return;
            if (cache.Count == 6) cache.RemoveAt(0);
            cache.Add((query, items, Environment.TickCount64 + 5000));
            var final = query.Rank(items);
            if (Hold)
            {
                var combined = Current.Rows.Concat(final.Rows).DistinctBy(x => x.Path, StringComparer.OrdinalIgnoreCase).ToArray();
                final = new(combined.Take(32).ToArray(), combined.Length > 32 || final.Limited, final.Fallback);
            }
            Current = final;
        }
        catch (OperationCanceledException) { return; }
        catch (Exception) when (!token.IsCancellationRequested)
        {
            if (request != active) return;
            Error = "File search unavailable. Check Windows Search and folder permissions.";
            Current = new([], false);
        }
        catch (Exception) when (token.IsCancellationRequested) { return; }
        if (request == active) { Busy = false; changed(); }
    }

    static Item? Result(string path, FileAttributes attributes)
    {
        if (!Path.IsPathFullyQualified(path) ||
            (attributes & (FileAttributes.Hidden | FileAttributes.System)) != 0) return null;
        return new(Path.GetFileName(path), path,
            attributes.HasFlag(FileAttributes.Directory) ? Kind.Folder : Kind.File, Path.GetDirectoryName(path) ?? "");
    }

    static FilePage Read(FileQuery query, IProgress<FilePage> progress, CancellationToken token)
    {
        try {
            using var db = new OleDbConnection("Provider=Search.CollatorDSO;Extended Properties='Application=Windows';");
            db.Open();
            using var cmd = new OleDbCommand(query.Sql(Roots), db) { CommandTimeout = 4 };
            token.ThrowIfCancellationRequested();
            using var cancel = token.Register(() => { try { cmd.Cancel(); } catch (Exception) { } });
            using var reader = cmd.ExecuteReader();
            List<Item> rows = [];
            int count = 0;
            while (count < Limit && reader.Read())
            {
                token.ThrowIfCancellationRequested();
                count++;
                // Index scopes include the entire profile. The local walker
                // instead checks each child below its explicit roots.
                if (reader[0] is not string path || path.Contains(@"\.", StringComparison.Ordinal)
                    || path.Contains(@"\AppData\", StringComparison.OrdinalIgnoreCase)) continue;
                var flags = reader.IsDBNull(1) ? 0 : (FileAttributes)Convert.ToUInt32(reader[1]);
                if (Result(path, flags) is not Item item) continue;
                rows.Add(item);
                if (rows.Count == 16) progress.Report(query.Rank(new(rows.ToArray(), true)));
            }
            return new(rows.ToArray(), count == Limit);
        }
        catch (Exception e) when (e is OleDbException or COMException or InvalidOperationException or NotSupportedException)
        {
            token.ThrowIfCancellationRequested();
            return Local(query, Common, progress, token);
        }
    }

    // No persistent crawler. Walk common local folders breadth-first, skipping
    // junctions and hidden trees, with finite work even on an unindexed PC.
    internal static FilePage Local(FileQuery query, IEnumerable<string> roots,
        IProgress<FilePage>? progress, CancellationToken token)
    {
        var queue = new Queue<string>(roots.Where(p => Path.IsPathFullyQualified(p) && !p.StartsWith(@"\\", StringComparison.Ordinal)));
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var options = new EnumerationOptions {
            IgnoreInaccessible = true,
            AttributesToSkip = FileAttributes.System | FileAttributes.Hidden | FileAttributes.ReparsePoint
        };
        var rows = new List<(Item Item, DateTime Modified)>();
        int budget = 30000;
        long until = Environment.TickCount64 + 800;
        while (queue.TryDequeue(out var dir) && budget > 0 && rows.Count < Limit && Environment.TickCount64 < until)
        {
            token.ThrowIfCancellationRequested();
            if (!seen.Add(dir)) continue;
            try {
                foreach (var f in new DirectoryInfo(dir).EnumerateFileSystemInfos("*", options))
                {
                    token.ThrowIfCancellationRequested();
                    if (--budget <= 0 || Environment.TickCount64 >= until) break;
                    if (f.Name.StartsWith('.') || (f is DirectoryInfo &&
                        f.Name.Equals("AppData", StringComparison.OrdinalIgnoreCase))) continue;
                    if (f is DirectoryInfo) queue.Enqueue(f.FullName);
                    if (!query.Matches(f.Name) || Result(f.FullName, f.Attributes) is not Item item) continue;
                    rows.Add((item, f.LastWriteTimeUtc));
                    if (rows.Count == 16) progress?.Report(query.Rank(new(rows.Select(row => row.Item).ToArray(), true, true)));
                    if (rows.Count == Limit) break;
                }
            } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
        return new(rows.OrderByDescending(row => row.Modified).Select(row => row.Item).ToArray(), true, true);
    }
}
