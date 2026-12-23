// Pembaca "Effect Presets and Custom Items.prfpset". Indeks nama dibuat sekali per perubahan file;
// isi satu preset baru dibaca saat dipasang.
var fs = require('fs'), path = require('path'), os = require('os');
var TICKS = 254016000000;
function locate() {
  var best = null, roots = [os.homedir(), process.env.OneDrive].filter(Boolean).map(function (h) { return path.join(h, 'Documents/Adobe/Premiere Pro'); });
  roots.forEach(function (root) { try { fs.readdirSync(root).forEach(function (v) { if (!/^\d+\.\d+$/.test(v)) return;
    fs.readdirSync(path.join(root, v)).forEach(function (p) { if (p.indexOf('Profile-') !== 0) return;
      var f = path.join(root, v, p, 'Effect Presets and Custom Items.prfpset');
      if (fs.existsSync(f)) { var m = fs.statSync(f).mtimeMs; if (!best || parseFloat(v) > best.v || (parseFloat(v) === best.v && m > best.m)) best = { f: f, v: parseFloat(v), m: m }; } }); }); } catch (e) {} });
  return best;
}
function unx(s) { return s.replace(/&#x([0-9a-f]+);/gi, function (_, h) { return String.fromCodePoint(parseInt(h, 16)); }).replace(/&#(\d+);/g, function (_, d) { return String.fromCodePoint(+d); }).replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&'); }
function tag(x, t) { var m = x.match(new RegExp('<' + t + '(?: [^>]*)?>([\\s\\S]*?)</' + t + '>')); return m ? unx(m[1]) : null; }
function refs(x, t) { var r = [], re = new RegExp('<' + t + ' [^>]*ObjectRef="(\\d+)"', 'g'), m; while ((m = re.exec(x))) r.push(m[1]); return r; }
var state = null;
function load() {
  var b = locate(); if (!b) return { items: [] };
  if (state && state.f === b.f && state.m === b.m) return state;
  var s = fs.readFileSync(b.f, 'utf8'), pos = new Map(), order = [], re = /\n\t<(\w+) ObjectID="(\d+)"/g, m;
  while ((m = re.exec(s))) order.push([m[2], m.index + 1, m[1]]);
  order.forEach(function (o, i) { pos.set(o[0], { a: o[1], b: i + 1 < order.length ? order[i + 1][1] : s.length, t: o[2] }); });
  function obj(id) { var p = pos.get(id); return p ? s.slice(p.a, p.b) : ''; }
  var items = [], seen = {};
  (function walk(id, folder, depth) {
    if (seen[id] || depth > 30) return; seen[id] = 1;
    var p = pos.get(id); if (!p) return; var x = obj(id), name = tag(x, 'Name') || '';
    if (p.t === 'BinTreeItem') return refs(x, 'Item').forEach(function (c) { walk(c, depth ? folder.concat(name) : folder, depth + 1); });
    var d = refs(x, 'Data')[0], dp = d && pos.get(d); if (!dp || dp.t !== 'FilterPresetItem') return;
    items.push({ id: d, name: name, folder: folder.filter(function (f) { return f !== 'Root'; }).join(' / ') });
  })(order.filter(function (o) { return o[2] === 'BinTreeItem'; })[0][0], [], 0);
  // Buffer 79 MB tidak ditahan di memori; posisi disimpan, file dibaca lagi saat dipasang.
  state = { f: b.f, m: b.m, items: items, pos: pos };
  return state;
}
function value(raw, type) {
  if (raw === 'true') return true; if (raw === 'false') return false;
  if (raw.indexOf(':') > 0) return raw.split(':').map(Number);
  if (type === '5' || (/^\d{15,}$/.test(raw))) { var n = BigInt(raw.replace(/\.$/, '')), c = function (s) { return Number((n >> BigInt(s)) & 255n); }; return { c: [c(56), c(40), c(24), c(8)] }; }
  var v = Number(raw); return raw !== '' && isFinite(v) ? v : null;
}
function read(id) {
  var st = load(), s = fs.readFileSync(st.f, 'utf8');
  function obj(i) { var p = st.pos.get(i); return p ? { t: p.t, x: s.slice(p.a, p.b) } : { t: '', x: '' }; }
  // Efek audio disimpan tiga kali berurutan (mono, stereo, 5.1). Yang pertama berisi setelan pemakai, sisanya bawaan pabrik.
  var grup = null;
  return refs(obj(id).x, 'FilterPreset').filter(function (fid) {
    var f = obj(fid).x, c = obj(refs(f, 'Component')[0]); if (c.t !== 'AudioFilterComponent') { grup = null; return true; }
    var m = tag(f, 'FilterMatchName'), ch = tag(c.x, 'ChannelType');
    if (grup && grup.m === m && ch !== null && grup.ch.indexOf(ch) < 0) { grup.ch.push(ch); return false; }
    grup = { m: m, ch: [ch] }; return true;
  }).map(function (fid) {
    var f = obj(fid).x, comp = obj(refs(f, 'Component')[0]), A = Number(tag(f, 'AnchorInPoint')), B = Number(tag(f, 'AnchorOutPoint')), type = tag(f, 'Type');
    var match = tag(f, 'FilterMatchName'), count = {}, params = [], locked = [];
    refs(comp.x, 'Param').forEach(function (pid, i) {
      var p = obj(pid), n = tag(p.x, 'Name') || '', k = count[n] || 0; count[n] = k + 1;
      if (p.t === 'ArbVideoComponentParam') { locked.push(n.trim()); return; }
      if (!n.trim()) return;
      var ct = tag(p.x, 'ParameterControlType'), d = { i: i, k: k, n: n };
      if (tag(p.x, 'IsTimeVarying') === 'true') {
        d.ref = type === '1' ? 'in' : type === '2' ? 'out' : 'scale';
        d.keys = (tag(p.x, 'Keyframes') || '').split(';').filter(Boolean).map(function (q) { var c = q.split(','), t = Number(c[0]);
          return [d.ref === 'in' ? (t - A) / TICKS : d.ref === 'out' ? (t - B) / TICKS : (B > A ? (t - A) / (B - A) : 0), value(c[1], ct), [0, 4, 5].indexOf(Number(c[2])) >= 0 ? Number(c[2]) : 5]; });
        if (!d.keys.length || d.keys.some(function (q) { return q[1] === null; })) return;
      } else { var sk = tag(p.x, 'StartKeyframe'); if (!sk) return; d.v = value(sk.split(',')[1], ct); if (d.v === null) return; }
      params.push(d);
    });
    return { name: tag(comp.x, 'DisplayName'), match: match, audio: comp.t === 'AudioFilterComponent', intrinsic: /^AE\.ADBE (Motion|Opacity)$/.test(match), params: params, locked: locked.filter(Boolean) };
  });
}
module.exports = { load: load, read: read };
