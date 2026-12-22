using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseNoteRepository : SupabaseRepositoryBase<Note>, INoteRepository
    {
        public SupabaseNoteRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "notlar";
        protected override string DefaultOrder => "created_at.desc";

        protected override int GetEntityId(Note entity) => entity.Id;
        protected override void SetEntityId(Note entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(Note entity) => entity.Uuid;
        protected override void SetEntityUuid(Note entity, string uuid) => entity.Uuid = uuid;

        protected override Note MapFromJson(JsonElement el)
        {
            return new Note
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                Title = SupabaseDataClient.GetFirstString(el, "title", "baslik"),
                Content = SupabaseDataClient.GetFirstString(el, "content", "icerik"),
                Color = SupabaseDataClient.GetFirstString(el, "color", "renk") is var clr && !string.IsNullOrWhiteSpace(clr) ? clr : "#FBBF24",
                IsPinned = SupabaseDataClient.GetBool(el, "is_pinned", false),
                RelatedId = SupabaseDataClient.GetNullableInt(el, "related_id"),
                RelatedType = SupabaseDataClient.GetString(el, "related_type"),
                CreatedAt = SupabaseDataClient.GetDateTime(el, "tarih", SupabaseDataClient.GetDateTime(el, "created_at")),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(Note entity)
        {
            return new Dictionary<string, object?>
            {
                ["baslik"] = entity.Title ?? string.Empty,
                ["title"] = entity.Title ?? string.Empty,
                ["icerik"] = entity.Content ?? string.Empty,
                ["content"] = entity.Content ?? string.Empty,
                ["renk"] = string.IsNullOrWhiteSpace(entity.Color) ? "#FBBF24" : entity.Color,
                ["color"] = string.IsNullOrWhiteSpace(entity.Color) ? "#FBBF24" : entity.Color,
                ["is_pinned"] = entity.IsPinned,
                ["related_id"] = entity.RelatedId,
                ["related_type"] = entity.RelatedType ?? string.Empty,
                ["tarih"] = ToIsoUtc(entity.CreatedAt)
            };
        }

        public override async Task<List<Note>> GetAllAsync()
        {
            var all = await base.GetAllAsync().ConfigureAwait(false);
            return all.Where(n => string.IsNullOrWhiteSpace(n.Title) || !n.Title.StartsWith("__SYS_", StringComparison.OrdinalIgnoreCase)).ToList();
        }

        public async Task<List<Note>> GetByRelatedAsync(string type, int id)
        {
            if (string.IsNullOrWhiteSpace(type) || id <= 0) return new List<Note>();
            return await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"related_type=eq.{Uri.EscapeDataString(type.Trim())}&related_id=eq.{id}",
                order: DefaultOrder).ConfigureAwait(false);
        }
    }
}
