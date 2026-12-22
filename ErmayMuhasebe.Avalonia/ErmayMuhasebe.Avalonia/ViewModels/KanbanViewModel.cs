using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using System;
using System.Collections.ObjectModel;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class KanbanViewModel : ViewModelBase, IDisposable
{
    private readonly ISupabaseDataClient? _supabaseClient;
    private readonly IYearContext? _yearContext;
    private readonly string _filePath;
    private readonly System.Collections.Concurrent.ConcurrentDictionary<BoardItem, string> _itemUuids = new();

    private int ActiveYear => (_yearContext?.CurrentYear is >= 2000 and <= 2100) ? _yearContext.CurrentYear : DateTime.Now.Year;

    [ObservableProperty] private ObservableCollection<BoardItem> _todo = new();
    [ObservableProperty] private ObservableCollection<BoardItem> _inProgress = new();
    [ObservableProperty] private ObservableCollection<BoardItem> _done = new();

    [ObservableProperty] private string _newTaskTitle = "";
    [ObservableProperty] private string _newTaskUser = "Admin";
    [ObservableProperty] private string _newTaskPriority = "Kritik"; // Kritik, Yüksek, Normal, Düşük

    public KanbanViewModel() : this(null, null) { }

    public KanbanViewModel(ISupabaseDataClient? supabaseClient, IYearContext? yearContext = null)
    {
        _supabaseClient = supabaseClient;
        _yearContext = yearContext;
        _filePath = System.IO.Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ErmayKanban.json");

        LoadData();

        if (_supabaseClient != null)
        {
            _supabaseClient.OnTableChanged += HandleTableChanged;
        }
    }

    private void HandleTableChanged(string tableName)
    {
        if (string.Equals(tableName, "gorevler", StringComparison.OrdinalIgnoreCase))
        {
            global::Avalonia.Threading.Dispatcher.UIThread.Post(() => { _ = LoadFromDbAsync(); });
        }
    }

    public override void OnNavigatedTo()
    {
        LoadData();
    }

    public void LoadData()
    {
        if (_supabaseClient != null && _supabaseClient.IsConfigured)
        {
            _ = LoadFromDbAsync();
            return;
        }

        if (System.IO.File.Exists(_filePath))
        {
            try
            {
                var json = System.IO.File.ReadAllText(_filePath);
                var data = System.Text.Json.JsonSerializer.Deserialize<KanbanData>(json);
                if (data != null)
                {
                    Todo = new ObservableCollection<BoardItem>(data.Todo);
                    InProgress = new ObservableCollection<BoardItem>(data.InProgress);
                    Done = new ObservableCollection<BoardItem>(data.Done);
                    return;
                }
            }
            catch { }
        }

        Todo = new ObservableCollection<BoardItem> { new("Stok Sayımı Yapılacak", "Ahmet", "Yüksek", "#EF4444") };
        InProgress = new ObservableCollection<BoardItem> { new("Dolar Kur Güncellemesi", "Sistem", "Kritik", "#8B5CF6") };
        Done = new ObservableCollection<BoardItem> { new("Yedekleme Tamamlandı", "Admin", "Düşük", "#10B981") };
    }

    private async Task LoadFromDbAsync()
    {
        if (_supabaseClient == null || !_supabaseClient.IsConfigured) return;

        try
        {
            var rows = await _supabaseClient.QueryRawAsync("gorevler", order: "id.asc", bypassCache: true).ConfigureAwait(false);
            var todoList = new ObservableCollection<BoardItem>();
            var inProgressList = new ObservableCollection<BoardItem>();
            var doneList = new ObservableCollection<BoardItem>();
            var uuidMap = new Dictionary<BoardItem, string>();

            foreach (var r in rows)
            {
                string title = SupabaseDataClient.GetString(r, "baslik");
                string user = SupabaseDataClient.GetFirstString(r, "atanan_personel_ad", "atanan_kisi");
                if (string.IsNullOrWhiteSpace(user)) user = "Admin";
                string priority = SupabaseDataClient.GetString(r, "oncelik", "Normal");
                string desc = SupabaseDataClient.GetString(r, "aciklama");
                string durum = SupabaseDataClient.GetString(r, "durum", "Yapılacak");
                int id = SupabaseDataClient.GetInt(r, "id");
                string uuid = SupabaseDataClient.GetString(r, "uuid");

                string color = priority switch
                {
                    "Kritik" => "#EF4444",
                    "Yüksek" => "#F59E0B",
                    "Normal" => "#3B82F6",
                    _ => "#10B981"
                };

                var item = new BoardItem(title, user, priority, color, desc) { Id = id };
                if (!string.IsNullOrWhiteSpace(uuid))
                {
                    uuidMap[item] = uuid;
                }

                if (durum == "Devam Ediyor") inProgressList.Add(item);
                else if (durum == "Tamamlandı") doneList.Add(item);
                else todoList.Add(item);
            }

            await global::Avalonia.Threading.Dispatcher.UIThread.InvokeAsync(() =>
            {
                _itemUuids.Clear();
                foreach (var kv in uuidMap) _itemUuids[kv.Key] = kv.Value;

                Todo = todoList;
                InProgress = inProgressList;
                Done = doneList;
            });
        }
        catch { }
    }

    private void SaveLocalMirror()
    {
        if (_supabaseClient != null) return;
        var data = new KanbanData(Todo.ToList(), InProgress.ToList(), Done.ToList());
        try
        {
            var json = System.Text.Json.JsonSerializer.Serialize(data);
            System.IO.File.WriteAllText(_filePath, json);
        }
        catch { }
    }

    [RelayCommand]
    public async Task AddNewTaskAsync()
    {
        if (string.IsNullOrWhiteSpace(NewTaskTitle)) return;

        string color = NewTaskPriority switch
        {
            "Kritik" => "#EF4444",
            "Yüksek" => "#F59E0B",
            "Normal" => "#3B82F6",
            _ => "#10B981"
        };

        string title = NewTaskTitle.Trim();
        string user = string.IsNullOrWhiteSpace(NewTaskUser) ? "Admin" : NewTaskUser.Trim();
        string priority = string.IsNullOrWhiteSpace(NewTaskPriority) ? "Normal" : NewTaskPriority;

        var item = new BoardItem(title, user, priority, color);
        Todo.Add(item);
        NewTaskTitle = "";
        SaveLocalMirror();

        if (_supabaseClient != null && _supabaseClient.IsConfigured)
        {
            try
            {
                string uuid = Guid.NewGuid().ToString("D");
                var now = DateTime.UtcNow.ToString("o");
                var payload = new Dictionary<string, object?>
                {
                    ["uuid"] = uuid,
                    ["tenant_id"] = _supabaseClient.CurrentTenantId,
                    ["baslik"] = title,
                    ["aciklama"] = "",
                    ["durum"] = "Yapılacak",
                    ["oncelik"] = priority,
                    ["atanan_personel_ad"] = user,
                    ["olusturma_tarihi"] = now,
                    ["mali_yil"] = ActiveYear,
                    ["is_deleted"] = false,
                    ["updated_at"] = now
                };

                var created = await _supabaseClient.InsertAsync("gorevler", payload).ConfigureAwait(false);
                int createdId = SupabaseDataClient.GetInt(created, "id");
                string createdUuid = SupabaseDataClient.GetString(created, "uuid", uuid);
                item.Id = createdId;
                _itemUuids[item] = createdUuid;
            }
            catch { }
        }
    }

    public void AddNewTask() => _ = AddNewTaskAsync();

    [RelayCommand]
    public async Task MoveToNextAsync(BoardItem item)
    {
        if (item == null) return;
        string newDurum = "";

        if (Todo.Contains(item))
        {
            Todo.Remove(item);
            InProgress.Add(item);
            newDurum = "Devam Ediyor";
        }
        else if (InProgress.Contains(item))
        {
            InProgress.Remove(item);
            Done.Add(item);
            newDurum = "Tamamlandı";
        }

        SaveLocalMirror();

        if (_supabaseClient != null && _supabaseClient.IsConfigured && !string.IsNullOrEmpty(newDurum))
        {
            try
            {
                var patch = new Dictionary<string, object?>
                {
                    ["durum"] = newDurum,
                    ["updated_at"] = DateTime.UtcNow.ToString("o")
                };
                if (newDurum == "Tamamlandı")
                {
                    patch["bitis_tarihi"] = DateTime.UtcNow.ToString("o");
                }

                if (_itemUuids.TryGetValue(item, out var uuid) && !string.IsNullOrWhiteSpace(uuid))
                {
                    await _supabaseClient.UpdateByUuidAsync("gorevler", uuid, patch, throwIfNotFound: false).ConfigureAwait(false);
                }
                else if (item.Id > 0)
                {
                    await _supabaseClient.UpdateByIdAsync("gorevler", item.Id, patch, throwIfNotFound: false).ConfigureAwait(false);
                }
            }
            catch { }
        }
    }

    public void MoveToNext(BoardItem item) => _ = MoveToNextAsync(item);

    [RelayCommand]
    public void DeleteConfirm(BoardItem item)
    {
        if (item == null) return;
        ShowConfirm("Görev Sil", $"'{item.Title}' görevini silmek istediğinize emin misiniz?", () =>
        {
            Delete(item);
            return Task.CompletedTask;
        });
    }

    [RelayCommand]
    public async Task DeleteAsync(BoardItem item)
    {
        if (item == null) return;
        if (Todo.Contains(item)) Todo.Remove(item);
        else if (InProgress.Contains(item)) InProgress.Remove(item);
        else if (Done.Contains(item)) Done.Remove(item);
        SaveLocalMirror();

        if (_supabaseClient != null && _supabaseClient.IsConfigured)
        {
            try
            {
                if (_itemUuids.TryGetValue(item, out var uuid) && !string.IsNullOrWhiteSpace(uuid))
                {
                    await _supabaseClient.SoftDeleteByUuidAsync("gorevler", uuid).ConfigureAwait(false);
                    _itemUuids.TryRemove(item, out _);
                }
                else if (item.Id > 0)
                {
                    await _supabaseClient.SoftDeleteByIdAsync("gorevler", item.Id).ConfigureAwait(false);
                }
            }
            catch { }
        }
    }

    public void Delete(BoardItem item) => _ = DeleteAsync(item);

    public void Dispose()
    {
        if (_supabaseClient != null)
        {
            _supabaseClient.OnTableChanged -= HandleTableChanged;
        }
    }
}
