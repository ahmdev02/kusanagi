// Kusanagi untuk Windows: bar pencari efek (WPF). Padanan app/main.swift di Mac.
// Dirakit di PC pemakai oleh client/bridge.js memakai csc.exe bawaan Windows, jadi HANYA boleh memakai C# 5.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;
using WF = System.Windows.Forms;

class Item {
  public string kind = "", name = "", detail = "";
  public Item() { }
  public Item(string k, string n, string d) { kind = k; name = n; detail = d; }
  public string Id { get { return kind + "|" + detail + "|" + name; } }
  public Dictionary<string, object> Peta() { return new Dictionary<string, object> { { "kind", kind }, { "name", name }, { "detail", detail } }; }
}
class Pintasan { public uint tombol, mod; public string teks = "", isian = ""; public Item item = new Item(); }
class Reply { public bool ok; public string msg = ""; public List<Item> data = new List<Item>(); }

static class Data {
  public static readonly string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Kusanagi");
  public static JavaScriptSerializer Json() { return new JavaScriptSerializer { MaxJsonLength = int.MaxValue }; }
  public static Dictionary<string, object> Baca(string f) {
    try { return Json().Deserialize<Dictionary<string, object>>(File.ReadAllText(Path.Combine(Dir, f), Encoding.UTF8)) ?? new Dictionary<string, object>(); }
    catch (Exception) { return new Dictionary<string, object>(); }
  }
  public static void Tulis(string f, object o) { try { File.WriteAllText(Path.Combine(Dir, f), Json().Serialize(o), new UTF8Encoding(false)); } catch (Exception) { } }
  public static string Teks(Dictionary<string, object> d, string k) { object v; return d != null && d.TryGetValue(k, out v) && v != null ? Convert.ToString(v, CultureInfo.InvariantCulture) : ""; }
}

static class Bridge {
  public static Task<Reply> Call(string cmd, Dictionary<string, object> body) { return Task.Run(() => Kirim(cmd, body)); }
  static Reply Gagal(string m) { return new Reply { ok = false, msg = m }; }
  static Reply Kirim(string cmd, Dictionary<string, object> body) {
    var b = Data.Baca("bridge.json"); string port = Data.Teks(b, "port"), token = Data.Teks(b, "token");
    if (port == "" || token == "") return Gagal("Premiere belum siap");
    try {
      var r = (HttpWebRequest)WebRequest.Create("http://127.0.0.1:" + port + "/" + cmd);
      r.Method = "POST"; r.Proxy = null; r.Timeout = 30000; r.ReadWriteTimeout = 30000; r.ContentType = "application/json"; r.Headers["X-Kusanagi-Token"] = token;
      r.ServicePoint.Expect100Continue = false;
      var isi = Encoding.UTF8.GetBytes(Data.Json().Serialize(body ?? new Dictionary<string, object>()));
      using (var s = r.GetRequestStream()) s.Write(isi, 0, isi.Length);
      using (var w = r.GetResponse()) using (var s = new StreamReader(w.GetResponseStream(), Encoding.UTF8)) return Data.Json().Deserialize<Reply>(s.ReadToEnd()) ?? Gagal("Jawaban Premiere tidak terbaca");
    } catch (WebException) { return Gagal("Premiere tidak menjawab. Coba lagi sebentar"); }
    catch (Exception) { return Gagal("Jawaban Premiere tidak terbaca"); }
  }
}

static class Win {
  public delegate void WinEventProc(IntPtr hook, uint ev, IntPtr hwnd, int obj, int child, uint thread, uint time);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
  [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern IntPtr SetWinEventHook(uint a, uint b, IntPtr m, WinEventProc p, uint pid, uint th, uint flags);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
  public static bool Premiere(IntPtr h) {
    if (h == IntPtr.Zero) return false;
    uint pid; GetWindowThreadProcessId(h, out pid);
    try { using (var p = Process.GetProcessById((int)pid)) return NamaPremiere(p.ProcessName); } catch (Exception) { return false; }
  }
  public static bool NamaPremiere(string n) { return n.StartsWith("Adobe Premiere", StringComparison.OrdinalIgnoreCase) && n.IndexOf("Elements", StringComparison.OrdinalIgnoreCase) < 0; }
}

static class Tema {
  public static Brush W(uint h, double a) { var b = new SolidColorBrush(Color.FromArgb((byte)Math.Round(a * 255), (byte)(h >> 16), (byte)(h >> 8), (byte)h)); b.Freeze(); return b; }
  public static readonly Brush Emas = W(0xD4AF5F, 1), Garis = W(0xD8C7A0, 0.32), Pilih = W(0xFFFFFF, 0.11), Merah = W(0xC0463B, 1), Kertas = W(0xF1EDE4, 1), Abu = W(0xB9B4AA, 1), Stempel = W(0xE08A7E, 1), Latar = W(0x26262A, 0.96);
  public static readonly FontFamily Huruf = new FontFamily("Segoe UI"), Mincho = new FontFamily("Yu Mincho, MS Mincho, Yu Gothic");
  public static TextBlock T(string s, double size, Brush b) { return new TextBlock { Text = s, FontSize = size, Foreground = b, FontFamily = Huruf, VerticalAlignment = VerticalAlignment.Center, TextTrimming = TextTrimming.CharacterEllipsis }; }
  public static TextBlock K(string s, double size, Brush b) { var t = T(s, size, b); t.FontFamily = Mincho; t.HorizontalAlignment = HorizontalAlignment.Center; t.TextAlignment = TextAlignment.Center; return t; }
  public static string[] Look(string k) {
    switch (k) {
      case "video": return new[] { "効", "Efek" };
      case "audio": return new[] { "音", "Audio" };
      case "vtrans": return new[] { "移", "Transisi" };
      case "atrans": return new[] { "響", "Transisi audio" };
      case "preset": return new[] { "型", "Preset" };
      case "save": return new[] { "録", "Simpan" };
      case "perintah": return new[] { "令", "Perintah" };
      case "isian": return new[] { "数", "Perintah" };
      case "playhead": return new[] { "時", "Timecode" };
      default: return k.StartsWith("m:") ? new[] { "選", "" } : new[] { "技", "Jurus" };
    }
  }
}

class Katana : FrameworkElement {
  public Katana() { Height = 20; }
  protected override void OnRender(DrawingContext c) {
    double m = ActualHeight / 2, h = 96, e = ActualWidth; if (e < h + 40) return;
    c.DrawRectangle(Brushes.Transparent, null, new Rect(0, 0, ActualWidth, ActualHeight));   // supaya seluruh strip bisa dipegang
    c.DrawRoundedRectangle(Tema.W(0, 0.35), new Pen(Tema.Garis, 0.7), new Rect(0, m - 4.5, h, 9), 3, 3);
    for (double x = 9; x < h - 6; x += 12) c.DrawGeometry(Tema.W(0xD4AF5F, 0.45), null, Geometry.Parse(string.Format(CultureInfo.InvariantCulture, "M{0},{1} L{2},{3} L{4},{1} L{2},{5} Z", x - 5, m, x, m - 3.4, x + 5, m + 3.4)));
    var g = new LinearGradientBrush(Color.FromArgb(46, 255, 255, 255), Color.FromArgb(158, 255, 255, 255), 90);
    c.DrawGeometry(g, null, Geometry.Parse(string.Format(CultureInfo.InvariantCulture, "M{0},{1} L{2},{1} Q{3},{4} {5},{6} L{0},{6} Z", h + 4, m - 3, e - 16, e - 4, m - 2, e, m + 3)));
    c.DrawRoundedRectangle(Tema.W(0xD4AF5F, 0.7), null, new Rect(h - 1, m - 9, 6, 18), 2, 2);
  }
}
class Bingkai : FrameworkElement {
  public Bingkai() { IsHitTestVisible = false; }
  protected override void OnRender(DrawingContext c) {
    double w = ActualWidth, h = ActualHeight, d = 5, k = 9; if (w < 40 || h < 40) return;
    var p = new[] { new Point(d + k, d), new Point(w - d - k, d), new Point(w - d - k, d + k), new Point(w - d, d + k), new Point(w - d, h - d - k), new Point(w - d - k, h - d - k), new Point(w - d - k, h - d), new Point(d + k, h - d), new Point(d + k, h - d - k), new Point(d, h - d - k), new Point(d, d + k), new Point(d + k, d + k) };
    var g = new StreamGeometry(); using (var x = g.Open()) { x.BeginFigure(p[0], false, true); x.PolyLineTo(p.Skip(1).ToList(), true, false); }
    c.DrawGeometry(null, new Pen(Tema.Garis, 0.8), g);
    c.DrawRectangle(null, new Pen(Tema.W(0xFFFFFF, 0.10), 1), new Rect(0.5, 0.5, w - 1, h - 1));
  }
}

class Model {
  class Entri { public Item item; public string low, det; }
  List<Entri> all = new List<Entri>();
  public Dictionary<string, int> Used = new Dictionary<string, int>();
  public string Query = "", Note = "";
  public List<Item> Results = new List<Item>();
  public int Sel, Frames;
  public Dictionary<string, object> Arg;
  public Item Induk, Rekam;
  public List<Pintasan> Pintas = new List<Pintasan>();
  public Item Kini { get { return Sel >= 0 && Sel < Results.Count ? Results[Sel] : null; } }
  int Pakai(Item i) { int n; return Used.TryGetValue(i.Id, out n) ? n : 0; }
  public string Hotkey(Item i) { var p = Pintas.FirstOrDefault(x => x.item.Id == i.Id); return p == null ? null : p.teks; }

  public void BukaMenu() {
    var i = Kini; if (Induk != null || i == null || i.kind == "save" || i.kind == "playhead") return;
    var m = new List<Item>();
    if (i.kind.EndsWith("trans")) { m.Add(new Item("m:awal", "Di awal klip", "")); m.Add(new Item("m:akhir", "Di akhir klip", "")); m.Add(new Item("m:dua", "Di awal dan akhir klip", "")); }
    var h = Hotkey(i); m.Add(new Item("m:hotkey", h == null ? "Pasang hotkey" : "Ganti hotkey (" + h + ")", ""));
    if (h != null) m.Add(new Item("m:lepas", "Lepas hotkey", ""));
    Induk = i; Results = m; Sel = 0;
  }
  public void TutupMenu() { var i = Induk; if (i == null) return; Search(); Sel = Math.Max(0, Results.FindIndex(x => x.Id == i.Id)); }
  public void Terbaru() { Results = all.Where(e => Used.ContainsKey(e.item.Id) || e.item.kind == "jurus").OrderByDescending(e => Pakai(e.item)).ThenBy(e => e.low, StringComparer.Ordinal).Take(8).Select(e => e.item).ToList(); Sel = 0; }
  public void Katalog(Reply r) {
    if (r.ok) { all = r.data.Select(i => new Entri { item = i, low = i.name.ToLowerInvariant(), det = i.detail.ToLowerInvariant() }).ToList(); Note = ""; }
    else if (all.Count == 0) Note = r.msg;
    if (Induk == null && Rekam == null && Query != "") { int s = Sel; Search(); Sel = Math.Min(s, Math.Max(Results.Count - 1, 0)); }
  }
  static bool Angka(string w, out double n) { return double.TryParse(w.Replace(',', '.'), NumberStyles.AllowLeadingSign | NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out n); }
  public void Search() {
    Sel = 0; Frames = 0; Arg = null; Induk = null; Rekam = null; Results = new List<Item>();
    string asli = Query.Trim(), q = asli.ToLowerInvariant(); if (q == "") return;
    if (q.StartsWith("simpan ") && !q.StartsWith("simpan versi")) { Results.Add(new Item("save", asli.Substring(7).Trim(), "Simpan efek klip terpilih jadi jurus")); return; }
    if (Waktu(q)) return;
    var full = q.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries).ToList(); var words = full.ToList(); var nums = new List<double>(); bool rel = false; double n;
    while (words.Count > 1 && Angka(words[words.Count - 1], out n)) { nums.Insert(0, n); rel = rel || words[words.Count - 1].StartsWith("+"); words.RemoveAt(words.Count - 1); }
    if (nums.Count == 1 && nums[0] > 0 && nums[0] < 1000 && !rel) Frames = (int)nums[0];
    if (nums.Count > 0) Arg = new Dictionary<string, object> { { "v", nums }, { "rel", rel } };
    var hits = new List<KeyValuePair<Item, int>>();
    foreach (var e in all) {
      string k = e.item.kind; bool angka = k == "vtrans" || k == "atrans" || k == "isian";
      int? sk = Score(angka ? words : full, e.low, e.det); if (sk == null) continue;
      int s = sk.Value + Math.Min(Pakai(e.item), 20) * 6;
      switch (k) { case "jurus": s += 25; break; case "perintah": s += 12; break; case "isian": s += nums.Count == 0 ? 12 : 60; break; case "preset": s -= 15; break; case "audio": case "atrans": s -= 4; break; }
      if (e.low.Contains("legacy") || e.low.Contains("obsolete")) s -= 8;
      hits.Add(new KeyValuePair<Item, int>(e.item, s));
    }
    Results = hits.OrderByDescending(x => x.Value).ThenBy(x => x.Key.name.Length).Take(40).Select(x => x.Key).ToList();
  }
  // "+20" / "-10" = geser frame, "1:23:10" = menit:detik:frame
  bool Waktu(string q) {
    int n;
    if ((q[0] == '+' || q[0] == '-') && int.TryParse(q, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out n)) {
      Arg = new Dictionary<string, object> { { "v", new[] { n } }, { "rel", true } }; Results.Add(new Item("playhead", "Geser playhead " + (n > 0 ? "+" : "") + n + " frame", "")); return true;
    }
    var p = q.Split(':'); if (p.Length < 2 || p.Length > 4) return false;
    var v = new List<int>(); foreach (var x in p) { if (!int.TryParse(x, NumberStyles.None, CultureInfo.InvariantCulture, out n)) return false; v.Add(n); }
    while (v.Count < 4) v.Insert(0, 0);
    Arg = new Dictionary<string, object> { { "tc", v }, { "v", new int[0] } }; Results.Add(new Item("playhead", "Playhead ke " + string.Join(":", v.Select(x => x.ToString("00"))), "")); return true;
  }
  static int? Score(List<string> w, string n, string d) {
    string q = string.Join(" ", w); if (n == q) return 200;
    if (w.Count > 1 && w.All(x => x.Length <= 3)) {   // huruf depan: "z p" -> Zoom Punch
      var kata = new string(n.Select(c => char.IsLetterOrDigit(c) ? c : ' ').ToArray()).Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries); int i = 0;
      foreach (var k in kata) if (i < w.Count && k.StartsWith(w[i], StringComparison.Ordinal)) i++;
      if (i == w.Count && kata[0].StartsWith(w[0], StringComparison.Ordinal)) return 105 - kata.Length * 3;
    }
    bool depan = n.StartsWith(q, StringComparison.Ordinal), ok = true; int s = depan ? 120 : 0;
    foreach (var x in w) {
      int r = n.IndexOf(x, StringComparison.Ordinal);
      if (r >= 0) s += r == 0 || !char.IsLetter(n[r - 1]) ? 40 : 15; else if (d.Contains(x)) s += 4; else { ok = false; break; }
    }
    if (ok) return s / w.Count + (depan ? 60 : 0) - Math.Min(n.Length / 6, 10);
    string t = q.Replace(" ", ""); if (t.Length < 3) return null;   // "gblur" -> Gaussian Blur
    int j = 0; foreach (char c in n) if (j < t.Length && c == t[j]) j++;
    return j == t.Length && n.Length > 0 && n[0] == t[0] ? (int?)(5 - Math.Min(n.Length / 6, 10)) : null;
  }
  public void Ingat(Item i) { Used[i.Id] = Pakai(i) + 1; }
}

class Bar : Window {
  const double L = 560, KEPALA = 92, KAKI = 34, BARIS = 42;
  static readonly HashSet<string> BisaDiseret = new HashSet<string> { "video", "audio", "preset", "jurus" };
  readonly Model m = new Model();
  readonly TextBox kotak = new TextBox { Background = Brushes.Transparent, BorderThickness = new Thickness(0), Foreground = Tema.Kertas, CaretBrush = Tema.Emas, FontSize = 21, FontFamily = Tema.Huruf, VerticalAlignment = VerticalAlignment.Center };
  readonly TextBlock contoh = Tema.T("K U S A N A G I", 20, Tema.W(0xF1EDE4, 0.32)), info = Tema.T("", 13, Tema.Emas), kakiKiri = Tema.T("", 11, Tema.Abu), pesan = Tema.T("", 13, Tema.Abu);
  readonly StackPanel daftar = new StackPanel(); readonly ScrollViewer gulung = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Hidden, Margin = new Thickness(16, 0, 16, 10) };
  readonly Grid kepala = new Grid { Height = KEPALA, Background = Brushes.Transparent }, kaki = new Grid { Height = KAKI, Margin = new Thickness(24, 0, 24, 0) };
  Window toast, hantu; IntPtr hwnd, premiere; Win.WinEventProc hook;   // hook disimpan supaya tidak dibuang GC
  readonly List<int> hot = new List<int>(); bool busy, diam; double atas;
  double[] posisi;                         // titik tengah x dan tepi atas bar, sebagai pecahan layar
  Item bawa, calon; bool geser; Point tekan, pegang;

  public Bar() {
    Title = "Kusanagi"; WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent; ShowInTaskbar = false; Topmost = true; ResizeMode = ResizeMode.NoResize;
    WindowStartupLocation = WindowStartupLocation.Manual; Width = L; Height = KEPALA; Left = -10000; Top = -10000; UseLayoutRounding = true;
    var isi = new Grid { Margin = new Thickness(24, 8, 24, 28) };
    isi.ColumnDefinitions.Add(new ColumnDefinition()); isi.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); isi.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
    contoh.IsHitTestVisible = false; info.Margin = new Thickness(14, 0, 0, 0); info.MaxWidth = 200;
    var cap = new Border { Width = 28, Height = 42, Margin = new Thickness(14, 0, 0, 0), CornerRadius = new CornerRadius(3), BorderThickness = new Thickness(1), BorderBrush = Tema.W(0xE08A7E, 0.6), Child = Tema.K("草\n薙", 14, Tema.Stempel) };
    Grid.SetColumn(info, 1); Grid.SetColumn(cap, 2); foreach (UIElement x in new UIElement[] { contoh, kotak, info, cap }) isi.Children.Add(x);
    kepala.Children.Add(isi); kepala.Children.Add(new Katana { VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(22, 0, 22, 8) });
    gulung.Content = daftar; kakiKiri.HorizontalAlignment = HorizontalAlignment.Left; var esc = Tema.T("esc tutup", 11, Tema.Abu); esc.HorizontalAlignment = HorizontalAlignment.Right; kaki.Children.Add(kakiKiri); kaki.Children.Add(esc);
    pesan.HorizontalAlignment = HorizontalAlignment.Center; pesan.Margin = new Thickness(20, 0, 20, 14);
    var dok = new DockPanel(); DockPanel.SetDock(kepala, Dock.Top); DockPanel.SetDock(kaki, Dock.Bottom); dok.Children.Add(kepala); dok.Children.Add(kaki);
    var tengah = new Grid(); tengah.Children.Add(gulung); tengah.Children.Add(pesan); dok.Children.Add(tengah);
    var akar = new Grid(); akar.Children.Add(dok); akar.Children.Add(new Bingkai()); Content = new Border { Background = Tema.Latar, CornerRadius = new CornerRadius(4), Child = akar };

    kotak.TextChanged += (s, e) => { if (diam) return; m.Query = kotak.Text; m.Search(); Gambar(); };
    PreviewKeyDown += Tombol;
    PreviewKeyUp += (s, e) => { if (e.Key == Key.System || e.SystemKey == Key.LeftAlt || e.SystemKey == Key.RightAlt) e.Handled = true; };
    kepala.PreviewMouseLeftButtonDown += (s, e) => {
      if (kotak.IsMouseOver && kotak.Text != "") return;   // ada teks: biarkan kotaknya memilih teks
      if (e.ClickCount == 2) { posisi = null; SimpanPakai(); var r = Layar(); Taruh(r); e.Handled = true; return; }
      geser = true; pegang = Kursor(); pegang.Offset(-Left, -Top); CaptureMouse(); e.Handled = true;
    };
    MouseMove += (s, e) => Ikuti(e);
    MouseLeftButtonUp += (s, e) => Lepas();
    LostMouseCapture += (s, e) => { if (geser) SelesaiGeser(); else if (bawa != null) Batal(); };
    Deactivated += (s, e) => { if (IsVisible && !busy) Batal(); };
  }

  // --- mulai -----------------------------------------------------------------
  protected override void OnSourceInitialized(EventArgs e) {
    base.OnSourceInitialized(e); hwnd = new WindowInteropHelper(this).Handle; HwndSource.FromHwnd(hwnd).AddHook(Pesan);
    Win.SetWindowLong(hwnd, -20, Win.GetWindowLong(hwnd, -20) | 0x80);   // WS_EX_TOOLWINDOW: tidak muncul di Alt+Tab
    var p = Data.Baca("pakai.json"); object v;
    var u = p.TryGetValue("used", out v) ? v as Dictionary<string, object> : null; if (u != null) foreach (var x in u) try { m.Used[x.Key] = Convert.ToInt32(x.Value); } catch (Exception) { }
    var a = p.TryGetValue("posisi", out v) ? v as System.Collections.ArrayList : null; if (a != null && a.Count == 2) try { posisi = new[] { Convert.ToDouble(a[0]), Convert.ToDouble(a[1]) }; } catch (Exception) { }
    MuatPintasan();
    hook = (h, ev, w, o, c, t, tm) => { if (o == 0) Dispatcher.BeginInvoke(new Action(Depan)); }; Win.SetWinEventHook(3, 3, IntPtr.Zero, hook, 0, 0, 0);   // EVENT_SYSTEM_FOREGROUND
    var jam = new DispatcherTimer { Interval = TimeSpan.FromSeconds(3) };
    jam.Tick += (s, x) => { bool ada = false; foreach (var q in Process.GetProcesses()) { ada = ada || Win.NamaPremiere(q.ProcessName); q.Dispose(); } if (!ada) Application.Current.Shutdown(); };
    jam.Start(); Depan(); Segarkan();
  }
  // Hotkey hanya diambil alih selama Premiere (atau bar ini) ada di depan.
  void Depan() {
    var f = Win.GetForegroundWindow();
    if (Win.Premiere(f)) { premiere = f; Hotkey(true); } else if (f != hwnd) Hotkey(false);
  }
  IntPtr Pesan(IntPtr h, int msg, IntPtr w, IntPtr l, ref bool handled) {
    if (msg == 0x0312) { int n = w.ToInt32(); if (n == 1) Toggle(); else Jalan(n - 2); handled = true; }
    if (msg == 0x0112 && (w.ToInt64() & 0xFFF0) == 0xF100) handled = true;   // Alt tidak membuka menu jendela
    return IntPtr.Zero;
  }
  async void Segarkan() { var r = await Bridge.Call("catalog", null); m.Katalog(r); if (IsVisible) Gambar(); }
  void SimpanPakai() { var o = new Dictionary<string, object> { { "used", m.Used } }; if (posisi != null) o["posisi"] = posisi; Data.Tulis("pakai.json", o); }

  // --- hotkey ----------------------------------------------------------------
  static readonly Dictionary<string, uint> Nama = new Dictionary<string, uint> { { "space", 0x20 }, { "tab", 0x09 }, { "`", 0xC0 } };
  void Hotkey(bool on) {
    if (!on) { foreach (int i in hot) Win.UnregisterHotKey(hwnd, i); hot.Clear(); return; }
    if (hot.Count > 0) return;
    string s = Data.Teks(Data.Baca("setelan.json"), "hotkey").ToLowerInvariant(); if (s == "") s = "alt+space";
    uint mod = 0, vk = 0x20, k;
    foreach (var x in s.Split('+')) switch (x.Trim()) {
      case "alt": case "option": mod |= 1; break; case "ctrl": case "control": mod |= 2; break; case "shift": mod |= 4; break;
      default: if (Nama.TryGetValue(x.Trim(), out k)) vk = k; else if (x.Trim().Length == 1 && char.IsLetterOrDigit(x.Trim()[0])) vk = char.ToUpperInvariant(x.Trim()[0]); break;
    }
    Daftarkan(1, mod == 0 ? 1 : mod, vk, s); for (int i = 0; i < m.Pintas.Count; i++) Daftarkan(i + 2, m.Pintas[i].mod, m.Pintas[i].tombol, m.Pintas[i].teks);
  }
  void Daftarkan(int id, uint mod, uint vk, string nama) { if (Win.RegisterHotKey(hwnd, id, mod | 0x4000, vk)) hot.Add(id); else Say(nama + " tidak bisa dipakai, ganti kombinasinya", false); }
  void MuatPintasan() {
    object v; m.Pintas = new List<Pintasan>(); if (!Data.Baca("setelan.json").TryGetValue("pintasan", out v)) return;
    try { m.Pintas = Data.Json().ConvertToType<List<Pintasan>>(v) ?? new List<Pintasan>(); } catch (Exception) { }
  }
  void SimpanPintasan(List<Pintasan> p) {
    var s = Data.Baca("setelan.json"); s["pintasan"] = p.Select(x => new Dictionary<string, object> { { "tombol", x.tombol }, { "mod", x.mod }, { "teks", x.teks }, { "isian", x.isian }, { "item", x.item.Peta() } }).ToList();
    Data.Tulis("setelan.json", s); m.Pintas = p; Hotkey(false); Hotkey(true);
  }
  void Jalan(int n) { if (n < 0 || n >= m.Pintas.Count) return; var p = m.Pintas[n]; m.Query = p.isian; m.Search(); var a = m.Arg; int f = m.Frames; m.Query = ""; m.Search(); Jalankan(p.item, f, a, null); }
  void Rekam(Key k, Item i) {
    if (k == Key.LeftCtrl || k == Key.RightCtrl || k == Key.LeftAlt || k == Key.RightAlt || k == Key.LeftShift || k == Key.RightShift || k == Key.LWin || k == Key.RWin) return;
    var f = Keyboard.Modifiers; uint mod = 0; string t = "";
    if ((f & ModifierKeys.Control) != 0) { mod |= 2; t += "Ctrl+"; } if ((f & ModifierKeys.Alt) != 0) { mod |= 1; t += "Alt+"; } if ((f & ModifierKeys.Shift) != 0) { mod |= 4; t += "Shift+"; }
    if ((mod & 3) == 0) { Say("Pakai Ctrl atau Alt supaya tidak bentrok saat mengetik", false); return; }
    uint vk = (uint)KeyInterop.VirtualKeyFromKey(k); string nama = k >= Key.D0 && k <= Key.D9 ? ((int)(k - Key.D0)).ToString() : k.ToString();
    var p = m.Pintas.Where(x => x.item.Id != i.Id && !(x.tombol == vk && x.mod == mod)).ToList();
    p.Add(new Pintasan { tombol = vk, mod = mod, teks = t + nama, item = i, isian = i.kind == "isian" || i.kind.EndsWith("trans") ? m.Query : "" });
    Sembunyi(); SimpanPintasan(p); Say(t + nama + " = " + i.name, true);
  }

  // --- tampil & posisi -------------------------------------------------------
  double Skala { get { var s = PresentationSource.FromVisual(this); return s != null && s.CompositionTarget != null ? s.CompositionTarget.TransformToDevice.M11 : 1; } }
  Point Kursor() { Win.POINT p; Win.GetCursorPos(out p); double k = Skala; return new Point(p.X / k, p.Y / k); }
  Rect Layar() { var r = WF.Screen.FromPoint(WF.Cursor.Position).WorkingArea; double k = Skala; return new Rect(r.X / k, r.Y / k, r.Width / k, r.Height / k); }
  void Taruh(Rect r) {
    var p = posisi ?? new[] { 0.5, 0.26 };
    Left = Math.Min(Math.Max(r.Left + r.Width * p[0] - L / 2, r.Left), r.Right - L); atas = Math.Min(Math.Max(r.Top + r.Height * p[1], r.Top), r.Bottom - KEPALA); batas = r; Ukur();
  }
  Rect batas;
  void Ukur() { Height = Tinggi; Top = batas.Height > 0 ? Math.Max(batas.Top, Math.Min(atas, batas.Bottom - Height)) : atas; }
  double Tinggi { get {
    if (m.Rekam != null) return KEPALA + 56;
    if (m.Results.Count == 0) return m.Query == "" && m.Note == "" ? KEPALA : KEPALA + 56;
    return KEPALA + Math.Min(m.Results.Count, 8) * BARIS + 10 + KAKI; } }
  void Toggle() {
    if (IsVisible) { Batal(); return; }
    if (busy) return;
    diam = true; kotak.Text = ""; diam = false; m.Query = ""; m.Search(); Opacity = 1; Taruh(Layar()); Gambar();
    Show(); Activate(); Win.SetForegroundWindow(hwnd); kotak.Focus(); Keyboard.Focus(kotak); Segarkan();
  }
  // Sembunyikan bar dan kembalikan fokus ke Premiere.
  void Sembunyi() { if (Win.GetForegroundWindow() == hwnd && premiere != IntPtr.Zero) Win.SetForegroundWindow(premiere); Hide(); }
  void Gambar() {
    contoh.Visibility = kotak.Text == "" ? Visibility.Visible : Visibility.Collapsed;
    var i = m.Induk ?? m.Kini; bool trans = i != null && i.kind.EndsWith("trans");
    info.Text = m.Induk != null ? m.Induk.name : m.Frames > 0 && trans ? m.Frames + " frame" : "";
    bool ada = m.Rekam == null && m.Results.Count > 0; gulung.Visibility = kaki.Visibility = ada ? Visibility.Visible : Visibility.Collapsed; pesan.Visibility = ada ? Visibility.Collapsed : Visibility.Visible;
    pesan.Text = m.Rekam != null ? "Tekan kombinasi tombol untuk \u201C" + m.Rekam.name + "\u201D. Esc batal" : m.Note != "" ? m.Note : m.Query == "" ? "" : "Tidak ada yang cocok";
    kakiKiri.Text = m.Induk != null ? "↩ pilih    ← kembali" : "↩ pasang" + (trans ? "    ⇧↩ di akhir klip" : "") + "    → pilihan lain" + (i != null && BisaDiseret.Contains(i.kind) ? "    seret ke klip" : "");
    daftar.Children.Clear(); if (ada) for (int n = 0; n < m.Results.Count; n++) daftar.Children.Add(Baris(n, m.Results[n]));
    Ukur(); if (ada) { double v = m.Sel * BARIS, t = gulung.VerticalOffset; if (v < t) gulung.ScrollToVerticalOffset(v); else if (v + BARIS > t + 8 * BARIS) gulung.ScrollToVerticalOffset(v - 7 * BARIS); }
  }
  UIElement Baris(int n, Item r) {
    bool on = n == m.Sel; var lk = Tema.Look(r.kind); var g = new DockPanel { LastChildFill = true, Margin = new Thickness(10, 0, 10, 0) };
    var kj = new Border { Width = 26, Height = 26, CornerRadius = new CornerRadius(3), BorderThickness = new Thickness(0.8), BorderBrush = on ? Tema.W(0xD4AF5F, 0.7) : Tema.Garis, Child = Tema.K(lk[0], 15, on ? Tema.Emas : Tema.W(0xF1EDE4, 0.7)) };
    DockPanel.SetDock(kj, Dock.Left); g.Children.Add(kj);
    var lb = Tema.T(lk[1], 11, on ? Tema.Kertas : Tema.Abu); lb.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(lb, Dock.Right); g.Children.Add(lb);
    string h = m.Hotkey(r); if (h != null) { var hk = Tema.T(h, 11, Tema.Emas); hk.Margin = new Thickness(12, 0, 0, 0); DockPanel.SetDock(hk, Dock.Right); g.Children.Add(hk); }
    var t = new StackPanel { Margin = new Thickness(12, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center }; t.Children.Add(Tema.T(r.name, 14, Tema.Kertas)); if (r.detail != "") t.Children.Add(Tema.T(r.detail, 11, Tema.Abu)); g.Children.Add(t);
    var b = new Border { Height = 40, Margin = new Thickness(0, 0, 0, 2), Background = on ? Tema.Pilih : Brushes.Transparent, BorderThickness = new Thickness(2, 0, 0, 0), BorderBrush = on ? Tema.Merah : Brushes.Transparent, Child = g };
    b.MouseLeftButtonDown += (s, e) => { m.Sel = n; calon = r; tekan = Kursor(); CaptureMouse(); e.Handled = true; };
    return b;
  }

  // --- tombol & klik ---------------------------------------------------------
  void Tombol(object s, KeyEventArgs e) {
    var k = e.Key == Key.System ? e.SystemKey : e.Key; e.Handled = true;
    if (bawa != null) { if (k == Key.Escape) Batal(); return; }
    if (m.Rekam != null) { if (k == Key.Escape) { m.Search(); Gambar(); } else Rekam(k, m.Rekam); return; }
    bool ujung = kotak.SelectionLength == 0 && kotak.CaretIndex == kotak.Text.Length;
    if (k == Key.Right && ujung && m.Induk == null && m.Results.Count > 0) m.BukaMenu();
    else if ((k == Key.Left || k == Key.Escape) && m.Induk != null) m.TutupMenu();
    else if (k == Key.Down && m.Query == "" && m.Results.Count == 0) m.Terbaru();
    else if (k == Key.Down) m.Sel = Math.Min(m.Sel + 1, Math.Max(m.Results.Count - 1, 0));
    else if (k == Key.Up) m.Sel = Math.Max(m.Sel - 1, 0);
    else if (k == Key.Return) { Run((Keyboard.Modifiers & ModifierKeys.Shift) != 0); return; }
    else if (k == Key.Escape) { Batal(); return; }
    else { e.Handled = false; return; }
    Gambar();
  }
  void Run(bool akhir) {
    var i = m.Kini; if (busy || i == null || (i.kind == "save" && i.name == "")) return;
    var p = m.Induk;
    if (p != null) {
      if (i.kind == "m:hotkey") { m.Rekam = p; Gambar(); return; }
      if (i.kind == "m:lepas") { Sembunyi(); SimpanPintasan(m.Pintas.Where(x => x.item.Id != p.Id).ToList()); Say("Hotkey " + p.name + " dilepas", true); return; }
      Jalankan(p, m.Frames, m.Arg, i.kind.Substring(2)); return;
    }
    Jalankan(i, m.Frames, m.Arg, akhir ? "akhir1" : null);
  }
  async void Jalankan(Item i, int frames, Dictionary<string, object> arg, string tepi) {
    if (busy) return; busy = true; Sembunyi();
    try {
      var b = i.Peta(); b["frames"] = frames; if (arg != null && (i.kind == "isian" || i.kind == "playhead")) b["arg"] = arg;
      if (tepi == "akhir1") b["end"] = true; else if (tepi != null) b["tepi"] = tepi;
      var r = i.kind == "save" ? await Bridge.Call("save", new Dictionary<string, object> { { "name", i.name } }) : await Bridge.Call("apply", b);
      if (r.ok && i.kind != "save" && i.kind != "playhead") { m.Ingat(i); SimpanPakai(); }
      if (i.kind != "playhead" || !r.ok) Say(i.kind == "save" || !r.ok ? r.msg : i.name + ": " + r.msg, r.ok);
      if (i.kind == "save") Segarkan();
    } finally { busy = false; }
  }

  // --- geser bar & seret efek --------------------------------------------------
  void Ikuti(MouseEventArgs e) {
    if (e.LeftButton != MouseButtonState.Pressed) return;
    var k = Kursor();
    if (geser) { Left = k.X - pegang.X; Top = k.Y - pegang.Y; return; }
    if (calon != null && bawa == null && (k - tekan).Length > 6) {
      var i = calon; calon = null;
      if (m.Induk != null) { ReleaseMouseCapture(); return; }
      if (!BisaDiseret.Contains(i.kind)) { ReleaseMouseCapture(); Sembunyi(); Say("Yang bisa diseret: efek, preset, dan jurus. Yang lain pakai Enter", false); return; }
      bawa = i; Opacity = 0;
      var t = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(14, 7, 14, 7) }; t.Children.Add(Tema.K(Tema.Look(i.kind)[0], 14, Tema.Emas)); var n = Tema.T(i.name, 13, Tema.Kertas); n.Margin = new Thickness(8, 0, 0, 0); n.MaxWidth = 260; t.Children.Add(n);
      hantu = Keping(t); hantu.Left = k.X + 14; hantu.Top = k.Y + 14; hantu.Show();
    }
    if (hantu != null) { hantu.Left = k.X + 14; hantu.Top = k.Y + 14; }
  }
  void SelesaiGeser() {
    geser = false; ReleaseMouseCapture(); var r = Layar(); posisi = new[] { (Left + L / 2 - r.Left) / r.Width, (Top - r.Top) / r.Height }; SimpanPakai(); Taruh(r); kotak.Focus();
  }
  void Lepas() {
    if (geser) { SelesaiGeser(); return; }
    var i = bawa; var c = calon; calon = null; bawa = null; ReleaseMouseCapture();
    if (i != null) { Win.POINT p; Win.GetCursorPos(out p); Batal(); Jatuhkan(i, p); } else if (c != null) Run(false);
  }
  void Batal() { bawa = null; calon = null; geser = false; if (hantu != null) { hantu.Close(); hantu = null; } if (IsMouseCaptured) ReleaseMouseCapture(); if (IsVisible) Sembunyi(); }
  // Premiere tidak memberi tahu klip apa di bawah kursor: kosongkan pilihan, klik titiknya, lalu lihat klip mana yang terpilih.
  async void Jatuhkan(Item i, Win.POINT t) {
    if (busy) return; busy = true; var r = new Reply();
    try {
      await Task.Delay(80);
      if (!Win.Premiere(Win.WindowFromPoint(t))) { Say("Lepas efeknya di atas klip di timeline Premiere", false); return; }
      r = await Bridge.Call("seretSiap", null); if (!r.ok) { Say(r.msg, false); return; }
      bool kidal = Win.GetSystemMetrics(23) != 0;   // tombol mouse ditukar
      Win.SetCursorPos(t.X, t.Y); Win.mouse_event(kidal ? 8u : 2u, 0, 0, 0, UIntPtr.Zero); await Task.Delay(60); Win.mouse_event(kidal ? 16u : 4u, 0, 0, 0, UIntPtr.Zero);
      for (int n = 1; n <= 6; n++) { await Task.Delay(100); r = await Bridge.Call("seretCek", new Dictionary<string, object> { { "akhir", n == 6 } }); if (r.ok || !r.msg.StartsWith("Tidak ada klip")) break; }
      if (!r.ok) Say(r.msg, false);
    } finally { busy = false; }
    if (r.ok) Jalankan(i, 0, null, null);
  }

  // --- pesan kecil -------------------------------------------------------------
  static Window Keping(UIElement isi) {
    var w = new Window { WindowStyle = WindowStyle.None, AllowsTransparency = true, Background = Brushes.Transparent, ShowInTaskbar = false, ShowActivated = false, Topmost = true, Focusable = false, IsHitTestVisible = false, SizeToContent = SizeToContent.WidthAndHeight, WindowStartupLocation = WindowStartupLocation.Manual,
      Content = new Border { Background = Tema.Latar, BorderBrush = Tema.Garis, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(4), Child = isi } };
    w.SourceInitialized += (s, e) => { var h = new WindowInteropHelper(w).Handle; Win.SetWindowLong(h, -20, Win.GetWindowLong(h, -20) | 0x80 | 0x20 | 0x08000000); };   // TOOLWINDOW | TRANSPARENT | NOACTIVATE
    return w;
  }
  void Say(string t, bool ok) {
    if (toast != null) toast.Close();
    var s = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(18, 12, 18, 12) }; s.Children.Add(Tema.T(ok ? "✓" : "!", 14, ok ? Tema.Emas : Tema.W(0xFF6B4A, 1)));
    var x = Tema.T(t, 13, Tema.Kertas); x.TextWrapping = TextWrapping.Wrap; x.MaxWidth = 460; x.Margin = new Thickness(8, 0, 0, 0); s.Children.Add(x);
    var w = toast = Keping(s); var r = Layar(); w.Left = r.Left + r.Width / 2 - 200; w.Top = r.Bottom - 140; w.Show(); w.Left = r.Left + (r.Width - w.ActualWidth) / 2;
    var j = new DispatcherTimer { Interval = TimeSpan.FromSeconds(ok ? 1.8 : 4.5) }; j.Tick += (a, b) => { j.Stop(); w.Close(); if (toast == w) toast = null; }; j.Start();
  }
}

static class Mulai {
  [STAThread] static void Main() {
    bool baru; using (var satu = new Mutex(true, "KusanagiBar", out baru)) {
      if (!baru) return;
      Directory.CreateDirectory(Data.Dir);
      var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
      app.DispatcherUnhandledException += (s, e) => { try { File.AppendAllText(Path.Combine(Data.Dir, "log.txt"), DateTime.Now + " " + e.Exception + "\r\n"); } catch (Exception) { } e.Handled = true; };
      var b = new Bar(); new WindowInteropHelper(b).EnsureHandle(); app.Run();
    }
  }
}
