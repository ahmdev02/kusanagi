import AppKit
import SwiftUI
import Carbon.HIToolbox

struct Item: Codable, Hashable { var kind: String; var name: String; var detail: String
  var id: String { kind + "|" + detail + "|" + name } }
struct Pintasan: Codable { var tombol: UInt32; var mod: UInt32; var teks: String; var item: Item; var isian: String }
struct Reply: Codable { var ok: Bool; var data: [Item]; var msg: String }
struct BridgeInfo: Codable { var port: Int; var token: String }

let dataDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Kusanagi")
let premiereID = "com.adobe.PremierePro"
func isPremiere(_ a: NSRunningApplication?) -> Bool { a?.bundleIdentifier?.hasPrefix(premiereID) ?? false }

enum Bridge {
  static func call(_ cmd: String, _ body: [String: Any] = [:]) async -> Reply {
    func fail(_ m: String) -> Reply { Reply(ok: false, data: [], msg: m) }
    guard let d = try? Data(contentsOf: dataDir.appendingPathComponent("bridge.json")),
          let b = try? JSONDecoder().decode(BridgeInfo.self, from: d) else { return fail("Premiere belum siap") }
    var r = URLRequest(url: URL(string: "http://127.0.0.1:\(b.port)/\(cmd)")!, timeoutInterval: 30)
    r.httpMethod = "POST"; r.setValue(b.token, forHTTPHeaderField: "X-Kusanagi-Token")
    r.httpBody = try? JSONSerialization.data(withJSONObject: body)
    guard let (out, _) = try? await URLSession.shared.data(for: r) else { return fail("Premiere tidak menjawab. Coba lagi sebentar") }
    return (try? JSONDecoder().decode(Reply.self, from: out)) ?? fail("Jawaban Premiere tidak terbaca")
  }
}

@MainActor final class Model: ObservableObject {
  @Published var query = "" { didSet { if query != oldValue { search() } } }
  @Published var results: [Item] = []
  @Published var sel = 0
  @Published var note = ""
  @Published var buka = 0          // naik tiap bar dipanggil, memicu animasi hunus
  @Published var hunus: CGFloat = 1
  private var all: [(item: Item, low: String, det: String)] = []
  private var used: [String: Int] = (UserDefaults.standard.dictionary(forKey: "used") as? [String: Int]) ?? [:]
  var frames = 0
  var arg: [String: Any]? = nil                 // angka yang diketik, mis. "scale +10" atau "+20"
  @Published var induk: Item? = nil             // submenu milik item ini
  @Published var rekam: Item? = nil             // menunggu tombol untuk hotkey item ini
  @Published var pintasan: [Pintasan] = []
  var ukur: () -> Void = {}
  static let baris: CGFloat = 42, kepala: CGFloat = 92, kaki: CGFloat = 34
  var tinggi: CGFloat {
    if rekam != nil { return Model.kepala + 56 }
    if results.isEmpty { return query.isEmpty && note.isEmpty ? Model.kepala : Model.kepala + 56 }
    return Model.kepala + CGFloat(min(results.count, 8)) * Model.baris + 10 + Model.kaki }
  func hotkey(_ i: Item) -> String? { pintasan.first { $0.item == i }?.teks }
  func bukaMenu() {
    guard induk == nil, let i = results[safe: sel], i.kind != "save", i.kind != "playhead" else { return }
    var m: [Item] = []
    if i.kind.hasSuffix("trans") { m = [("m:awal", "Di awal klip"), ("m:akhir", "Di akhir klip"), ("m:dua", "Di awal dan akhir klip")].map { Item(kind: $0.0, name: $0.1, detail: "") } }
    m.append(Item(kind: "m:hotkey", name: hotkey(i) == nil ? "Pasang hotkey" : "Ganti hotkey (\(hotkey(i)!))", detail: ""))
    if hotkey(i) != nil { m.append(Item(kind: "m:lepas", name: "Lepas hotkey", detail: "")) }
    induk = i; results = m; sel = 0; ukur()
  }
  func tutupMenu() { guard let i = induk else { return }; search(); sel = results.firstIndex(of: i) ?? 0; ukur() }
  func terbaru() { results = all.filter { used[$0.item.id] != nil || $0.item.kind == "jurus" }.sorted { (used[$0.item.id] ?? 0, $1.low) > (used[$1.item.id] ?? 0, $0.low) }.prefix(8).map { $0.item }; sel = 0; ukur() }

  func refresh() async {
    let r = await Bridge.call("catalog")
    if r.ok { all = r.data.map { ($0, $0.name.lowercased(), $0.detail.lowercased()) }; note = "" } else if all.isEmpty { note = r.msg }
    if induk == nil, rekam == nil, !query.isEmpty { let s = sel; search(); sel = min(s, max(results.count - 1, 0)) } else { ukur() }
  }
  func search() {
    sel = 0; frames = 0; arg = nil; induk = nil; rekam = nil; defer { ukur() }
    let q = query.lowercased().trimmingCharacters(in: .whitespaces)
    if q.isEmpty { results = []; return }
    if q.hasPrefix("simpan "), !q.hasPrefix("simpan versi") {
      results = [Item(kind: "save", name: String(query.trimmingCharacters(in: .whitespaces).dropFirst(7)).trimmingCharacters(in: .whitespaces), detail: "Simpan efek klip terpilih jadi jurus")]; return
    }
    if let a = Model.waktu(q) { arg = a.0; results = [Item(kind: "playhead", name: a.1, detail: "")]; return }
    var words = q.split(separator: " ").map(String.init), nums: [Double] = [], rel = false
    let full = words   // angka di belakang: frame transisi, atau isian perintah
    while words.count > 1, let w = words.last, let n = Double(w.replacingOccurrences(of: ",", with: ".")) { nums.insert(n, at: 0); rel = rel || w.hasPrefix("+"); words.removeLast() }
    if nums.count == 1, nums[0] > 0, nums[0] < 1000, !rel { frames = Int(nums[0]) }
    if !nums.isEmpty { arg = ["v": nums, "rel": rel] }
    var hits: [(Item, Int)] = []
    for e in all {
      let k = e.item.kind, angka = k == "vtrans" || k == "atrans" || k == "isian"
      if var s = score(angka ? words : full, e.low, e.det) {
        s += min(used[e.item.id] ?? 0, 20) * 6
        switch k { case "jurus": s += 25; case "perintah": s += 12; case "isian": s += nums.isEmpty ? 12 : 60; case "preset": s -= 15; case "audio", "atrans": s -= 4; default: break }
        if e.low.contains("legacy") || e.low.contains("obsolete") { s -= 8 }
        hits.append((e.item, s))
      }
    }
    results = hits.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.name.count < $1.0.name.count }.prefix(40).map { $0.0 }
  }
  // "+20" / "-10" = geser frame, "1:23:10" = menit:detik:frame
  static func waktu(_ q: String) -> ([String: Any], String)? {
    if let c = q.first, c == "+" || c == "-", let n = Int(q) { return (["v": [n], "rel": true], "Geser playhead \(n > 0 ? "+" : "")\(n) frame") }
    let p = q.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
    if (2...4).contains(p.count), !p.contains(where: { $0 == nil }) { let v = Array(repeating: 0, count: 4 - p.count) + p.map { $0! }
      return (["tc": v, "v": [Int]()], "Playhead ke " + v.map { String(format: "%02d", $0) }.joined(separator: ":")) }
    return nil
  }
  private func score(_ w: [String], _ n: String, _ d: String) -> Int? {
    let q = w.joined(separator: " ")
    if n == q { return 200 }
    if w.count > 1, w.allSatisfy({ $0.count <= 3 }) {   // huruf depan: "z p" -> Zoom Punch
      let kata = n.split(whereSeparator: { !$0.isLetter && !$0.isNumber }); var i = 0
      for k in kata where i < w.count && k.hasPrefix(w[i]) { i += 1 }
      if i == w.count, kata.first?.hasPrefix(w[0]) == true { return 105 - kata.count * 3 }
    }
    var s = n.hasPrefix(q) ? 120 : 0, ok = true
    for x in w {
      if let r = n.range(of: x) { s += (r.lowerBound == n.startIndex || !n[n.index(before: r.lowerBound)].isLetter) ? 40 : 15 }
      else if d.contains(x) { s += 4 } else { ok = false; break }
    }
    if ok { return s / w.count + (n.hasPrefix(q) ? 60 : 0) - min(n.count / 6, 10) }
    let k = q.filter { $0 != " " }; if k.count < 3 { return nil }   // "gblur" -> Gaussian Blur
    var i = k.startIndex; for c in n where i < k.endIndex && c == k[i] { i = k.index(after: i) }
    return i == k.endIndex && n.first == k.first ? 5 - min(n.count / 6, 10) : nil
  }
  func remember(_ i: Item) { used[i.id, default: 0] += 1; UserDefaults.standard.set(used, forKey: "used") }
}

// --- Tema: kaca gelap transparan, bentuk Jepang, warna hanya aksen tipis ---------------------------
extension Color { init(_ h: UInt32) { self.init(red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255) } }
enum Tema {
  static let emas = Color(0xD4AF5F)
  static let garis = Color(0xD8C7A0).opacity(0.32), pilih = Color.white.opacity(0.11)
  static let merah = Color(0xC0463B), kertas = Color(0xF1EDE4), abu = Color(0xB9B4AA)
  static func mincho(_ s: CGFloat, _ w: String = "W6") -> Font { .custom("HiraMinProN-" + w, size: s) }
}
func look(_ k: String) -> (String, String) {
  switch k {
  case "video": return ("効", "Efek")
  case "audio": return ("音", "Audio")
  case "vtrans": return ("移", "Transisi")
  case "atrans": return ("響", "Transisi audio")
  case "preset": return ("型", "Preset")
  case "save": return ("録", "Simpan")
  case "perintah": return ("令", "Perintah")
  case "isian": return ("数", "Perintah")
  case "playhead": return ("時", "Timecode")
  case let m where m.hasPrefix("m:"): return ("選", "")
  default: return ("技", "Jurus") }
}
// Ombak seigaiha, sangat tipis di latar
struct Ombak: View {
  var body: some View { Canvas { c, s in
    let r: CGFloat = 26; var y = s.height + r, row = 0
    while y > -r { var x: CGFloat = row % 2 == 0 ? 0 : r
      while x < s.width + r { for k in [1.0, 0.68, 0.36] { let q = r * k
        c.stroke(Path { $0.addArc(center: CGPoint(x: x, y: y), radius: q, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false) }, with: .color(Tema.emas), lineWidth: 0.7) }; x += r * 2 }
      y -= r / 2 * 1.6; row += 1 } } }
}
// Katana: gagang berlilit, tsuba, bilah dengan garis hamon. `t` = seberapa jauh terhunus (0..1)
struct Katana: View {
  var t: CGFloat
  var body: some View { Canvas { c, s in
    let m = s.height / 2, h: CGFloat = 96, end = h + 12 + (s.width - h - 12) * t
    let grip = Path(roundedRect: CGRect(x: 0, y: m - 4.5, width: h, height: 9), cornerRadius: 3)
    c.fill(grip, with: .color(.black.opacity(0.35))); c.stroke(grip, with: .color(Tema.garis), lineWidth: 0.7)
    c.clip(to: Path(CGRect(x: 0, y: 0, width: s.width, height: s.height)))
    var x: CGFloat = 9
    while x < h - 6 { c.fill(Path { p in p.move(to: CGPoint(x: x - 5, y: m)); p.addLine(to: CGPoint(x: x, y: m - 3.4)); p.addLine(to: CGPoint(x: x + 5, y: m)); p.addLine(to: CGPoint(x: x, y: m + 3.4)); p.closeSubpath() }, with: .color(Tema.emas.opacity(0.45))); x += 12 }
    guard end > h + 24 else { return }
    let blade = Path { p in p.move(to: CGPoint(x: h + 4, y: m - 3)); p.addLine(to: CGPoint(x: end - 16, y: m - 3)); p.addQuadCurve(to: CGPoint(x: end, y: m + 3), control: CGPoint(x: end - 4, y: m - 2)); p.addLine(to: CGPoint(x: h + 4, y: m + 3)); p.closeSubpath() }
    c.fill(blade, with: .linearGradient(Gradient(colors: [.white.opacity(0.18), .white.opacity(0.42), .white.opacity(0.62)]), startPoint: CGPoint(x: 0, y: m - 3), endPoint: CGPoint(x: 0, y: m + 3)))
    c.stroke(Path { p in p.move(to: CGPoint(x: h + 10, y: m + 0.8)); var a = h + 10; while a < end - 22 { p.addQuadCurve(to: CGPoint(x: a + 12, y: m + 0.8), control: CGPoint(x: a + 6, y: m - 0.9)); a += 12 } }, with: .color(.black.opacity(0.35)), lineWidth: 0.6)
    c.fill(Path(roundedRect: CGRect(x: h - 1, y: m - 9, width: 6, height: 18), cornerRadius: 2), with: .color(Tema.emas.opacity(0.7)))
  }.frame(height: 20) }
}
struct Bingkai: View {   // garis emas ganda dengan sudut bertakik
  var body: some View { Canvas { c, s in
    func notch(_ d: CGFloat, _ k: CGFloat) -> Path { Path { p in let w = s.width, h = s.height
      p.move(to: CGPoint(x: d + k, y: d)); p.addLine(to: CGPoint(x: w - d - k, y: d)); p.addLine(to: CGPoint(x: w - d - k, y: d + k)); p.addLine(to: CGPoint(x: w - d, y: d + k))
      p.addLine(to: CGPoint(x: w - d, y: h - d - k)); p.addLine(to: CGPoint(x: w - d - k, y: h - d - k)); p.addLine(to: CGPoint(x: w - d - k, y: h - d)); p.addLine(to: CGPoint(x: d + k, y: h - d))
      p.addLine(to: CGPoint(x: d + k, y: h - d - k)); p.addLine(to: CGPoint(x: d, y: h - d - k)); p.addLine(to: CGPoint(x: d, y: d + k)); p.addLine(to: CGPoint(x: d + k, y: d + k)); p.closeSubpath() } }
    c.stroke(notch(5, 9), with: .color(Tema.garis), lineWidth: 0.8)
    c.stroke(Path(CGRect(x: 0.5, y: 0.5, width: s.width - 1, height: s.height - 1)), with: .color(.white.opacity(0.10)), lineWidth: 1)
  }.allowsHitTesting(false) }
}
struct Latar: View { var body: some View { ZStack {
  Color.black.opacity(0.28); Ombak().opacity(0.045) } } }

struct Bar: View {
  @ObservedObject var m: Model; var run: (Bool) -> Void; var pegang: (Item?) -> Void = { _ in }; var tengah: () -> Void = {}
  @FocusState private var focus: Bool
  @Environment(\.accessibilityReduceMotion) private var diam
  var trans: Bool { (m.induk ?? m.results[safe: m.sel])?.kind.hasSuffix("trans") == true }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 14) {
        ZStack(alignment: .leading) {
          if m.query.isEmpty { Text("KUSANAGI").font(.system(size: 20, weight: .light)).tracking(17).foregroundStyle(Tema.kertas.opacity(0.32)).accessibilityHidden(true) }
          TextField("", text: $m.query).textFieldStyle(.plain).font(.system(size: 21)).foregroundStyle(Tema.kertas).tint(Tema.emas).focused($focus).accessibilityLabel("Cari efek atau perintah")
          if m.query.isEmpty { gagang(Color.clear) }   // bar kosong: seluruh kepala bisa dipegang
        }
        if let i = m.induk { Text(i.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Tema.emas).lineLimit(1) }
        if m.frames > 0, trans { Text("\(m.frames) frame").font(.system(size: 13, weight: .medium)).foregroundStyle(Tema.emas) }
        VStack(spacing: -1) { Text("草"); Text("薙") }.font(Tema.mincho(15)).foregroundStyle(Color(0xE08A7E)).frame(width: 28, height: 42).overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(0xE08A7E).opacity(0.6), lineWidth: 1)).accessibilityHidden(true)
      }.padding(.horizontal, 24).padding(.top, 8).frame(height: 64).background { gagang(Color.clear) }
      gagang(Katana(t: m.hunus).padding(.horizontal, 22).padding(.bottom, 8))
      if let i = m.rekam {
        Text("Tekan kombinasi tombol untuk \u{201C}\(i.name)\u{201D}. Esc batal").font(.system(size: 13)).foregroundStyle(Tema.kertas).frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if !m.results.isEmpty {
        ScrollViewReader { p in ScrollView(showsIndicators: false) { LazyVStack(spacing: 2) {
          ForEach(Array(m.results.enumerated()), id: \.offset) { i, r in row(i, r).id(i).onTapGesture { m.sel = i; run(false) }
            .gesture(DragGesture(minimumDistance: 6).onChanged { _ in if m.induk == nil { pegang(r) } }) }
        }.padding(.horizontal, 16) }.onChange(of: m.sel) { _, v in p.scrollTo(v) } }
        HStack(spacing: 14) {
          if m.induk == nil { Text("↩ pasang"); if trans { Text("⇧↩ di akhir klip") }; Text("→ pilihan lain"); if let k = m.results[safe: m.sel]?.kind, bisaDiseret.contains(k) { Text("seret ke klip") } } else { Text("↩ pilih"); Text("← kembali") }
          Spacer(); Text("esc tutup") }.font(.system(size: 11)).foregroundStyle(Tema.abu).padding(.horizontal, 24).padding(.bottom, 6).frame(height: Model.kaki)
      } else if m.tinggi > Model.kepala {
        Text(m.note.isEmpty ? "Tidak ada yang cocok" : m.note).font(.system(size: 13)).foregroundStyle(Tema.abu).frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }.frame(width: 560, height: m.tinggi, alignment: .top).background(Latar()).overlay(Bingkai()).onAppear { focus = true }
      .onChange(of: m.buka) { focus = true; if diam { m.hunus = 1 } else { m.hunus = 0; withAnimation(.easeOut(duration: 0.28)) { m.hunus = 1 } } }
  }
  // Bagian yang menggeser bar. Klik dua kali = balik ke posisi awal.
  func gagang(_ v: some View) -> some View {
    v.contentShape(Rectangle()).onTapGesture(count: 2) { tengah() }.gesture(DragGesture(minimumDistance: 3).onChanged { _ in pegang(nil) })
  }
  func row(_ i: Int, _ r: Item) -> some View {
    let (kanji, label) = look(r.kind), on = i == m.sel
    return HStack(spacing: 12) {
      Text(kanji).font(Tema.mincho(15)).foregroundStyle(on ? Tema.emas : Tema.kertas.opacity(0.7)).frame(width: 26, height: 26)
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(on ? Tema.emas.opacity(0.7) : Tema.garis, lineWidth: 0.8))
      VStack(alignment: .leading, spacing: 1) {
        Text(r.name).font(.system(size: 14, weight: .medium)).lineLimit(1).foregroundStyle(Tema.kertas)
        if !r.detail.isEmpty { Text(r.detail).font(.system(size: 11)).foregroundStyle(on ? Tema.kertas.opacity(0.85) : Tema.abu).lineLimit(1).truncationMode(.head) }
      }
      Spacer(); if let h = m.hotkey(r) { Text(h).font(.system(size: 11, weight: .medium)).foregroundStyle(Tema.emas) }; Text(label).font(.system(size: 11)).foregroundStyle(on ? Tema.kertas.opacity(0.9) : Tema.abu)
    }.padding(.horizontal, 10).frame(height: 40)
      .background { if on { Tema.pilih.overlay(alignment: .leading) { Rectangle().fill(Tema.merah).frame(width: 2) } } }.contentShape(Rectangle())
  }
}
extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

let bisaDiseret: Set<String> = ["video", "audio", "preset", "jurus"]
final class KeyPanel: NSPanel { override var canBecomeKey: Bool { true } }
func makePanel(_ v: some View, _ size: NSSize) -> KeyPanel {
  let p = KeyPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  p.level = .floating; p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true; p.hidesOnDeactivate = false
  p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; p.appearance = NSAppearance(named: .darkAqua)
  let fx = NSVisualEffectView(frame: NSRect(origin: .zero, size: size)); fx.material = .hudWindow; fx.state = .active; fx.blendingMode = .behindWindow
  fx.wantsLayer = true; fx.layer?.cornerRadius = 4; fx.layer?.masksToBounds = true
  let h = NSHostingView(rootView: v); h.frame = fx.bounds; h.autoresizingMask = [.width, .height]; fx.addSubview(h); p.contentView = fx
  return p
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let m = Model(); var panel: KeyPanel!; var toast: KeyPanel?; var hot: [EventHotKeyRef] = []; var busy = false; var atas: CGFloat = 0
  enum Seret { case bar(NSPoint), efek(Item) }   // bar: jarak kursor ke pojok jendela
  var seret: Seret?; var hantu: KeyPanel?
  func applicationDidFinishLaunching(_ n: Notification) {
    panel = makePanel(Bar(m: m, run: { [weak self] e in self?.run(e) }, pegang: { [weak self] i in self?.pegang(i) }, tengah: { [weak self] in self?.keTengah() }), NSSize(width: 560, height: Model.kepala)); panel.delegate = self
    m.ukur = { [weak self] in self?.sesuaikan() }; muatPintasan()
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, e, _ in
      var id = EventHotKeyID(); GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id); let n = Int(id.id)
      MainActor.assumeIsolated { let d = NSApp.delegate as? Delegate; if n == 1 { d?.toggle() } else { d?.pintas(n - 2) } }; return noErr }, 1, &spec, nil, nil)
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in MainActor.assumeIsolated { self?.key(e) ?? false } ? nil : e }
    NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] e in
      MainActor.assumeIsolated { if e.type == .leftMouseUp { self?.lepas() } else { self?.ikuti() } }; return e }
    let c = NSWorkspace.shared.notificationCenter
    c.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
      let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication; let on = isPremiere(a)
      MainActor.assumeIsolated { self?.hotkey(on); if !on { self?.batalSeret() } } }
    c.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { n in
      if isPremiere(n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication) { MainActor.assumeIsolated { NSApp.terminate(nil) } } }
    hotkey(isPremiere(NSWorkspace.shared.frontmostApplication))
    let a = CommandLine.arguments
    Task { await m.refresh(); if a.count > 3, a[1] == "--foto" { snapshot(a[2], a[3]) } else if a.count > 2, a[1] == "--uji" { uji(a[2]) } }
  }
  // setelan.json {"hotkey": "option+space"}; dibaca ulang tiap Premiere maju ke depan.
  func shortcut() -> (UInt32, UInt32, String) {
    let f = dataDir.appendingPathComponent("setelan.json"), d = (try? Data(contentsOf: f)) ?? Data()
    let s = ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["hotkey"] as? String ?? "option+space"
    var mods = 0, code = kVK_Space
    let keys = ["space": kVK_Space, "f": kVK_ANSI_F, "e": kVK_ANSI_E, "k": kVK_ANSI_K, "`": kVK_ANSI_Grave, "tab": kVK_Tab]
    for x in s.lowercased().split(separator: "+").map(String.init) {
      switch x { case "option", "alt": mods |= optionKey; case "control", "ctrl": mods |= controlKey; case "shift": mods |= shiftKey; case "command", "cmd": mods |= cmdKey
      default: code = keys[x] ?? code } }
    return (UInt32(code), UInt32(mods == 0 ? optionKey : mods), s)
  }
  // Hotkey hanya diambil alih selama Premiere ada di depan.
  func hotkey(_ on: Bool) {
    if on, hot.isEmpty {
      muatPintasan(); let (code, mods, name) = shortcut()
      for (n, k) in ([(code, mods, name)] + m.pintasan.map { ($0.tombol, $0.mod, $0.teks) }).enumerated() {
        var ref: EventHotKeyRef?
        let s = RegisterEventHotKey(k.0, k.1, EventHotKeyID(signature: 0x4B53_4E47, id: UInt32(n + 1)), GetApplicationEventTarget(), 0, &ref)
        if s == noErr, let ref { hot.append(ref) } else { say(k.2 + " tidak bisa dipakai, ganti kombinasinya", false) }
      }
    } else if !on { hot.forEach { UnregisterEventHotKey($0) }; hot = [] }
  }
  var setelan: URL { dataDir.appendingPathComponent("setelan.json") }
  func isiSetelan() -> [String: Any] { ((try? JSONSerialization.jsonObject(with: (try? Data(contentsOf: setelan)) ?? Data())) as? [String: Any]) ?? [:] }
  func muatPintasan() {
    guard let a = isiSetelan()["pintasan"], let d = try? JSONSerialization.data(withJSONObject: a) else { m.pintasan = []; return }
    m.pintasan = (try? JSONDecoder().decode([Pintasan].self, from: d)) ?? []
  }
  func simpanPintasan(_ p: [Pintasan]) {
    var s = isiSetelan(); guard let d = try? JSONEncoder().encode(p), let a = try? JSONSerialization.jsonObject(with: d) else { return }
    s["pintasan"] = a; if let o = try? JSONSerialization.data(withJSONObject: s, options: [.prettyPrinted, .sortedKeys]) { try? o.write(to: setelan, options: .atomic) }
    hotkey(false); hotkey(true)
  }
  func pintas(_ n: Int) { guard let p = m.pintasan[safe: n] else { return }; m.query = p.isian; let a = m.arg, f = m.frames; m.query = ""; jalankan(p.item, frames: f, arg: a, tepi: nil) }
  func rekam(_ e: NSEvent, _ i: Item) {
    let f = e.modifierFlags; var mod = 0, teks = ""
    if f.contains(.control) { mod |= controlKey; teks += "⌃" }; if f.contains(.option) { mod |= optionKey; teks += "⌥" }
    if f.contains(.shift) { mod |= shiftKey; teks += "⇧" }; if f.contains(.command) { mod |= cmdKey; teks += "⌘" }
    guard mod & (controlKey | optionKey | cmdKey) != 0 else { say("Pakai Control, Option, atau Command supaya tidak bentrok saat mengetik", false); return }
    let nama = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥"][Int(e.keyCode)] ?? (e.charactersIgnoringModifiers ?? "?").uppercased()
    var p = m.pintasan.filter { $0.item != i && !($0.tombol == UInt32(e.keyCode) && $0.mod == UInt32(mod)) }
    p.append(Pintasan(tombol: UInt32(e.keyCode), mod: UInt32(mod), teks: teks + nama, item: i, isian: i.kind == "isian" || i.kind.hasSuffix("trans") ? m.query : ""))
    panel.orderOut(nil); simpanPintasan(p); say("\(teks + nama) = \(i.name)", true)
  }
  func sesuaikan() { guard let panel else { return }; var f = panel.frame; let h = m.tinggi; f.origin.y = atas - h
    if let s = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: f.midX, y: atas - 1)) }) { f.origin.y = max(f.origin.y, s.visibleFrame.minY) }   // bar di bawah layar: daftar terdorong naik
    f.size = NSSize(width: 560, height: h); panel.setFrame(f, display: true) }
  func toggle() {
    if panel.isVisible { batalSeret(); return }
    m.query = ""; m.search(); m.buka += 1
    let scr = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!, f = scr.visibleFrame
    taruh(f); panel.alphaValue = 1; panel.makeKeyAndOrderFront(nil)
    Task { await m.refresh() }
  }
  // Posisi bar disimpan sebagai pecahan layar supaya tetap pas di monitor lain.
  func taruh(_ f: NSRect) {
    let p = (UserDefaults.standard.array(forKey: "posisi") as? [Double]).flatMap { $0.count == 2 ? $0 : nil } ?? [0.5, 0.74]
    let x = min(max(f.minX + f.width * p[0] - 280, f.minX), f.maxX - 560)
    atas = min(max(f.minY + f.height * p[1], f.minY + Model.kepala), f.maxY)
    panel.setFrameOrigin(NSPoint(x: x, y: atas - Model.kepala)); sesuaikan()
  }
  func keTengah() { UserDefaults.standard.removeObject(forKey: "posisi"); if let f = panel.screen?.visibleFrame { taruh(f) } }

  // --- Seret: nil = geser bar, Item = bawa efek ke klip di timeline ---
  func pegang(_ i: Item?) {
    guard seret == nil, !busy, panel.isVisible, NSEvent.pressedMouseButtons & 1 == 1 else { return }
    let k = NSEvent.mouseLocation
    guard let i else { seret = .bar(NSPoint(x: k.x - panel.frame.minX, y: k.y - panel.frame.minY)); return }
    guard bisaDiseret.contains(i.kind) else { panel.orderOut(nil); say("Yang bisa diseret: efek, preset, dan jurus. Yang lain pakai Enter", false); return }
    // Menaruh efek perlu mengeklik klip di Premiere, dan macOS mewajibkan izin untuk itu.
    guard AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) else {
      panel.orderOut(nil); say("Nyalakan Kusanagi di System Settings, Privacy & Security, Accessibility. Lalu coba seret lagi", false); return }
    seret = .efek(i); panel.alphaValue = 0.0
    let v = HStack(spacing: 8) { Text(look(i.kind).0).font(Tema.mincho(14)).foregroundStyle(Tema.emas); Text(i.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Tema.kertas).lineLimit(1) }.padding(.horizontal, 14).frame(height: 34)
    let w = min(NSHostingView(rootView: v.fixedSize()).fittingSize.width, 320)
    let p = makePanel(ZStack { Latar(); v }.overlay(Rectangle().strokeBorder(Tema.garis, lineWidth: 1)), NSSize(width: w, height: 34))
    p.ignoresMouseEvents = true; hantu = p; ikuti(); p.orderFrontRegardless()
  }
  func ikuti() {
    let k = NSEvent.mouseLocation
    switch seret {
    case .bar(let d)?: panel.setFrameOrigin(NSPoint(x: k.x - d.x, y: k.y - d.y)); atas = panel.frame.maxY
    case .efek?: hantu?.setFrameOrigin(NSPoint(x: k.x + 14, y: k.y - 44))
    case nil: break }
  }
  func batalSeret() { seret = nil; hantu?.orderOut(nil); hantu = nil; panel.orderOut(nil) }
  func lepas() {
    guard let s = seret else { return }
    if case .efek(let i) = s { let t = CGEvent(source: nil)?.location; batalSeret(); if let t { jatuhkan(i, t) }; return }
    seret = nil; atas = panel.frame.maxY
    guard let f = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.visibleFrame else { return }
    UserDefaults.standard.set([Double((panel.frame.midX - f.minX) / f.width), Double((atas - f.minY) / f.height)], forKey: "posisi"); taruh(f)
  }
  // Jendela biasa paling depan di titik itu harus milik Premiere.
  func diPremiere(_ t: CGPoint) -> Bool {
    let L = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in L where (w[kCGWindowOwnerPID as String] as? Int32) != getpid() {
      guard (w[kCGWindowLayer as String] as? Int) == 0, let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.contains(t) else { continue }
      return isPremiere(NSRunningApplication(processIdentifier: w[kCGWindowOwnerPID as String] as? Int32 ?? 0))
    }
    return false
  }
  // Premiere tidak memberi tahu klip apa di bawah kursor: kosongkan pilihan, klik titiknya, lalu lihat klip mana yang terpilih.
  func jatuhkan(_ i: Item, _ t: CGPoint) {
    guard !busy else { return }
    guard diPremiere(t) else { say("Lepas efeknya di atas klip di timeline Premiere", false); return }
    busy = true
    Task {
      let a = await Bridge.call("seretSiap"); guard a.ok else { busy = false; say(a.msg, false); return }
      for k in [CGEventType.leftMouseDown, .leftMouseUp] {
        let e = CGEvent(mouseEventSource: nil, mouseType: k, mouseCursorPosition: t, mouseButton: .left); e?.flags = []; e?.post(tap: .cghidEventTap)
        try? await Task.sleep(nanoseconds: 60_000_000)
      }
      var r = Reply(ok: false, data: [], msg: "")
      for n in 1...6 { try? await Task.sleep(nanoseconds: 100_000_000); r = await Bridge.call("seretCek", ["akhir": n == 6]); if r.ok || !r.msg.hasPrefix("Tidak ada klip") { break } }
      busy = false
      if r.ok { jalankan(i, frames: 0, arg: nil, tepi: nil) } else { say(r.msg, false) }
    }
  }
  func windowDidResignKey(_ n: Notification) { batalSeret() }
  func key(_ e: NSEvent) -> Bool {
    guard panel.isKeyWindow else { return false }
    if case .efek? = seret { if Int(e.keyCode) == kVK_Escape { batalSeret() }; return true }
    if let i = m.rekam { if Int(e.keyCode) == kVK_Escape { m.tutupMenu(); m.search() } else { rekam(e, i) }; return true }
    let ujung = (panel.firstResponder as? NSTextView).map { $0.selectedRange().location == ($0.string as NSString).length } ?? true
    switch Int(e.keyCode) {
    case kVK_RightArrow where ujung && m.induk == nil && !m.results.isEmpty: m.bukaMenu(); return true
    case kVK_LeftArrow where m.induk != nil: m.tutupMenu(); return true
    case kVK_DownArrow where m.query.isEmpty && m.results.isEmpty: m.terbaru(); return true
    case kVK_Escape where m.induk != nil: m.tutupMenu(); return true
    case kVK_DownArrow: m.sel = min(m.sel + 1, max(m.results.count - 1, 0)); return true
    case kVK_UpArrow: m.sel = max(m.sel - 1, 0); return true
    case kVK_Return, kVK_ANSI_KeypadEnter: run(e.modifierFlags.contains(.shift)); return true
    case kVK_Escape: panel.orderOut(nil); return true
    default: return false }
  }
  func run(_ end: Bool) {
    guard !busy, let i = m.results[safe: m.sel] else { return }
    if i.kind == "save", i.name.isEmpty { return }
    if let p = m.induk {
      switch i.kind {
      case "m:hotkey": m.rekam = p; m.ukur(); return
      case "m:lepas": panel.orderOut(nil); simpanPintasan(m.pintasan.filter { $0.item != p }); say("Hotkey \(p.name) dilepas", true); return
      default: jalankan(p, frames: m.frames, arg: m.arg, tepi: String(i.kind.dropFirst(2))); return }
    }
    jalankan(i, frames: m.frames, arg: m.arg, tepi: end ? "akhir1" : nil)
  }
  func jalankan(_ i: Item, frames: Int, arg: [String: Any]?, tepi: String?) {
    guard !busy else { return }; busy = true; panel.orderOut(nil)
    var b: [String: Any] = ["kind": i.kind, "name": i.name, "detail": i.detail, "frames": frames]
    if let arg, i.kind == "isian" || i.kind == "playhead" { b["arg"] = arg }
    if tepi == "akhir1" { b["end"] = true } else if let tepi { b["tepi"] = tepi }
    Task {
      let r = i.kind == "save" ? await Bridge.call("save", ["name": i.name]) : await Bridge.call("apply", b)
      busy = false; if r.ok, i.kind != "save", i.kind != "playhead" { m.remember(i) }
      if i.kind != "playhead" || !r.ok { say(i.kind == "save" || !r.ok ? r.msg : i.name + ": " + r.msg, r.ok) }
      if i.kind == "save" { await m.refresh() }
    }
  }
  func say(_ t: String, _ ok: Bool) {
    toast?.orderOut(nil)
    let v = HStack(spacing: 8) { Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(ok ? Tema.emas : Color(0xFF6B4A)); Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(Tema.kertas).lineLimit(2) }.padding(.horizontal, 18).frame(maxWidth: 520).frame(minHeight: 44).fixedSize(horizontal: false, vertical: true)
    let size = NSHostingView(rootView: v.fixedSize()).fittingSize, w = min(size.width, 520), p = makePanel(ZStack { Latar(); v }.overlay(Rectangle().strokeBorder(Tema.garis, lineWidth: 1)), NSSize(width: w, height: size.width > 520 ? 58 : 44))
    p.ignoresMouseEvents = true; let f = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!).visibleFrame
    p.setFrameOrigin(NSPoint(x: f.midX - w / 2, y: f.minY + 90)); p.orderFrontRegardless(); toast = p
    DispatchQueue.main.asyncAfter(deadline: .now() + (ok ? 1.8 : 4.5)) { p.orderOut(nil) }
  }
  // Uji: buka bar, ketik teks huruf demi huruf, Enter; lewat jalur event yang sama dengan keyboard.
  func uji(_ q: String) {
    toggle(); var d = 0.6
    func tekan(_ s: String, _ code: Int) { DispatchQueue.main.asyncAfter(deadline: .now() + d) { [self] in
      if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: UInt16(code)) { NSApp.sendEvent(e) } }; d += 0.06 }
    for c in q { tekan(String(c), c == " " ? kVK_Space : 200) }
    d += 0.3; DispatchQueue.main.asyncAfter(deadline: .now() + d) { [self] in print("ketikan: \(m.query) | teratas: \(m.results.first?.name ?? "-") | fokus: \(panel.isKeyWindow)") }
    d += 0.1; tekan("\r", kVK_Return); DispatchQueue.main.asyncAfter(deadline: .now() + d + 2.5) { [self] in print("terpakai: \(UserDefaults.standard.dictionary(forKey: "used") ?? [:]) | bar tertutup: \(!panel.isVisible)"); NSApp.terminate(nil) }
  }
  func snapshot(_ q: String, _ out: String) {
    atas = 700; m.query = q.replacingOccurrences(of: ">", with: ""); if q.hasSuffix(">") { m.bukaMenu() }; panel.orderFrontRegardless(); sesuaikan()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { let v = self.panel.contentView!, r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
      try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out)); NSApp.terminate(nil) }
  }
}
MainActor.assumeIsolated {
  let app = NSApplication.shared, del = Delegate(); app.delegate = del; app.setActivationPolicy(.accessory)
  withExtendedLifetime(del) { app.run() }
}
