import SwiftUI

private struct SiparisStrictInsertPayload: Encodable {
    let id: Int
    let siparis_no: String
    let siparis_turu: String?
    let cari_id: Int?
    let cari_unvan: String?
    let tarih: String
    let teslim_tarihi: String?
    let ara_toplam: Double
    let kdv_toplam: Double
    let genel_toplam: Double
    let durum: String
    let aciklama: String?
    let tenant_id: String
    let uuid: String
    let version: Int
}

private struct SiparisDetayStrictInsertPayload: Encodable {
    let id: Int
    let siparis_id: Int
    let stok_id: Int?
    let stok_adi: String?
    let miktar: Double
    let birim: String
    let birim_fiyat: Double
    let kdv_orani: Double
    let toplam_tutar: Double
    let tenant_id: String
    let uuid: String
    let version: Int
}

public struct SiparisFormView: View {
    @Environment(\.dismiss) private var dismiss
    public var editingSiparis: Siparis?
    public var initialKalemler: [SiparisKalem]?
    public var onSave: ((Siparis) -> Void)?
    
    @State private var siparisNo: String = "MBL-SIP-\(Int.random(in: 100000...999999))"
    @State private var siparisTuruSelection: String = "Satış Siparişi" // "Satış Siparişi" (ALINAN) | "Alış Siparişi" (VERILEN)
    @State private var durum: String = "Bekliyor"
    @State private var oncelik: String = "Orta"
    @State private var odemeBilgisi: String = ""
    @State private var tarihStr: String = ""
    @State private var teslimatTarihiStr: String = ""
    @State private var baglantiEvrakNo: String = ""
    @State private var pdfNotlar: String = ""
    @State private var aciklama: String = ""
    
    // Cari
    @State private var cariUnvan: String = ""
    @State private var cariId: String? = nil
    
    // Items
    @State private var kalemler: [SiparisKalem] = []
    @State private var didPrefill: Bool = false
    @State private var isLoadingKalemler: Bool = false
    
    // Overlays & Pickers
    @State private var showCariPicker: Bool = false
    @State private var showStokPicker: Bool = false
    @State private var isSaving: Bool = false
    @State private var errorMessage: String? = nil
    
    private let birimler = ["Adet", "Kg", "Mt", "M2"]
    
    private var decimalNumberFormatter: NumberFormatter {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.allowsFloats = true
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 4
        return f
    }
    
    private var resolvedSiparisTuruCode: String {
        siparisTuruSelection.localizedCaseInsensitiveContains("alış") || siparisTuruSelection.localizedCaseInsensitiveContains("alis") || siparisTuruSelection == "VERILEN" ? "VERILEN" : "ALINAN"
    }
    
    public init(
        editingSiparis: Siparis? = nil,
        initialKalemler: [SiparisKalem]? = nil,
        onSave: ((Siparis) -> Void)? = nil
    ) {
        self.editingSiparis = editingSiparis
        self.initialKalemler = initialKalemler
        self.onSave = onSave
    }
    
    public var araToplam: Double {
        kalemler.reduce(0.0) { $0 + ($1.miktar * $1.birimFiyat) }
    }
    
    public var kdvToplami: Double {
        kalemler.reduce(0.0) { $0 + ($1.miktar * $1.birimFiyat * ($1.kdvOrani / 100.0)) }
    }
    
    public var genelToplam: Double {
        araToplam + kdvToplami
    }
    
    public var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 16) {
                        headerSection
                        
                        if let err = errorMessage {
                            errorBanner(err)
                        }
                        
                        siparisTuruSection
                        cariCardSection
                        siparisNoAndDurumSection
                        oncelikAndOdemeSection
                        datesSection
                        docsSection
                        kalemlerSection
                        aciklamaSection
                        summarySection
                        saveButtonSection
                    }
                }
            }
            .navigationBarHidden(true)
            .scrollDismissesKeyboard(.interactively)
            .enableSwipeBack()
            .keyboardDismissToolbar(buttonTitle: "Bitti")
            .hideKeyboardOnTap()
            .onAppear {
                prefillIfNeeded()
            }
            .task {
                if let s = editingSiparis, kalemler.isEmpty {
                    isLoadingKalemler = true
                    let fetched: [SiparisKalem] = (try? await SupabaseService.shared.fetch(
                        from: "siparis_detaylar",
                        filters: ["siparis_id": "eq.\(s.id)"],
                        applyTenantFilter: true
                    )) ?? []
                    await MainActor.run {
                        if self.kalemler.isEmpty && !fetched.isEmpty {
                            self.kalemler = fetched
                        }
                        self.isLoadingKalemler = false
                    }
                }
            }
            .sheet(isPresented: $showCariPicker) {
                CariPickerSheet { c in
                    self.cariId = c.id
                    self.cariUnvan = c.unvan
                }
                .enableSwipeBack()
            }
            .sheet(isPresented: $showStokPicker) {
                StokPickerSheet { s in
                    let newKalem = SiparisKalem(
                        stokId: s.id,
                        stokKodu: s.stokKodu,
                        stokAdi: s.stokAdi,
                        miktar: 1.0,
                        birim: s.birim,
                        birimFiyat: s.satisFiyati,
                        kdvOrani: s.kdvOrani
                    )
                    kalemler.append(newKalem)
                }
                .enableSwipeBack()
            }
        }
    }
    
    // MARK: - Modular Sections
    @ViewBuilder
    private var headerSection: some View {
        HStack {
            Text(editingSiparis != nil ? "Siparişi Düzenle" : "Yeni Sipariş Oluştur")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(8)
            }
        }
        .padding(.horizontal)
        .padding(.top, 12)
    }
    
    @ViewBuilder
    private func errorBanner(_ err: String) -> some View {
        Text(err)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color.red.opacity(0.15))
            .cornerRadius(8)
            .padding(.horizontal)
    }
    
    @ViewBuilder
    private var siparisTuruSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("SİPARİŞ TÜRÜ")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(hex: "94A3B8"))
            HStack(spacing: 8) {
                ForEach(["Satış Siparişi", "Alış Siparişi"], id: \.self) { t in
                    let isSel = siparisTuruSelection == t
                    Button {
                        siparisTuruSelection = t
                    } label: {
                        Text(t)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(isSel ? (t == "Satış Siparişi" ? Color(hex: "10B981") : Color(hex: "D97706")) : Color(hex: "1F2937"))
                            .cornerRadius(10)
                    }
                }
            }
        }
        .padding(.horizontal)
    }

    @ViewBuilder
    private var cariCardSection: some View {
        Button {
            showCariPicker = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color(hex: "0061FF"))
                Text(cariUnvan.isEmpty ? "Cari Kart Seçin *" : cariUnvan)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundColor(Color(hex: "64748B"))
            }
            .padding(14)
            .background(Color(hex: "121216"))
            .cornerRadius(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var siparisNoAndDurumSection: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("SİPARİŞ NO")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "94A3B8"))
                TextField("Sipariş No", text: $siparisNo)
                    .padding(12)
                    .background(Color(hex: "121216"))
                    .cornerRadius(10)
                    .foregroundColor(.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .frame(maxWidth: .infinity)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("DURUM")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "94A3B8"))
                HStack(spacing: 4) {
                    ForEach(["Bekliyor", "Tamamlandı", "İptal"], id: \.self) { st in
                        let isSel = durum.caseInsensitiveCompare(st) == .orderedSame ||
                            (st == "Bekliyor" && durum.uppercased() == "BEKLIYOR") ||
                            (st == "Tamamlandı" && durum.uppercased() == "TAMAMLANDI") ||
                            (st == "İptal" && (durum.uppercased() == "IPTAL" || durum.uppercased() == "İPTAL"))
                        Button {
                            durum = st
                        } label: {
                            Text(st)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(isSel ? .white : Color(hex: "94A3B8"))
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                                .background(isSel ? Color(hex: "0061FF") : Color.white.opacity(0.04))
                                .cornerRadius(8)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var oncelikAndOdemeSection: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("ÖNCELİK")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "94A3B8"))
                HStack(spacing: 4) {
                    ForEach(["Düşük", "Orta", "Yüksek"], id: \.self) { p in
                        Button {
                            oncelik = p
                        } label: {
                            Text(p)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(oncelik == p ? .white : Color(hex: "94A3B8"))
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                                .background(oncelik == p ? Color(hex: "0061FF") : Color.white.opacity(0.04))
                                .cornerRadius(8)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("ÖDEME BİLGİSİ")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "94A3B8"))
                TextField("Peşin, Vade vb.", text: $odemeBilgisi)
                    .padding(12)
                    .background(Color(hex: "121216"))
                    .cornerRadius(10)
                    .foregroundColor(.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var datesSection: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("SİPARİŞ TARİHİ")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "94A3B8"))
                TextField("YYYY-MM-DD", text: $tarihStr)
                    .padding(12)
                    .background(Color(hex: "121216"))
                    .cornerRadius(10)
                    .foregroundColor(.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .frame(maxWidth: .infinity)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("TESLİMAT TARİHİ")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "94A3B8"))
                TextField("YYYY-MM-DD", text: $teslimatTarihiStr)
                    .padding(12)
                    .background(Color(hex: "121216"))
                    .cornerRadius(10)
                    .foregroundColor(.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var docsSection: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("BAĞLANTI EVRAK NO")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "94A3B8"))
                TextField("Teklif No vb.", text: $baglantiEvrakNo)
                    .padding(12)
                    .background(Color(hex: "121216"))
                    .cornerRadius(10)
                    .foregroundColor(.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .frame(maxWidth: .infinity)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("PDF ÖZEL NOTLAR")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(hex: "94A3B8"))
                TextField("Belgede çıkacak not...", text: $pdfNotlar)
                    .padding(12)
                    .background(Color(hex: "121216"))
                    .cornerRadius(10)
                    .foregroundColor(.white)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var kalemlerSection: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Sipariş Kalemleri")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button {
                    showStokPicker = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("Kalem Ekle")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(hex: "00FF87"))
                }
            }
            
            if isLoadingKalemler && kalemler.isEmpty {
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if kalemler.isEmpty {
                Text("Henüz kalem eklenmedi.")
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: "64748B"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .background(Color(hex: "141414"))
                    .cornerRadius(12)
            } else {
                ForEach(kalemler.indices, id: \.self) { index in
                    siparisKalemCard(index: index)
                }
            }
        }
        .padding(14)
        .background(Color(hex: "161616"))
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private func siparisKalemCard(index: Int) -> some View {
        let item = kalemler[index]
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(item.stokAdi)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                Spacer()
                Button {
                    kalemler.remove(at: index)
                    HardwareService.shared.hapticWarning()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15))
                        .foregroundColor(Color(hex: "EF4444"))
                        .padding(4)
                }
            }
            .padding(.bottom, 4)
            .overlay(Divider().background(Color.white.opacity(0.06)), alignment: .bottom)
            
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("MİKTAR")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color(hex: "94A3B8"))
                    HStack(spacing: 2) {
                        TextField("Miktar", value: Binding(
                            get: { kalemler[index].miktar },
                            set: { kalemler[index].miktar = $0 }
                        ), formatter: decimalNumberFormatter)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 7)
                        .foregroundColor(.white)
                        
                        Menu {
                            ForEach(birimler, id: \.self) { b in
                                Button(b) { kalemler[index].birim = b }
                            }
                        } label: {
                            HStack(spacing: 2) {
                                Text(item.birim ?? "Adet")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(Color(hex: "94A3B8"))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8))
                                    .foregroundColor(Color(hex: "94A3B8"))
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.06))
                            .cornerRadius(6)
                        }
                    }
                    .background(Color(hex: "2A2A2A"))
                    .cornerRadius(8)
                }
                .frame(maxWidth: .infinity)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("BİRİM FİYATI")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color(hex: "94A3B8"))
                    TextField("Fiyat", value: Binding(
                        get: { kalemler[index].birimFiyat },
                        set: { kalemler[index].birimFiyat = $0 }
                    ), formatter: decimalNumberFormatter)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(Color(hex: "2A2A2A"))
                    .foregroundColor(.white)
                    .cornerRadius(8)
                }
                .frame(maxWidth: .infinity)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("KDV")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color(hex: "94A3B8"))
                    Menu {
                        ForEach([0.0, 1.0, 10.0, 20.0], id: \.self) { rate in
                            Button("%\(Int(rate))") { kalemler[index].kdvOrani = rate }
                        }
                    } label: {
                        HStack(spacing: 2) {
                            Text("%\(Int(item.kdvOrani))")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(Color(hex: "10B981"))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8))
                                .foregroundColor(Color(hex: "10B981"))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.06))
                        .cornerRadius(8)
                    }
                }
                .frame(width: 60)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("KALEM AÇIKLAMASI (OPSİYONEL)")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Color(hex: "94A3B8"))
                TextField("Kalem hakkında not...", text: Binding(
                    get: { kalemler[index].aciklama ?? "" },
                    set: { kalemler[index].aciklama = $0 }
                ))
                .font(.system(size: 11))
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color(hex: "2A2A2A"))
                .foregroundColor(.white)
                .cornerRadius(8)
            }
            
            HStack {
                Spacer()
                let rowTotal = item.miktar * item.birimFiyat
                Text("Satır Tutarı: \(AppFormatters.money(rowTotal))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(hex: "00FF87"))
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.03))
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }


    @ViewBuilder
    private var aciklamaSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("AÇIKLAMA")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(hex: "94A3B8"))
            TextField("Sipariş hakkında not...", text: $aciklama, axis: .vertical)
                .lineLimit(3...5)
                .padding(12)
                .background(Color(hex: "121216"))
                .cornerRadius(10)
                .foregroundColor(.white)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var summarySection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Ara Toplam:")
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: "94A3B8"))
                Spacer()
                Text(AppFormatters.money(araToplam))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
            }
            HStack {
                Text("KDV Toplamı:")
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: "94A3B8"))
                Spacer()
                Text(AppFormatters.money(kdvToplami))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
            }
            Divider().background(Color.white.opacity(0.1))
            HStack {
                Text("Genel Toplam:")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text(AppFormatters.money(genelToplam))
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundColor(Color(hex: "00FF87"))
            }
        }
        .padding(16)
        .background(Color(hex: "121216"))
        .cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var saveButtonSection: some View {
        Button {
            handleSave()
        } label: {
            HStack(spacing: 8) {
                if isSaving {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "square.and.arrow.down.fill")
                    Text(editingSiparis != nil ? "Değişiklikleri Kaydet" : "Siparişi Kaydet")
                }
            }
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Color(hex: "0061FF"))
            .cornerRadius(12)
        }
        .disabled(isSaving)
        .padding(.horizontal)
        .padding(.bottom, 30)
    }
    
    private func prefillIfNeeded() {
        guard !didPrefill else { return }
        didPrefill = true
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        if let s = editingSiparis {
            siparisNo = s.siparisNo
            let isAlis = s.siparisTuru.uppercased() == "VERILEN" ||
                s.siparisTuru.localizedCaseInsensitiveContains("alış") ||
                s.siparisTuru.localizedCaseInsensitiveContains("alis")
            siparisTuruSelection = isAlis ? "Alış Siparişi" : "Satış Siparişi"
            durum = s.durum
            oncelik = (s.oncelik?.isEmpty == false ? s.oncelik! : "Orta")
            odemeBilgisi = s.odemeBilgisi ?? ""
            baglantiEvrakNo = s.baglantiEvrakNo ?? ""
            pdfNotlar = s.pdfNotlar ?? ""
            tarihStr = String(s.tarih.prefix(10))
            teslimatTarihiStr = String((s.teslimTarihi ?? s.tarih).prefix(10))
            aciklama = s.aciklama ?? ""
            cariId = s.cariId
            cariUnvan = s.cariUnvan ?? ""
            if let initK = initialKalemler ?? s.kalemler, !initK.isEmpty {
                kalemler = initK
            }
        } else {
            tarihStr = formatter.string(from: Date())
            let deliveryDate = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
            teslimatTarihiStr = formatter.string(from: deliveryDate)
        }
    }

    private func handleSave() {
        if cariUnvan.isEmpty {
            errorMessage = "Lütfen bir cari kart seçiniz."
            return
        }
        if kalemler.isEmpty {
            errorMessage = "Lütfen en az bir kalem ekleyiniz."
            return
        }
        
        isSaving = true
        errorMessage = nil
        
        let isEditing = editingSiparis != nil
        let existingUuid = editingSiparis?.syncGuid?.trimmingCharacters(in: .whitespacesAndNewlines)
        let sipUuid: String
        if let ex = existingUuid, !ex.isEmpty {
            sipUuid = ex
        } else if let s = editingSiparis, Int(s.id) == nil, !s.id.isEmpty {
            sipUuid = s.id
        } else {
            sipUuid = UUID().uuidString.lowercased()
        }
        let tenantId = SupabaseService.shared.tenantId
        let cIdInt = cariId != nil ? Int(cariId!) : nil
        let activeYearInt = Int(SupabaseService.shared.activeFiscalYear) ?? Calendar.current.component(.year, from: Date())
        let targetMaliYil = editingSiparis?.maliYil ?? activeYearInt
        let trimmedNo = siparisNo.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalSiparisNo: String
        if isEditing {
            finalSiparisNo = trimmedNo
        } else {
            finalSiparisNo = (trimmedNo.hasPrefix("MBL-") || trimmedNo.hasPrefix("MB-")) ? trimmedNo : "MBL-\(trimmedNo)"
        }
        let turCode = resolvedSiparisTuruCode
        let iskontoToplamVal = editingSiparis?.iskontoToplami ?? 0.0

        let newSip = Siparis(
            id: editingSiparis?.id ?? sipUuid,
            siparisNo: finalSiparisNo,
            siparisTuru: turCode,
            cariId: cIdInt != nil ? cariId : editingSiparis?.cariId,
            cariUnvan: cariUnvan,
            tarih: tarihStr,
            teslimTarihi: teslimatTarihiStr,
            araToplam: araToplam,
            kdvToplami: kdvToplami,
            iskontoToplami: iskontoToplamVal,
            iskontoOrani: editingSiparis?.iskontoOrani,
            genelToplam: genelToplam,
            durum: durum,
            aciklama: aciklama,
            oncelik: oncelik,
            odemeBilgisi: odemeBilgisi,
            baglantiEvrakNo: baglantiEvrakNo,
            pdfNotlar: pdfNotlar,
            maliYil: targetMaliYil,
            kalemler: kalemler,
            syncGuid: sipUuid,
            tenantId: tenantId
        )

        var rpcPayload: [String: Any] = [
            "uuid": sipUuid,
            "tenant_id": tenantId,
            "idempotency_key": "swift-sip-\(UUID().uuidString.lowercased())",
            "siparis_no": finalSiparisNo,
            "siparis_turu": turCode,
            "tur": siparisTuruSelection,
            "cari_unvan": cariUnvan,
            "tarih": tarihStr,
            "teslim_tarihi": teslimatTarihiStr,
            "oncelik": oncelik,
            "odeme_bilgisi": odemeBilgisi,
            "baglanti_evrak_no": baglantiEvrakNo,
            "pdf_notlar": pdfNotlar,
            "ara_toplam": araToplam,
            "iskonto_toplam": iskontoToplamVal,
            "iskonto_toplami": iskontoToplamVal,
            "kdv_toplam": kdvToplami,
            "genel_toplam": genelToplam,
            "durum": durum,
            "aciklama": aciklama,
            "mali_yil": targetMaliYil,
            "detaylar": kalemler.map { it -> [String: Any] in
                var d: [String: Any] = [
                    "uuid": UUID().uuidString.lowercased(),
                    "stok_kodu": it.stokKodu ?? "",
                    "stok_adi": it.stokAdi,
                    "miktar": it.miktar,
                    "birim": it.birim ?? "Adet",
                    "birim_fiyat": it.birimFiyat,
                    "kdv_orani": it.kdvOrani,
                    "iskonto_orani": it.iskontoOrani ?? 0.0,
                    "iskonto_tutari": it.iskontoTutari ?? 0.0,
                    "tutar": it.tutar,
                    "toplam_tutar": it.tutar,
                    "aciklama": it.aciklama ?? ""
                ]
                if let intStok = it.stokId.flatMap({ Int($0) }) { d["stok_id"] = intStok }
                return d
            }
        ]
        if let existingId = editingSiparis.flatMap({ Int($0.id) }), existingId > 0 {
            rpcPayload["id"] = existingId
        }
        if let cid = cIdInt { rpcPayload["cari_id"] = cid }

        Task {
            do {
                let res = try await SupabaseService.shared.rpcRaw(
                    function: "save_siparis_atomic",
                    params: ["p_payload": rpcPayload]
                )
                if let ok = res["success"] as? Bool, !ok {
                    throw NSError(domain: "SiparisForm", code: 500, userInfo: [NSLocalizedDescriptionKey: (res["message"] as? String) ?? "Sipariş kaydedilemedi."])
                }
                var savedSip = newSip
                if let sid = res["siparis_id"] { savedSip.id = String(describing: sid) }

                await MainActor.run {
                    HardwareService.shared.hapticSuccess()
                    onSave?(savedSip)
                    isSaving = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Sipariş kaydedilemedi: \(error.localizedDescription)"
                    isSaving = false
                }
            }
        }
    }
}