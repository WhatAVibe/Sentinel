using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

namespace Sentinel.Services;

public sealed record LaunchEntryWire(string Id, string Name, string Icon);

public sealed class RemoteLaunchService
{
    private const int MaxEntries = 50;
    private const int MaxNameLength = 48;
    private const int MaxArgsLength = 1024;
    private const int IconSize = 64;
    private const int MaxIconBytes = 24 * 1024;

    private readonly ActivityLog _log;
    private readonly object _cacheLock = new();
    private readonly Dictionary<string, string> _iconCache = new();

    public RemoteLaunchService(ActivityLog log) => _log = log;

    public static bool IsAllowedExtension(string path)
    {
        var extension = Path.GetExtension(path).ToLowerInvariant();
        return extension is ".exe" or ".lnk";
    }

    public static string? ValidateName(string name) =>
        string.IsNullOrWhiteSpace(name) || name.Trim().Length > MaxNameLength
            ? $"Name must be 1-{MaxNameLength} characters."
            : null;

    public static string? ValidatePath(string path, out string fullPath)
    {
        fullPath = "";
        if (string.IsNullOrWhiteSpace(path)) return "Choose an application.";
        try
        {
            fullPath = Path.GetFullPath(path.Trim());
        }
        catch
        {
            return "That path is not valid.";
        }
        if (!File.Exists(fullPath)) return "That file does not exist.";
        if (!IsAllowedExtension(fullPath)) return "Only .exe and .lnk files can be launched remotely.";
        return null;
    }

    public static string? ValidateArguments(string arguments) =>
        arguments.Contains('\r') || arguments.Contains('\n') || arguments.Length > MaxArgsLength
            ? $"Arguments must be a single line under {MaxArgsLength} characters."
            : null;

    public LaunchEntry? Find(AppConfig config, string id) =>
        config.LaunchEntries.FirstOrDefault(entry =>
            string.Equals(entry.Id, id, StringComparison.Ordinal));

    public bool Upsert(
        AppConfig config,
        string? id,
        string name,
        string path,
        string arguments,
        out string error,
        out string entryId)
    {
        error = "";
        entryId = "";
        name = name.Trim();
        arguments = arguments.Trim();
        var nameError = ValidateName(name);
        if (nameError != null)
        {
            error = nameError;
            return false;
        }
        var pathError = ValidatePath(path, out var fullPath);
        if (pathError != null)
        {
            error = pathError;
            return false;
        }
        var argsError = ValidateArguments(arguments);
        if (argsError != null)
        {
            error = argsError;
            return false;
        }

        LaunchEntry entry;
        if (!string.IsNullOrWhiteSpace(id))
        {
            var existing = Find(config, id);
            if (existing == null)
            {
                error = "That entry no longer exists.";
                return false;
            }
            entry = existing;
        }
        else
        {
            if (config.LaunchEntries.Count >= MaxEntries)
            {
                error = $"You can add up to {MaxEntries} entries.";
                return false;
            }
            entry = new LaunchEntry { Id = Guid.NewGuid().ToString("N") };
            config.LaunchEntries.Add(entry);
        }
        entry.Name = name;
        entry.Path = fullPath;
        entry.Arguments = arguments;
        entryId = entry.Id;
        return true;
    }

    public bool Remove(AppConfig config, string id)
    {
        var removed = config.LaunchEntries.RemoveAll(entry =>
            string.Equals(entry.Id, id, StringComparison.Ordinal)) > 0;
        if (removed)
        {
            lock (_cacheLock) _iconCache.Clear();
        }
        return removed;
    }

    public (bool Ok, string? Error, int? Pid) Launch(LaunchEntry entry)
    {
        var pathError = ValidatePath(entry.Path, out var fullPath);
        if (pathError != null) return (false, pathError, null);
        try
        {
            var start = new ProcessStartInfo
            {
                FileName = fullPath,
                Arguments = entry.Arguments,
                WorkingDirectory = Path.GetDirectoryName(fullPath) ?? "",
                UseShellExecute = true
            };
            var process = Process.Start(start);
            if (process == null) return (false, "Windows did not start the application.", null);
            _log.Write("info", "remote launch started", new
            {
                entry.Id,
                entry.Name,
                path = fullPath,
                pid = process.Id
            });
            return (true, null, process.Id);
        }
        catch (Exception ex)
        {
            _log.Write("error", "remote launch failed", new
            {
                entry.Id,
                entry.Name,
                path = fullPath,
                error = ex.Message
            });
            return (false, ex.Message, null);
        }
    }

    public List<LaunchEntryWire> PublicEntries(AppConfig config)
    {
        var output = new List<LaunchEntryWire>();
        foreach (var entry in config.LaunchEntries)
        {
            if (ValidatePath(entry.Path, out var fullPath) != null) continue;
            output.Add(new LaunchEntryWire(entry.Id, entry.Name, IconFor(fullPath)));
        }
        return output;
    }

    private string IconFor(string path)
    {
        string key;
        try
        {
            key = path + "|" + File.GetLastWriteTimeUtc(path).Ticks;
        }
        catch
        {
            key = path;
        }
        lock (_cacheLock)
        {
            if (_iconCache.TryGetValue(key, out var cached)) return cached;
        }

        var encoded = "";
        try
        {
            using var icon = Icon.ExtractAssociatedIcon(path);
            if (icon != null)
            {
                using var source = icon.ToBitmap();
                using var target = new Bitmap(IconSize, IconSize, PixelFormat.Format32bppArgb);
                using (var graphics = Graphics.FromImage(target))
                {
                    graphics.Clear(Color.Transparent);
                    graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    graphics.DrawImage(source, 0, 0, IconSize, IconSize);
                }
                using var stream = new MemoryStream();
                target.Save(stream, ImageFormat.Png);
                if (stream.Length <= MaxIconBytes)
                    encoded = Convert.ToBase64String(stream.ToArray());
            }
        }
        catch
        {
            // Fall back to the phone's generic icon.
        }

        lock (_cacheLock) _iconCache[key] = encoded;
        return encoded;
    }
}
