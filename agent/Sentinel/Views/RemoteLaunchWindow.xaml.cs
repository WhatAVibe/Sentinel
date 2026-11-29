using System.Collections.ObjectModel;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using Microsoft.Win32;
using Sentinel.Services;

namespace Sentinel.Views;

public partial class RemoteLaunchWindow : Window
{
    private readonly ObservableCollection<LaunchEntry> _entries = new();
    private string? _editingId;

    public RemoteLaunchWindow()
    {
        InitializeComponent();
        EntryList.ItemsSource = _entries;
        Loaded += (_, _) => LoadList();
    }

    private void LoadList(string? selectId = null)
    {
        _entries.Clear();
        foreach (var entry in App.Host.Config.LaunchEntries.OrderBy(e => e.Name, StringComparer.OrdinalIgnoreCase))
            _entries.Add(entry);
        if (selectId != null)
            EntryList.SelectedItem = _entries.FirstOrDefault(e => e.Id == selectId);
        if (EntryList.SelectedItem == null && _entries.Count > 0)
            EntryList.SelectedIndex = 0;
        if (_entries.Count == 0) New_Click(this, new RoutedEventArgs());
        StatusText.Text = $"{_entries.Count} app(s). Remote launches always require the 6-digit code.";
    }

    private void EntryList_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (EntryList.SelectedItem is not LaunchEntry entry) return;
        _editingId = entry.Id;
        NameBox.Text = entry.Name;
        PathBox.Text = entry.Path;
        ArgsBox.Text = entry.Arguments;
        SaveButton.Content = "Save changes";
        StatusText.Text = "Editing " + entry.Name;
    }

    private void New_Click(object sender, RoutedEventArgs e)
    {
        _editingId = null;
        EntryList.SelectedItem = null;
        NameBox.Text = "";
        PathBox.Text = "";
        ArgsBox.Text = "";
        SaveButton.Content = "Add app";
        StatusText.Text = "Choose an .exe or .lnk and give it a name for the phone.";
        NameBox.Focus();
    }

    private void Browse_Click(object sender, RoutedEventArgs e)
    {
        var dialog = new OpenFileDialog
        {
            Title = "Choose an application",
            Filter = "Applications (*.exe;*.lnk)|*.exe;*.lnk",
            CheckFileExists = true,
            Multiselect = false
        };
        if (dialog.ShowDialog(this) == true)
        {
            PathBox.Text = dialog.FileName;
            if (string.IsNullOrWhiteSpace(NameBox.Text))
                NameBox.Text = Path.GetFileNameWithoutExtension(dialog.FileName);
        }
    }

    private void Save_Click(object sender, RoutedEventArgs e)
    {
        var config = App.Host.Config;
        var ok = App.Host.RemoteLaunch.Upsert(
            config,
            _editingId,
            NameBox.Text,
            PathBox.Text,
            ArgsBox.Text,
            out var error,
            out var entryId);
        if (!ok)
        {
            StatusText.Text = error;
            return;
        }
        App.Host.SaveConfig();
        _ = App.Host.SyncLaunchEntriesAsync();
        _editingId = entryId;
        LoadList(entryId);
        StatusText.Text = "Saved. The phone will see the name and icon after the next sync.";
    }

    private void Remove_Click(object sender, RoutedEventArgs e)
    {
        if (EntryList.SelectedItem is not LaunchEntry entry) return;
        if (MessageBox.Show($"Remove {entry.Name} from Remote Launch?", "Remote Launch",
                MessageBoxButton.YesNo, MessageBoxImage.Warning) != MessageBoxResult.Yes) return;
        App.Host.RemoteLaunch.Remove(App.Host.Config, entry.Id);
        App.Host.SaveConfig();
        _ = App.Host.SyncLaunchEntriesAsync();
        _editingId = null;
        LoadList();
        StatusText.Text = "Removed. The phone no longer receives this entry.";
    }

    private void Test_Click(object sender, RoutedEventArgs e)
    {
        var nameError = RemoteLaunchService.ValidateName(NameBox.Text);
        if (nameError != null)
        {
            StatusText.Text = nameError;
            return;
        }
        var pathError = RemoteLaunchService.ValidatePath(PathBox.Text, out var fullPath);
        if (pathError != null)
        {
            StatusText.Text = pathError;
            return;
        }
        var argsError = RemoteLaunchService.ValidateArguments(ArgsBox.Text);
        if (argsError != null)
        {
            StatusText.Text = argsError;
            return;
        }
        var entry = new LaunchEntry
        {
            Id = _editingId ?? "test",
            Name = NameBox.Text.Trim(),
            Path = fullPath,
            Arguments = ArgsBox.Text.Trim()
        };
        var (ok, launchError, pid) = App.Host.RemoteLaunch.Launch(entry);
        StatusText.Text = ok ? $"Launched locally (pid {pid})." : "Launch failed: " + launchError;
    }

    private void Close_Click(object sender, RoutedEventArgs e) => Close();
}
