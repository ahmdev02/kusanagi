// Jembatan lokal: bar Kusanagi (app native) -> 127.0.0.1 -> ExtendScript Premiere.
// Tiap permintaan wajib membawa token acak dari file 0600 di folder data.
(function () {
  var http = require('http'), crypto = require('crypto'), cp = require('child_process');
  var cs = new CSInterface(), EXT = cs.getSystemPath(SystemPath.EXTENSION);
  var fs = require('fs'), path = require('path'), os = require('os');
  var presets = require(path.join(EXT, 'client/presets.js'));
  var WIN = process.platform === 'win32', DATA = WIN ? path.join(process.env.APPDATA, 'Kusanagi') : path.join(os.homedir(), 'Library/Application Support/Kusanagi'), JURUS = path.join(DATA, 'jurus.json');
  fs.mkdirSync(DATA, { recursive: true, mode: 0o700 });
  if (!fs.existsSync(JURUS)) fs.copyFileSync(path.join(EXT, 'client/jurus-bawaan.json'), JURUS);
  var token = crypto.randomBytes(24).toString('hex'), DEV = fs.existsSync(path.join(DATA, 'dev'));

  function run(script) { return new Promise(function (ok) { cs.evalScript(script, ok); }); }
  function host(o) {
    var lit = JSON.stringify(o).replace(/[\u007f-\uffff]/g, function (c) { return '\\u' + ('0000' + c.charCodeAt(0).toString(16)).slice(-4); });
    return run('kusanagi(' + lit + ')').then(function (r) {
      r = String(r); if (r.indexOf('OK|') === 0) return r.slice(3);
      throw new Error(r.indexOf('ERR|') === 0 ? r.slice(4) : 'Premiere tidak menjawab: ' + r);
    });
  }
  // Perintah editing: [id, nama, kata bantu, contoh isian]. Isian kosong = langsung jalan.
  var CMDS = [
    ['scale', 'Scale', 'ukuran besar zoom', '120 atau +10'], ['posisi', 'Posisi', 'position', '960 540'], ['rotasi', 'Rotasi', 'rotation putar', '5 atau -2'], ['opacity', 'Opacity', 'transparan', '50'], ['volume', 'Volume', 'suara db level', '-6 atau +3'],
    ['penuhi', 'Penuhi Frame', 'fill frame scale', ''], ['hapusTransisi', 'Hapus Transisi', 'remove transitions', ''], ['hapusEfek', 'Hapus Semua Efek', 'remove effects', ''],
    ['mulaiDiPlayhead', 'Klip Mulai di Playhead', 'move clip start to playhead geser', ''], ['akhirDiPlayhead', 'Klip Berakhir di Playhead', 'move clip end to playhead geser', ''],
    ['trimAwal', 'Potong Awal ke Playhead', 'trim in point to playhead', ''], ['trimAkhir', 'Potong Akhir ke Playhead', 'trim out point to playhead', ''],
    ['solo', 'Solo Track', 'solo mute tracks', ''], ['semuaTrack', 'Tampilkan Semua Track', 'unmute unsolo tracks', ''], ['marker', 'Marker di Playhead', 'add marker sequence', ''], ['markerKlip', 'Marker Sepanjang Klip', 'add marker to selection clip', ''],
    ['duplikat', 'Duplikat Sequence', 'duplicate and increment', ''], ['simpanVersi', 'Simpan Versi Baru', 'increment and save project', ''], ['frame', 'Ekspor Frame', 'export frame png gambar', ''],
    ['pilihSetelah', 'Pilih Klip Setelah Playhead', 'select clips after', ''], ['pilihSebelum', 'Pilih Klip Sebelum Playhead', 'select clips before', ''], ['balikPilihan', 'Balik Pilihan', 'invert selection', '']
  ];
  function readJurus() { try { return JSON.parse(fs.readFileSync(JURUS, 'utf8')); } catch (e) { throw new Error('jurus.json rusak: ' + e.message); } }
  function dec(x) { return JSON.parse(x, function (k, v) { return (k === 'name' || k === 'match' || k === 'n') && typeof v === 'string' ? decodeURIComponent(v) : v; }); }

  var api = {
    catalog: function () {
      return host({ cmd: 'list' }).then(function (r) {
        var out = [], kinds = ['video', 'audio', 'vtrans', 'atrans'];
        r.split(';').forEach(function (l, i) { new Set(l.split(',').filter(Boolean).map(decodeURIComponent)).forEach(function (n) { out.push({ kind: kinds[i], name: n, detail: '' }); }); });
        presets.load().items.forEach(function (p) { out.push({ kind: 'preset', name: p.name, detail: p.folder.replace(/^Presets( \/ )?/, '') }); });
        CMDS.forEach(function (c) { out.push({ kind: c[3] ? 'isian' : 'perintah', name: c[1], detail: c[3] ? 'contoh: ' + c[1].toLowerCase() + ' ' + c[3] : c[2] }); });
        try { readJurus().forEach(function (j) { out.push({ kind: 'jurus', name: j.name, detail: j.steps.map(function (s) { return s.name; }).join(' + ') }); }); } catch (e) {}
        return out;
      });
    },
    apply: function (o) {
      if (o.kind === 'video' || o.kind === 'audio') return host({ cmd: 'effect', steps: [{ name: o.name, audio: o.kind === 'audio' }] });
      if (o.kind === 'vtrans' || o.kind === 'atrans') return host({ cmd: 'transition', name: o.name, audio: o.kind === 'atrans', frames: o.frames || 0, end: !!o.end, tepi: o.tepi || '' });
      if (o.kind === 'jurus') { var j = readJurus().filter(function (x) { return x.name === o.name; })[0]; if (!j) throw new Error('Jurus tidak ketemu'); return host({ cmd: 'effect', steps: j.steps }); }
      if (o.kind === 'preset') {
        var it = presets.load().items.filter(function (p) { return p.name === o.name && p.folder.replace(/^Presets( \/ )?/, '') === (o.detail || ''); })[0];
        if (!it) throw new Error('Preset tidak ketemu');
        var steps = presets.read(it.id), locked = steps.some(function (s) { return s.locked.length; });
        return host({ cmd: 'effect', steps: steps }).then(function (m) { return m + (locked ? '. PERHATIAN: LUT/kurva Lumetri tidak ikut' : ''); });
      }
      if (o.kind === 'playhead') return host({ cmd: 'command', id: 'playhead', arg: o.arg });
      if (o.kind === 'perintah' || o.kind === 'isian') {
        var c = CMDS.filter(function (x) { return x[1] === o.name; })[0]; if (!c) throw new Error('Perintah tidak dikenal');
        if (c[3] && !(o.arg && o.arg.v && o.arg.v.length)) throw new Error('Tambahkan angkanya, contoh: ' + c[1].toLowerCase() + ' ' + c[3]);
        return host({ cmd: 'command', id: c[0], arg: o.arg || { v: [] } });
      }
      throw new Error('Jenis tidak dikenal');
    },
    seretSiap: function () { return host({ cmd: 'seretSiap' }); },
    seretCek: function (o) { return host({ cmd: 'seretCek', akhir: !!o.akhir }); },
    save: function (o) {
      var name = String(o.name || '').trim(); if (!name) throw new Error('Kasih nama jurusnya');
      return host({ cmd: 'capture' }).then(function (r) {
        // efek bawaan klip (Motion/Opacity) hanya ikut kalau punya keyframe; blob Lumetri tidak terbaca
        var steps = dec(r).filter(function (s) { if (s.intrinsic) s.params = s.params.filter(function (p) { return p.keys; }); return !s.intrinsic || s.params.length; });
        if (!steps.length) throw new Error('Klip ini belum punya efek');
        steps.reverse();   // Premiere menaruh efek baru di depan, jadi pasang dari yang paling belakang
        var all = readJurus(), had = all.some(function (j) { return j.name.toLowerCase() === name.toLowerCase(); });
        if (had) throw new Error('Jurus "' + name + '" sudah ada, pakai nama lain');
        all.push({ name: name, steps: steps });
        fs.writeFileSync(JURUS + '.tmp', JSON.stringify(all, null, 1)); fs.renameSync(JURUS + '.tmp', JURUS);
        return 'Jurus "' + name + '" tersimpan (' + steps.length + ' efek)';
      });
    }
  };
  // Windows: bar dirakit sekali di PC ini dari win/Kusanagi.cs dengan compiler bawaan .NET Framework.
  function barWindows() {
    var src = path.join(EXT, 'win/Kusanagi.cs'), hash = crypto.createHash('sha1').update(fs.readFileSync(src)).digest('hex').slice(0, 8);
    var exe = path.join(DATA, 'Kusanagi-' + hash + '.exe'), log = path.join(DATA, 'log-rakit.txt');
    function buka() { cp.spawn(exe, [], { detached: true, stdio: 'ignore' }).on('error', function (e) { gagal(String(e)); }).unref(); }
    function gagal(t) { fs.writeFileSync(log, t); run('alert(' + JSON.stringify('Kusanagi gagal dibuka. Kirim file ini ke pembuatnya: ' + log) + ')'); }
    if (fs.existsSync(exe)) return buka();
    var net = path.join(process.env.WINDIR || 'C:\\Windows', 'Microsoft.NET', 'Framework64', 'v4.0.30319');
    if (!fs.existsSync(path.join(net, 'csc.exe'))) return gagal('.NET Framework 4 tidak ditemukan di ' + net);
    var tmp = exe.replace(/\.exe$/, '.tmp.exe');
    var refs = ['System.dll', 'System.Core.dll', 'System.Xaml.dll', 'System.Drawing.dll', 'System.Windows.Forms.dll', 'System.Web.Extensions.dll', 'WPF\\WindowsBase.dll', 'WPF\\PresentationCore.dll', 'WPF\\PresentationFramework.dll'];
    var args = ['/nologo', '/target:winexe', '/optimize+', '/codepage:65001', '/out:' + tmp].concat(refs.map(function (r) { return '/reference:' + path.join(net, r); }), [src.replace(/\//g, '\\')]);
    cp.execFile(path.join(net, 'csc.exe'), args, { windowsHide: true }, function (e, out, err) {
      if (e || !fs.existsSync(tmp)) return gagal(String(out || '') + String(err || '') + String(e || ''));
      fs.readdirSync(DATA).forEach(function (f) { if (/^Kusanagi-[0-9a-f]{8}\.exe$/.test(f)) try { fs.unlinkSync(path.join(DATA, f)); } catch (x) {} });
      fs.renameSync(tmp, exe); buka();
    });
  }
  http.createServer(function (req, res) {
    function send(code, o) { res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8' }); res.end(typeof o === 'string' ? o : JSON.stringify(o)); }
    if (req.method !== 'POST' || req.headers.origin || req.headers['x-kusanagi-token'] !== token) return send(403, { ok: false, msg: 'ditolak' });
    var chunks = [];
    req.on('data', function (c) { chunks.push(c); });
    req.on('end', function () {
      var body = Buffer.concat(chunks).toString('utf8'), cmd = req.url.slice(1);
      if (cmd === 'eval' && DEV) return run(body).then(function (r) { send(200, r); });
      if (cmd === 'reload' && DEV) { send(200, '{}'); return setTimeout(function () { location.reload(); }, 100); }
      if (!Object.prototype.hasOwnProperty.call(api, cmd)) return send(404, { ok: false, msg: 'perintah tidak dikenal' });
      Promise.resolve().then(function () { return api[cmd](body ? JSON.parse(body) : {}); })
        .then(function (r) { send(200, { ok: true, data: typeof r === 'string' ? [] : r, msg: typeof r === 'string' ? r : '' }); })
        .catch(function (e) { send(200, { ok: false, data: [], msg: e.message || String(e) }); });
    });
  }).listen(0, '127.0.0.1', function () {
    var f = path.join(DATA, 'bridge.json'); try { fs.unlinkSync(f); } catch (e) {}
    fs.writeFileSync(f, JSON.stringify({ port: this.address().port, token: token }), { mode: 0o600 });
    if (WIN) return barWindows();
    var app = path.join(EXT, 'Kusanagi.app'); if (fs.existsSync(app)) {
      try { fs.chmodSync(path.join(app, 'Contents/MacOS/Kusanagi'), 0o755); } catch (e) {}   // installer .zxp bisa membuang izin eksekusi
      cp.execFile('/usr/bin/open', ['-g', app]);
    }
  });
})();
