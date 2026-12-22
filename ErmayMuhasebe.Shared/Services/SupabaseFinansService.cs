using System;
using System.Collections.Generic;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Services
{
    /// <summary>
    /// Direct PostgreSQL atomic implementation of IFinansService using api_save_financial_transaction
    /// and api_delete_financial_transaction RPCs without local SQLite writes.
    /// </summary>
    public class SupabaseFinansService : IFinansService
    {
        private readonly ISupabaseDataClient _client;
        private readonly IYearContext _yearContext;

        private static readonly string[] FinancialTables =
        {
            "cariler", "cari_hareketler", "kasalar", "kasa_hareketler",
            "bankalar", "banka_hareketler", "cekler", "senetler",
            "kredi_karti_islemler", "eft_islemler"
        };

        public SupabaseFinansService(ISupabaseDataClient client, IYearContext yearContext)
        {
            _client = client ?? throw new ArgumentNullException(nameof(client));
            _yearContext = yearContext ?? throw new ArgumentNullException(nameof(yearContext));
        }

        public async Task<bool> SaveTransactionAsync(FinancialTransactionRequest request)
        {
            if (request == null || request.Cari == null || request.Amount <= 0)
                return false;

            string method = string.IsNullOrWhiteSpace(request.Method) ? "Nakit" : request.Method.Trim();
            string txType = string.IsNullOrWhiteSpace(request.TransactionType) ? "Tahsilat" : request.TransactionType.Trim();
            bool isCollection = txType.Equals("Tahsilat", StringComparison.OrdinalIgnoreCase) ||
                                txType.Equals("Alacak Dekontu", StringComparison.OrdinalIgnoreCase);
            bool isDekont = txType.Contains("Dekont", StringComparison.OrdinalIgnoreCase) || request.IsAcilisFisi;

            int maliYil = (_yearContext.CurrentYear >= 2000 && _yearContext.CurrentYear <= 2100)
                ? _yearContext.CurrentYear
                : (request.Date.Year >= 2000 && request.Date.Year <= 2100 ? request.Date.Year : DateTime.Now.Year);
            string tarihIso = ToIsoUtc(request.Date);

            // Resolve UUIDs cleanly if caller only supplied integer IDs
            string? cariUuid = request.Cari.Uuid;
            if (string.IsNullOrWhiteSpace(cariUuid) && request.Cari.Id > 0)
            {
                var c = await _client.GetByIdAsync("cariler", request.Cari.Id, select: "uuid").ConfigureAwait(false);
                if (c.HasValue) cariUuid = SupabaseDataClient.GetString(c.Value, "uuid");
            }

            string? supplierUuid = request.DirectedSupplier?.Uuid;
            if (request.DirectedSupplier != null && string.IsNullOrWhiteSpace(supplierUuid) && request.DirectedSupplier.Id > 0)
            {
                var s = await _client.GetByIdAsync("cariler", request.DirectedSupplier.Id, select: "uuid").ConfigureAwait(false);
                if (s.HasValue) supplierUuid = SupabaseDataClient.GetString(s.Value, "uuid");
            }

            // Collect prior row UUIDs on edit so switching method or amounts replaces cleanly inside one transaction
            var deletedUuids = new List<string>();
            if (!string.IsNullOrWhiteSpace(request.ExistingLinkedUuid))
            {
                AddUuidStringIfValid(request.ExistingLinkedUuid!, deletedUuids);
            }

            if (!string.IsNullOrWhiteSpace(request.ExistingRefId) || !string.IsNullOrWhiteSpace(request.ExistingEvrakNo))
            {
                await CollectRelatedFinancialUuidsAsync(request.ExistingRefId, request.ExistingEvrakNo, deletedUuids).ConfigureAwait(false);
            }
            else if (request.ExistingHareketId > 0)
            {
                var oldRow = await _client.GetByIdAsync("cari_hareketler", request.ExistingHareketId, select: "uuid,ref_id,evrak_no").ConfigureAwait(false);
                if (oldRow.HasValue)
                {
                    var oldRef = SupabaseDataClient.GetString(oldRow.Value, "ref_id");
                    var oldEvrak = SupabaseDataClient.GetString(oldRow.Value, "evrak_no");
                    var oldUuid = SupabaseDataClient.GetString(oldRow.Value, "uuid");
                    AddUuidStringIfValid(oldUuid, deletedUuids);
                    if (!string.IsNullOrWhiteSpace(oldRef) || !string.IsNullOrWhiteSpace(oldEvrak))
                        await CollectRelatedFinancialUuidsAsync(oldRef, oldEvrak, deletedUuids).ConfigureAwait(false);
                }
            }

            string linkedUuid = !string.IsNullOrWhiteSpace(request.ExistingLinkedUuid)
                ? request.ExistingLinkedUuid!
                : Guid.NewGuid().ToString();

            string refId = !string.IsNullOrWhiteSpace(request.ExistingRefId)
                ? request.ExistingRefId!
                : $"FIN-{linkedUuid}";

            string evrakNo = !string.IsNullOrWhiteSpace(request.ExistingEvrakNo)
                ? request.ExistingEvrakNo!
                : $"{ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.DevicePrefix}{GetPrefix(txType, method)}-{DateTime.Now:yyyyMMddHHmmss}";

            bool hasSupplier = request.DirectedSupplier != null && request.DirectedSupplier.Id != request.Cari.Id;

            var cariHareket = new Dictionary<string, object?>
            {
                ["uuid"] = Guid.NewGuid().ToString(),
                ["cari_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(cariUuid) ? null : cariUuid,
                ["cari_unvan"] = request.Cari.Unvan ?? string.Empty,
                ["tarih"] = tarihIso,
                ["evrak_no"] = evrakNo,
                ["islem_turu"] = request.IsAcilisFisi
                    ? (isCollection ? "Devir Alacak" : "Devir Borç")
                    : txType,
                ["odeme_sekli"] = method,
                ["borc"] = isCollection ? 0m : request.Amount,
                ["alacak"] = isCollection ? request.Amount : 0m,
                ["bakiye"] = request.Amount,
                ["aciklama"] = request.Description ?? string.Empty,
                ["ref_id"] = refId,
                ["yonlendirilen_cari_id"] = hasSupplier ? request.DirectedSupplier!.Id : null,
                ["yonlendirilen_cari_uuid"] = hasSupplier && !string.IsNullOrWhiteSpace(supplierUuid) ? supplierUuid : null,
                ["yonlendirilen_cari_unvan"] = hasSupplier ? request.DirectedSupplier!.Unvan : null,
                ["mali_yil"] = maliYil
            };

            Dictionary<string, object?>? supplierHareket = null;
            if (hasSupplier)
            {
                supplierHareket = new Dictionary<string, object?>
                {
                    ["uuid"] = Guid.NewGuid().ToString(),
                    ["cari_id"] = request.DirectedSupplier!.Id > 0 ? request.DirectedSupplier.Id : null,
                    ["cari_uuid"] = string.IsNullOrWhiteSpace(supplierUuid) ? null : supplierUuid,
                    ["cari_unvan"] = request.DirectedSupplier.Unvan ?? string.Empty,
                    ["tarih"] = tarihIso,
                    ["evrak_no"] = evrakNo,
                    ["islem_turu"] = $"{txType} (Yönlendirme)",
                    ["odeme_sekli"] = method,
                    ["borc"] = isCollection ? request.Amount : 0m,
                    ["alacak"] = isCollection ? 0m : request.Amount,
                    ["bakiye"] = request.Amount,
                    ["aciklama"] = $"{request.Cari.Unvan} -> {request.Description}".Trim(),
                    ["ref_id"] = refId,
                    ["yonlendirilen_cari_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                    ["yonlendirilen_cari_uuid"] = string.IsNullOrWhiteSpace(cariUuid) ? null : cariUuid,
                    ["yonlendirilen_cari_unvan"] = request.Cari.Unvan ?? string.Empty,
                    ["mali_yil"] = maliYil
                };
            }

            Dictionary<string, object?>? kasaHareket = null;
            Dictionary<string, object?>? supplierKasaHareket = null;
            Dictionary<string, object?>? bankaHareket = null;
            Dictionary<string, object?>? kkPayload = null;
            Dictionary<string, object?>? eftPayload = null;
            Dictionary<string, object?>? cekPayload = null;

            if (!isDekont)
            {
                bool isNakit = method.Equals("Nakit", StringComparison.OrdinalIgnoreCase);
                bool isKrediKarti = method.Contains("Kredi", StringComparison.OrdinalIgnoreCase) || method.Equals("POS", StringComparison.OrdinalIgnoreCase);
                bool isEft = method.Contains("EFT", StringComparison.OrdinalIgnoreCase) || method.Contains("Havale", StringComparison.OrdinalIgnoreCase);
                bool isCek = method.Contains("Çek", StringComparison.OrdinalIgnoreCase) || method.Contains("Cek", StringComparison.OrdinalIgnoreCase);

                var selectedAccount = request.SelectedKasaOrBanka;
                bool targetIsKasa = selectedAccount == null
                    ? isNakit
                    : string.Equals(selectedAccount.KartTuru?.Trim(), "Kasa", StringComparison.OrdinalIgnoreCase);

                if (isNakit)
                {
                    int kasaId = targetIsKasa && selectedAccount != null && selectedAccount.Id > 0 ? selectedAccount.Id : 1;
                    string? kasaUuid = targetIsKasa ? selectedAccount?.Uuid : null;
                    if (string.IsNullOrWhiteSpace(kasaUuid))
                    {
                        var kEl = await _client.GetByIdAsync("kasalar", kasaId, select: "uuid").ConfigureAwait(false);
                        if (kEl.HasValue)
                        {
                            kasaUuid = SupabaseDataClient.GetString(kEl.Value, "uuid");
                        }
                        else if (!targetIsKasa || selectedAccount == null || selectedAccount.Id <= 0)
                        {
                            var activeKasalar = await _client.QueryRawAsync("kasalar", select: "id,uuid", order: "id.asc", pageSize: 1).ConfigureAwait(false);
                            if (activeKasalar != null && activeKasalar.Count > 0)
                            {
                                int firstId = SupabaseDataClient.GetInt(activeKasalar[0], "id");
                                if (firstId > 0) kasaId = firstId;
                                kasaUuid = SupabaseDataClient.GetString(activeKasalar[0], "uuid");
                            }
                        }
                    }

                    string baseAciklama = hasSupplier
                        ? $"{request.Cari.Unvan} -> {request.DirectedSupplier!.Unvan} (Yönlendirme)" + (string.IsNullOrWhiteSpace(request.Description) ? string.Empty : $" - {request.Description}")
                        : (string.IsNullOrWhiteSpace(request.Description) ? (request.Cari.Unvan ?? string.Empty) : $"{request.Cari.Unvan} - {request.Description}");

                    decimal kasaGiren = isCollection ? request.Amount : 0m;
                    decimal kasaCikan = isCollection ? 0m : request.Amount;

                    kasaHareket = new Dictionary<string, object?>
                    {
                        ["uuid"] = Guid.NewGuid().ToString(),
                        ["kasa_id"] = kasaId,
                        ["kasa_uuid"] = kasaUuid,
                        ["hesap_id"] = kasaId.ToString(),
                        ["cari_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                        ["cari_uuid"] = cariUuid,
                        ["cari_unvan"] = request.Cari.Unvan ?? string.Empty,
                        ["yonlendirilen_cari_id"] = hasSupplier ? request.DirectedSupplier!.Id : null,
                        ["yonlendirilen_cari_uuid"] = hasSupplier && !string.IsNullOrWhiteSpace(supplierUuid) ? supplierUuid : null,
                        ["yonlendirilen_cari_unvan"] = hasSupplier ? (request.DirectedSupplier!.Unvan ?? string.Empty) : string.Empty,
                        ["evrak_no"] = evrakNo,
                        ["belge_no"] = evrakNo,
                        ["islem_turu"] = txType,
                        ["hareket_turu"] = isCollection ? "Giriş" : "Çıkış",
                        ["giren"] = kasaGiren,
                        ["cikan"] = kasaCikan,
                        ["gelir"] = kasaGiren,
                        ["gider"] = kasaCikan,
                        ["tutar"] = request.Amount,
                        ["aciklama"] = baseAciklama,
                        ["ref_id"] = refId,
                        ["tarih"] = tarihIso,
                        ["mali_yil"] = maliYil
                    };

                    if (hasSupplier)
                    {
                        decimal supGiren = isCollection ? 0m : request.Amount;
                        decimal supCikan = isCollection ? request.Amount : 0m;
                        string supAciklama = isCollection
                            ? $"{request.DirectedSupplier!.Unvan} <- {request.Cari.Unvan} (Tedarikçiye Çıkış)"
                            : $"{request.DirectedSupplier!.Unvan} -> {request.Cari.Unvan} (Yönlendirme Giriş)";
                        if (!string.IsNullOrWhiteSpace(request.Description))
                        {
                            supAciklama += $" - {request.Description}";
                        }

                        supplierKasaHareket = new Dictionary<string, object?>
                        {
                            ["uuid"] = Guid.NewGuid().ToString(),
                            ["kasa_id"] = kasaId,
                            ["kasa_uuid"] = kasaUuid,
                            ["hesap_id"] = kasaId.ToString(),
                            ["cari_id"] = request.DirectedSupplier!.Id > 0 ? request.DirectedSupplier.Id : null,
                            ["cari_uuid"] = supplierUuid,
                            ["cari_unvan"] = request.DirectedSupplier.Unvan ?? string.Empty,
                            ["yonlendirilen_cari_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                            ["yonlendirilen_cari_uuid"] = string.IsNullOrWhiteSpace(cariUuid) ? null : cariUuid,
                            ["yonlendirilen_cari_unvan"] = request.Cari.Unvan ?? string.Empty,
                            ["evrak_no"] = $"{evrakNo}-SUP",
                            ["belge_no"] = $"{evrakNo}-SUP",
                            ["islem_turu"] = isCollection ? "Ödeme (Yönlendirme)" : "Tahsilat (Yönlendirme)",
                            ["hareket_turu"] = isCollection ? "Çıkış" : "Giriş",
                            ["giren"] = supGiren,
                            ["cikan"] = supCikan,
                            ["gelir"] = supGiren,
                            ["gider"] = supCikan,
                            ["tutar"] = request.Amount,
                            ["aciklama"] = supAciklama,
                            ["ref_id"] = refId,
                            ["tarih"] = tarihIso,
                            ["mali_yil"] = maliYil
                        };
                    }
                }
                else if (isKrediKarti)
                {
                    kkPayload = new Dictionary<string, object?>
                    {
                        ["uuid"] = linkedUuid,
                        ["musteri_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                        ["cari_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                        ["cari_uuid"] = cariUuid,
                        ["musteri_unvan"] = request.Cari.Unvan ?? string.Empty,
                        ["yonlendirilen_cari_id"] = hasSupplier ? request.DirectedSupplier!.Id : null,
                        ["yonlendirilen_cari_uuid"] = hasSupplier ? supplierUuid : null,
                        ["yonlendirilen_cari_unvan"] = hasSupplier ? request.DirectedSupplier!.Unvan : null,
                        ["tarih"] = tarihIso,
                        ["tutar"] = request.Amount,
                        ["net_tutar"] = request.Amount,
                        ["banka"] = request.BankaAdi ?? selectedAccount?.BankaAdi ?? string.Empty,
                        ["kart_no"] = request.KartHesapNo ?? string.Empty,
                        ["onay_kodu"] = string.IsNullOrWhiteSpace(request.OnayDekontNo) ? evrakNo : request.OnayDekontNo,
                        ["durum"] = hasSupplier ? "Yönlendirildi" : "Tamamlandı",
                        ["islem_turu"] = txType,
                        ["aciklama"] = request.Description ?? string.Empty,
                        ["slip_dosya_yolu"] = request.SlipDekontPath ?? string.Empty,
                        ["mali_yil"] = maliYil
                    };

                    if (!hasSupplier && selectedAccount != null && !targetIsKasa)
                    {
                        bankaHareket = BuildBankaHareket(selectedAccount, request, cariUuid, evrakNo, refId, tarihIso, maliYil, isCollection, txType);
                    }
                }
                else if (isEft)
                {
                    eftPayload = new Dictionary<string, object?>
                    {
                        ["uuid"] = linkedUuid,
                        ["musteri_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                        ["cari_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                        ["cari_uuid"] = cariUuid,
                        ["musteri_unvan"] = request.Cari.Unvan ?? string.Empty,
                        ["yonlendirilen_cari_id"] = hasSupplier ? request.DirectedSupplier!.Id : null,
                        ["yonlendirilen_cari_uuid"] = hasSupplier ? supplierUuid : null,
                        ["yonlendirilen_cari_unvan"] = hasSupplier ? request.DirectedSupplier!.Unvan : null,
                        ["banka_id"] = selectedAccount != null && !targetIsKasa && selectedAccount.Id > 0 ? selectedAccount.Id : null,
                        ["banka_uuid"] = selectedAccount != null && !targetIsKasa ? selectedAccount.Uuid : null,
                        ["banka"] = request.BankaAdi ?? selectedAccount?.BankaAdi ?? string.Empty,
                        ["hesap_no"] = request.KartHesapNo ?? selectedAccount?.HesapNo ?? string.Empty,
                        ["dekont_no"] = string.IsNullOrWhiteSpace(request.OnayDekontNo) ? evrakNo : request.OnayDekontNo,
                        ["evrak_no"] = evrakNo,
                        ["tarih"] = tarihIso,
                        ["tutar"] = request.Amount,
                        ["durum"] = hasSupplier ? "Yönlendirildi" : "Tamamlandı",
                        ["islem_turu"] = txType,
                        ["aciklama"] = request.Description ?? string.Empty,
                        ["dekont_path"] = request.SlipDekontPath ?? string.Empty,
                        ["mali_yil"] = maliYil
                    };

                    if (!hasSupplier && selectedAccount != null && !targetIsKasa)
                    {
                        bankaHareket = BuildBankaHareket(selectedAccount, request, cariUuid, evrakNo, refId, tarihIso, maliYil, isCollection, txType);
                    }
                }
                else if (isCek)
                {
                    cekPayload = new Dictionary<string, object?>
                    {
                        ["uuid"] = linkedUuid,
                        ["portfoy_no"] = evrakNo,
                        ["cek_no"] = request.OnayDekontNo ?? evrakNo,
                        ["cek_turu"] = isCollection ? "Alınan" : "Verilen",
                        ["islem_turu"] = hasSupplier ? "Ciro" : "Portföyde",
                        ["durum"] = hasSupplier ? "Tedarikçide" : "Portföyde",
                        ["cari_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                        ["cari_uuid"] = cariUuid,
                        ["cari_unvan"] = request.Cari.Unvan ?? string.Empty,
                        ["yonlendirilen_cari_id"] = hasSupplier ? request.DirectedSupplier!.Id : null,
                        ["yonlendirilen_cari_uuid"] = hasSupplier ? supplierUuid : null,
                        ["yonlendirilen_cari_unvan"] = hasSupplier ? request.DirectedSupplier!.Unvan : null,
                        ["borclu"] = request.Cari.Unvan ?? string.Empty,
                        ["banka"] = request.BankaAdi ?? string.Empty,
                        ["tutar"] = request.Amount,
                        ["islem_tarihi"] = tarihIso,
                        ["vade_tarihi"] = tarihIso,
                        ["aciklama"] = request.Description ?? string.Empty,
                        ["mali_yil"] = maliYil
                    };
                }
                else if (!hasSupplier && selectedAccount != null)
                {
                    if (targetIsKasa)
                    {
                        kasaHareket = new Dictionary<string, object?>
                        {
                            ["uuid"] = Guid.NewGuid().ToString(),
                            ["kasa_id"] = selectedAccount.Id > 0 ? selectedAccount.Id : 1,
                            ["kasa_uuid"] = selectedAccount.Uuid,
                            ["cari_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                            ["cari_uuid"] = cariUuid,
                            ["cari_unvan"] = request.Cari.Unvan ?? string.Empty,
                            ["evrak_no"] = evrakNo,
                            ["islem_turu"] = txType,
                            ["giren"] = isCollection ? request.Amount : 0m,
                            ["cikan"] = isCollection ? 0m : request.Amount,
                            ["tutar"] = request.Amount,
                            ["aciklama"] = request.Description ?? string.Empty,
                            ["ref_id"] = refId,
                            ["tarih"] = tarihIso,
                            ["mali_yil"] = maliYil
                        };
                    }
                    else
                    {
                        bankaHareket = BuildBankaHareket(selectedAccount, request, cariUuid, evrakNo, refId, tarihIso, maliYil, isCollection, txType);
                    }
                }
            }

            var rpcPayload = new Dictionary<string, object?>
            {
                ["p_tenant_id"] = _client.CurrentTenantId,
                ["p_idempotency_key"] = Guid.NewGuid().ToString("N"),
                ["p_ref_id"] = refId,
                ["p_deleted_uuids"] = deletedUuids.ToArray(),
                ["p_cari_hareket"] = cariHareket,
                ["p_supplier_hareket"] = supplierHareket,
                ["p_kasa_hareket"] = kasaHareket,
                ["p_supplier_kasa_hareket"] = supplierKasaHareket,
                ["p_banka_hareket"] = bankaHareket,
                ["p_kredi_karti"] = kkPayload,
                ["p_eft"] = eftPayload,
                ["p_cek"] = cekPayload
            };

            var res = await _client.RpcAsync(
                "api_save_financial_transaction",
                new { payload = rpcPayload },
                idempotentRetry: true,
                invalidateTables: FinancialTables).ConfigureAwait(false);

            bool ok = SupabaseDataClient.GetBool(res, "success", false);
            if (ok && supplierKasaHareket != null)
            {
                int kasaCount = 0;
                if (res.ValueKind == JsonValueKind.Object &&
                    res.TryGetProperty("kasa_hareket_ids", out var kArr) &&
                    kArr.ValueKind == JsonValueKind.Array)
                {
                    kasaCount = kArr.GetArrayLength();
                }

                // Geriye dönük uyumluluk: Eski SQL fonksiyonu p_supplier_kasa_hareket alanını işlemediyse tamamla
                if (kasaCount < 2)
                {
                    await _client.InsertAsync("kasa_hareketler", supplierKasaHareket, upsert: true, onConflict: "uuid").ConfigureAwait(false);
                    _client.InvalidateCache("kasalar", "kasa_hareketler");
                }
            }

            return ok;
        }

        public async Task<bool> DeleteTransactionAsync(CariHareket hareket)
        {
            if (hareket == null) return false;

            var deletedUuids = new List<string>();
            AddUuidStringIfValid(hareket.Uuid, deletedUuids);
            if (!string.IsNullOrWhiteSpace(hareket.RefId) || !string.IsNullOrWhiteSpace(hareket.EvrakNo))
            {
                await CollectRelatedFinancialUuidsAsync(hareket.RefId, hareket.EvrakNo, deletedUuids).ConfigureAwait(false);
            }

            var res = await _client.RpcAsync(
                "api_delete_financial_transaction",
                new
                {
                    p_tenant_id = _client.CurrentTenantId,
                    p_ref_id = string.IsNullOrWhiteSpace(hareket.RefId) ? null : hareket.RefId,
                    p_deleted_uuids = deletedUuids.ToArray()
                },
                idempotentRetry: true,
                invalidateTables: FinancialTables).ConfigureAwait(false);

            return SupabaseDataClient.GetBool(res, "success", true);
        }

        private async Task CollectRelatedFinancialUuidsAsync(string? refId, string? evrakNo, List<string> target)
        {
            var refKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            if (!string.IsNullOrWhiteSpace(refId))
            {
                string trimmed = refId.Trim();
                string baseRef = trimmed.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && trimmed.Length > 4
                    ? trimmed[..^4]
                    : trimmed;
                refKeys.Add(baseRef);
                refKeys.Add(baseRef + "-SUP");

                if (baseRef.StartsWith("cek-", StringComparison.OrdinalIgnoreCase) && baseRef.Length > 4)
                {
                    AddUuidStringIfValid(baseRef[4..], target);
                }
                else if (baseRef.StartsWith("senet-", StringComparison.OrdinalIgnoreCase) && baseRef.Length > 6)
                {
                    AddUuidStringIfValid(baseRef[6..], target);
                }
                else if (baseRef.StartsWith("FIN-", StringComparison.OrdinalIgnoreCase) && baseRef.Length > 4)
                {
                    AddUuidStringIfValid(baseRef[4..], target);
                }
            }

            var evrakKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            if (!string.IsNullOrWhiteSpace(evrakNo))
            {
                string trimmedEv = evrakNo.Trim();
                string baseEv = trimmedEv.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && trimmedEv.Length > 4
                    ? trimmedEv[..^4]
                    : trimmedEv;
                evrakKeys.Add(baseEv);
                evrakKeys.Add(baseEv + "-SUP");
            }

            var movementConds = new List<string>();
            foreach (var r in refKeys) movementConds.Add($"ref_id.eq.{Uri.EscapeDataString(r)}");
            foreach (var e in evrakKeys) movementConds.Add($"evrak_no.eq.{Uri.EscapeDataString(e)}");

            if (movementConds.Count > 0)
            {
                string mFilter = $"or=({string.Join(",", movementConds)})";
                await Task.WhenAll(
                    QueryAndCollectUuidsAsync("cari_hareketler", mFilter, target),
                    QueryAndCollectUuidsAsync("kasa_hareketler", mFilter, target),
                    QueryAndCollectUuidsAsync("banka_hareketler", mFilter, target)
                ).ConfigureAwait(false);
            }

            var allSearchKeys = new HashSet<string>(refKeys, StringComparer.OrdinalIgnoreCase);
            foreach (var e in evrakKeys) allSearchKeys.Add(e);

            if (allSearchKeys.Count > 0)
            {
                var kkConds = allSearchKeys.Select(k => $"onay_kodu.eq.{Uri.EscapeDataString(k)}").ToList();
                var eftConds = new List<string>();
                foreach (var k in allSearchKeys)
                {
                    eftConds.Add($"evrak_no.eq.{Uri.EscapeDataString(k)}");
                    eftConds.Add($"dekont_no.eq.{Uri.EscapeDataString(k)}");
                }
                var cekConds = new List<string>();
                var senetConds = new List<string>();
                foreach (var k in allSearchKeys)
                {
                    cekConds.Add($"portfoy_no.eq.{Uri.EscapeDataString(k)}");
                    cekConds.Add($"cek_no.eq.{Uri.EscapeDataString(k)}");
                    cekConds.Add($"seri_no.eq.{Uri.EscapeDataString(k)}");
                    senetConds.Add($"portfoy_no.eq.{Uri.EscapeDataString(k)}");
                    senetConds.Add($"senet_no.eq.{Uri.EscapeDataString(k)}");
                }

                await Task.WhenAll(
                    QueryAndCollectUuidsAsync("kredi_karti_islemler", $"or=({string.Join(",", kkConds)})", target),
                    QueryAndCollectUuidsAsync("eft_islemler", $"or=({string.Join(",", eftConds)})", target),
                    QueryAndCollectUuidsAsync("cekler", $"or=({string.Join(",", cekConds)})", target),
                    QueryAndCollectUuidsAsync("senetler", $"or=({string.Join(",", senetConds)})", target)
                ).ConfigureAwait(false);
            }
        }

        private async Task QueryAndCollectUuidsAsync(string table, string filter, List<string> target)
        {
            try
            {
                var rows = await _client.QueryRawAsync(table, filter, select: "uuid").ConfigureAwait(false);
                if (rows == null) return;
                foreach (var r in rows) AddUuidIfValid(r, target);
            }
            catch
            {
                // Opsiyonel/kısmi test mock'larında eksik tablo veya sorgu desteği varsa ana akışı kesme
            }
        }

        private static void AddUuidStringIfValid(string? u, List<string> list)
        {
            if (!string.IsNullOrWhiteSpace(u) && !list.Contains(u, StringComparer.OrdinalIgnoreCase))
            {
                list.Add(u);
            }
        }

        private static void AddUuidIfValid(JsonElement el, List<string> list)
        {
            AddUuidStringIfValid(SupabaseDataClient.GetString(el, "uuid"), list);
        }

        private static Dictionary<string, object?> BuildBankaHareket(
            BankaKart banka,
            FinancialTransactionRequest request,
            string? cariUuid,
            string evrakNo,
            string refId,
            string tarihIso,
            int maliYil,
            bool isCollection,
            string txType)
        {
            return new Dictionary<string, object?>
            {
                ["uuid"] = Guid.NewGuid().ToString(),
                ["banka_id"] = banka.Id > 0 ? banka.Id : null,
                ["banka_uuid"] = string.IsNullOrWhiteSpace(banka.Uuid) ? null : banka.Uuid,
                ["cari_id"] = request.Cari.Id > 0 ? request.Cari.Id : null,
                ["cari_uuid"] = cariUuid,
                ["cari_unvan"] = request.Cari.Unvan ?? string.Empty,
                ["evrak_no"] = evrakNo,
                ["islem_turu"] = txType,
                ["giren"] = isCollection ? request.Amount : 0m,
                ["cikan"] = isCollection ? 0m : request.Amount,
                ["yatan"] = isCollection ? request.Amount : 0m,
                ["ceken"] = isCollection ? 0m : request.Amount,
                ["tutar"] = request.Amount,
                ["aciklama"] = request.Description ?? string.Empty,
                ["ref_id"] = refId,
                ["tarih"] = tarihIso,
                ["mali_yil"] = maliYil
            };
        }

        private static string GetPrefix(string txType, string method)
            => ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.GetTransactionPrefix(txType, method);

        private static string ToIsoUtc(DateTime dt)
        {
            if (dt.Year < 1900) return DateTime.UtcNow.ToString("o");
            return dt.Kind switch
            {
                DateTimeKind.Utc => dt.ToString("o"),
                DateTimeKind.Local => dt.ToUniversalTime().ToString("o"),
                _ => DateTime.SpecifyKind(dt, DateTimeKind.Local).ToUniversalTime().ToString("o")
            };
        }
    }
}
