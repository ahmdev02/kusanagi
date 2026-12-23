// Kusanagi - mesin di dalam Premiere (ExtendScript ES3).
// Semua perintah lewat kusanagi({cmd:...}); balasan "OK|pesan" atau "ERR|pesan".
var KSN = (function () {
  var K = {};
  function seq() { var s = app.project && app.project.activeSequence; if (!s) throw "Belum ada sequence yang terbuka"; return s; }
  function qseq() { app.enableQE(); return qe.project.getActiveSequence(); }

  // --- klip sasaran ---------------------------------------------------------
  function tracks(s, audio) { return audio ? s.audioTracks : s.videoTracks; }
  function selected(s, audio) {
    var out = [], T = tracks(s, audio);
    for (var t = 0; t < T.numTracks; t++) { var C = T[t].clips; for (var i = 0; i < C.numItems; i++) if (C[i].isSelected()) out.push({ t: t, i: i, clip: C[i] }); }
    return out;
  }
  function underPlayhead(s, audio) {
    var T = tracks(s, audio), now = s.getPlayerPosition().seconds, pass, t, i;
    for (pass = 0; pass < 2; pass++) for (t = T.numTracks - 1; t >= 0; t--) {
      if (T[t].isLocked && T[t].isLocked()) continue;
      if (pass === 0 && !T[t].isTargeted()) continue;
      var C = T[t].clips;
      for (i = 0; i < C.numItems; i++) if (C[i].start.seconds <= now + 1e-4 && C[i].end.seconds > now + 1e-4) return [{ t: t, i: i, clip: C[i] }];
    }
    return [];
  }
  function targets(s, audio) {
    var r = selected(s, audio);
    if (!r.length && !selected(s, !audio).length) r = underPlayhead(s, audio);
    if (!r.length) throw audio ? "Pilih klip audio dulu" : "Pilih klip video dulu";
    return r;
  }
  function qeClip(q, audio, x) {
    var tr = audio ? q.getAudioTrackAt(x.t) : q.getVideoTrackAt(x.t), want = x.clip.start.seconds;
    for (var i = 0; i < tr.numItems; i++) { var c = tr.getItemAt(i); if (c && String(c.type) !== "Empty" && Math.abs(c.start.secs - want) < 0.002) return c; }
    throw "Klip tidak ketemu di timeline";
  }

  // --- komponen & setelan ---------------------------------------------------
  function ids(clip) { var a = {}, k = clip.components; for (var i = 0; i < k.numItems; i++) a[i] = k[i].matchName; return { n: k.numItems, m: a }; }
  function find(clip, name, match) { var k = clip.components; for (var i = 0; i < k.numItems; i++) if ((match && k[i].matchName === match) || k[i].displayName === name) return k[i]; return null; }
  function addEffect(q, x, audio, name, match) {
    var fx = audio ? qe.project.getAudioEffectByName(name) : qe.project.getVideoEffectByName(name);
    if (!fx || !fx.name) throw "Efek \"" + name + "\" tidak ada di Premiere ini";
    var before = ids(x.clip), c = qeClip(q, audio, x);
    if (audio) c.addAudioEffect(fx); else c.addVideoEffect(fx);
    var k = x.clip.components;
    if (k.numItems <= before.n) throw "Premiere menolak efek \"" + name + "\"";
    // komponen baru = titik pertama yang urutannya bergeser dari daftar lama
    for (var i = 0; i < k.numItems; i++) if (i >= before.n || k[i].matchName !== before.m[i]) return k[i];
    return find(x.clip, name, match);
  }
  function same(a, b) {
    if (a instanceof Array && b instanceof Array) { for (var i = 0; i < b.length; i++) if (!same(a[i], b[i])) return false; return true; }
    if (typeof b === "boolean") return (a === true || a === 1 || a === "true") === b;
    if (typeof b === "number") return Math.abs(Number(a) - b) <= Math.max(1e-3, Math.abs(b) * 1e-4);
    return String(a) === String(b);
  }
  function setOne(p, v) {
    if (v && v.c) { try { var g = p.getColorValue(); if (g[0] == v.c[0] && g[1] == v.c[1] && g[2] == v.c[2] && g[3] == v.c[3]) return true; } catch (e) {}
      p.setColorValue(v.c[0], v.c[1], v.c[2], v.c[3], true); return true; }
    var cur; try { cur = p.getValue(); } catch (e) {}
    if (same(cur, v)) return true;
    p.setValue(v, true);
    return same(p.getValue(), v);
  }
  // keys: [[posisi, nilai, interp]]; ref "in" detik dari awal, "out" detik dari akhir, "scale" 0..1
  function setKeys(p, clip, keys, ref) {
    var a = clip.inPoint.seconds, b = clip.outPoint.seconds, i, t, ok = true;
    if (!p.areKeyframesSupported || !p.areKeyframesSupported()) return setOne(p, keys[keys.length - 1][1]);
    if (p.isTimeVarying()) p.setTimeVarying(false);
    p.setTimeVarying(true);
    var old = p.getKeys() || [], stale = [];
    for (i = 0; i < old.length; i++) stale.push(old[i]);
    for (i = 0; i < stale.length; i++) p.removeKey(stale[i]);
    for (i = 0; i < keys.length; i++) {
      // ExtendScript salah membaca ?: bertingkat tanpa kurung, jadi pakai if
      t = a + keys[i][0]; if (ref === "out") t = b + keys[i][0]; else if (ref === "scale") t = a + keys[i][0] * (b - a);
      p.addKey(t); p.setValueAtKey(t, keys[i][1], true);
      if (keys[i][2] !== undefined) try { p.setInterpolationTypeAtKey(t, keys[i][2], true); } catch (e) {}
      if (!same(p.getValueAtKey(t), keys[i][1])) ok = false;
    }
    return ok;
  }
  function param(comp, d) {
    var P = comp.properties, n = P.numItems, i, seen = 0;
    if (d.i !== undefined && d.i < n && P[d.i].displayName === d.n) return P[d.i];
    for (i = 0; i < n; i++) if (P[i].displayName === d.n) { if (seen === (d.k || 0)) return P[i]; seen++; }
    return null;
  }
  function applyParams(comp, clip, list, bad) {
    for (var i = 0; i < list.length; i++) {
      var d = list[i], p = param(comp, d), ok = false;
      try { if (p) ok = d.keys ? setKeys(p, clip, d.keys, d.ref) : setOne(p, d.v); } catch (e) {}
      if (!ok && d.n.charAt(0) !== "_") bad.push(d.n);   // "_ ..." = setelan internal plugin
    }
  }
  function uniq(a) { var s = {}, o = []; for (var i = 0; i < a.length; i++) if (!s["_" + a[i]]) { s["_" + a[i]] = 1; o.push(a[i]); } return o; }

  // --- perintah -------------------------------------------------------------
  K.list = function () {
    app.enableQE(); var p = qe.project;
    function j(a) { var o = []; for (var i = 0; i < a.length; i++) o.push(encodeURIComponent(String(a[i]))); return o.join(","); }
    return [j(p.getVideoEffectList()), j(p.getAudioEffectList()), j(p.getVideoTransitionList()), j(p.getAudioTransitionList())].join(";");
  };
  // steps: [{name, match, audio, intrinsic, params:[]}]
  K.effect = function (o) {
    var s = seq(), q = qseq(), bad = [], n = 0, cache = {};
    for (var j = 0; j < o.steps.length; j++) {
      var st = o.steps[j], key = st.audio ? "a" : "v", T = cache[key] || (cache[key] = targets(s, st.audio));
      for (var i = 0; i < T.length; i++) {
        var comp = st.intrinsic ? find(T[i].clip, st.name, st.match) : addEffect(q, T[i], st.audio, st.name, st.match);
        if (!comp) throw "\"" + st.name + "\" tidak ada di klip ini";
        applyParams(comp, T[i].clip, st.params || [], bad);
      }
      n = Math.max(n, T.length);
    }
    bad = uniq(bad);
    return n + " klip" + (bad.length ? ". " + bad.length + " setelan mungkin tidak ikut: " + bad.slice(0, 4).join(", ") + (bad.length > 4 ? "..." : "") : "");
  };
  function tc(s, frames) {
    var fps = Math.round(254016000000 / Number(s.timebase)), f = frames || fps;
    function z(x) { return (x < 10 ? "0" : "") + x; }
    var sec = Math.floor(f / fps); return "00:" + z(Math.floor(sec / 60)) + ":" + z(sec % 60) + ":" + z(f % fps);
  }
  K.transition = function (o) {
    var s = seq(), q = qseq(), A = o.audio, T = tracks(s, A), sel = selected(s, A), jobs = [], i, x, near = 0.002;
    var tr = A ? qe.project.getAudioTransitionByName(o.name) : qe.project.getVideoTransitionByName(o.name);
    if (!tr || !tr.name) throw "Transisi \"" + o.name + "\" tidak ada";
    if (o.tepi) {
      if (!sel.length) throw "Pilih klipnya dulu";
      for (i = 0; i < sel.length; i++) { if (o.tepi !== "akhir") jobs.push({ x: sel[i], start: true }); if (o.tepi !== "awal") jobs.push({ x: sel[i], start: false }); }
    } else if (sel.length > 1) {
      for (i = 0; i < sel.length - 1; i++) if (sel[i].t === sel[i + 1].t && Math.abs(sel[i].clip.end.seconds - sel[i + 1].clip.start.seconds) < near) jobs.push({ x: sel[i], start: false });
      if (!jobs.length) throw "Klip yang dipilih tidak saling menempel";
    } else if (sel.length === 1) jobs.push({ x: sel[0], start: !o.end });
    else {
      var now = s.getPlayerPosition().seconds, best = null, pass, t;
      for (pass = 0; pass < 2 && !best; pass++) for (t = T.numTracks - 1; t >= 0 && !best; t--) {
        if (pass === 0 && !T[t].isTargeted()) continue;
        var C = T[t].clips, d = 2;   // cari potongan dalam 2 detik dari playhead
        for (i = 0; i < C.numItems - 1; i++) if (Math.abs(C[i].end.seconds - C[i + 1].start.seconds) < near && Math.abs(C[i].end.seconds - now) < d) { d = Math.abs(C[i].end.seconds - now); best = { x: { t: t, i: i, clip: C[i] }, start: false }; }
      }
      if (!best) throw "Tidak ada potongan di dekat playhead. Pilih klipnya dulu";
      jobs.push(best);
    }
    var ok = 0, dur = tc(s, o.frames);
    for (i = 0; i < jobs.length; i++) {
      x = jobs[i]; var tk = T[x.x.t], b = tk.transitions.numItems;
      qeClip(q, A, x.x).addTransition(tr, x.start, dur, "0", 0.5, false, true);
      if (tk.transitions.numItems > b) ok++;
    }
    if (!ok) throw "Tidak terpasang. Mungkin sudah ada transisi di situ, atau sisa footage kurang";
    return ok + " potongan" + (ok < jobs.length ? ", " + (jobs.length - ok) + " gagal (sisa footage kurang?)" : "");
  };
  // Baca efek + setelan + keyframe dari klip terpilih supaya bisa disimpan jadi jurus.
  K.capture = function () {
    var s = seq(), T = selected(s, false); if (!T.length) T = underPlayhead(s, false);
    if (!T.length) throw "Pilih klip yang efeknya mau disimpan";
    var clip = T[0].clip, k = clip.components, out = [], a = clip.inPoint.seconds;
    function val(v) { if (v instanceof Array) { var r = []; for (var i = 0; i < v.length; i++) r.push(val(v[i])); return "[" + r.join(",") + "]"; } if (typeof v === "number") return isFinite(v) ? String(v) : null; if (typeof v === "boolean") return String(v); return null; }
    for (var i = 0; i < k.numItems; i++) {
      var intr = /^AE\.ADBE (Motion|Opacity)$/.test(k[i].matchName), P = k[i].properties, ps = [], seen = {};
      for (var j = 0; j < P.numItems; j++) {
        var p = P[j], n = p.displayName, c = seen["_" + n] || 0, d = null; seen["_" + n] = c + 1;
        try {
          if (p.isTimeVarying()) { var ks = p.getKeys(), r = []; for (var m = 0; m < ks.length; m++) { var z = val(p.getValueAtKey(ks[m])); if (z !== null) r.push("[" + (ks[m].seconds - a) + "," + z + ",5]"); } if (r.length) d = '"ref":"in","keys":[' + r.join(",") + "]"; }
          else { var g = p.getValue(), w = val(g); if (typeof g === "number" && Math.abs(g) > 4294967296) { var cv = p.getColorValue(); w = '{"c":[' + [cv[0], cv[1], cv[2], cv[3]].join(",") + "]}"; } if (w !== null) d = '"v":' + w; }
        } catch (e) {}
        if (d) ps.push('{"i":' + j + ',"k":' + c + ',"n":"' + encodeURIComponent(n) + '",' + d + "}");
      }
      out.push('{"name":"' + encodeURIComponent(k[i].displayName) + '","match":"' + encodeURIComponent(k[i].matchName) + '","intrinsic":' + intr + ',"params":[' + ps.join(",") + "]}");
    }
    return "[" + out.join(",") + "]";
  };
  // --- perintah editing -------------------------------------------------------
  var TK = 254016000000;
  function now(s) { return s.getPlayerPosition(); }
  function selAny(s) { var r = selected(s, false).concat(selected(s, true)); if (!r.length) throw "Pilih klip dulu"; return r; }
  function motion(clip, comp, n) { var c = find(clip, comp); if (!c) return null; for (var i = 0; i < c.properties.numItems; i++) if (c.properties[i].displayName === n) return c.properties[i]; return null; }
  function ownProp(s, audio, comp, prop, fn) {
    var T = targets(s, audio), n = 0;
    for (var i = 0; i < T.length; i++) { var p = motion(T[i].clip, comp, prop); if (!p) continue; if (p.isTimeVarying()) throw "\"" + prop + "\" punya keyframe, jadi tidak diubah"; p.setValue(fn(p.getValue(), T[i].clip), true); n++; }
    if (!n) throw "Setelan \"" + prop + "\" tidak ada di klip ini"; return n + " klip";
  }
  function num(a, cur) { return a.rel ? cur + a.v[0] : a.v[0]; }
  function nextName(n) { var m = n.match(/^(.*?)(\d+)$/); if (!m) return n + " 2"; var x = String(Number(m[2]) + 1); while (x.length < m[2].length) x = "0" + x; return m[1] + x; }
  function stamp(s) { var fps = Math.round(TK / Number(s.timebase)), f = Math.round(Number(now(s).ticks) / Number(s.timebase)); return Math.floor(f / fps / 60) + "m" + Math.floor(f / fps) % 60 + "s" + f % fps + "f"; }
  var C = {
    scale: function (s, a) { return ownProp(s, false, "Motion", "Scale", function (v) { return num(a, v); }); },
    rotasi: function (s, a) { return ownProp(s, false, "Motion", "Rotation", function (v) { return num(a, v); }); },
    opacity: function (s, a) { return ownProp(s, false, "Opacity", "Opacity", function (v) { return Math.max(0, Math.min(100, num(a, v))); }); },
    posisi: function (s, a) {
      if (a.v.length < 2) throw "Tulis dua angka, misalnya: posisi 960 540"; var W = s.frameSizeHorizontal, H = s.frameSizeVertical;
      return ownProp(s, false, "Motion", "Position", function (v) { return a.rel ? [v[0] + a.v[0] / W, v[1] + a.v[1] / H] : [a.v[0] / W, a.v[1] / H]; });
    },
    volume: function (s, a) { // Level = 10^((dB-15)/20)
      return ownProp(s, true, "Volume", "Level", function (v) { var db = a.rel ? 20 * Math.log(Math.max(v, 1e-6)) / Math.LN10 + 15 + a.v[0] : a.v[0]; return Math.pow(10, (Math.min(db, 15) - 15) / 20); });
    },
    penuhi: function (s) {
      return ownProp(s, false, "Motion", "Scale", function (v, clip) {
        var it = clip.projectItem, m = it && String(it.getProjectMetadata()).match(/Column\.Intrinsic\.VideoInfo>\s*(\d+)\s*x\s*(\d+)/);
        if (!m) throw "Ukuran asli klip tidak terbaca"; return Math.max(s.frameSizeHorizontal / m[1], s.frameSizeVertical / m[2]) * 100;
      });
    },
    hapusTransisi: function (s) {
      var T = selAny(s), q = qseq(), n = 0, A, i, j;
      for (i = 0; i < T.length; i++) for (A = 0; A < 2; A++) {
        var tk = tracks(s, !!A)[T[i].t]; if (!tk || T[i].clip.mediaType !== (A ? "Audio" : "Video")) continue;
        var qt = A ? q.getAudioTrackAt(T[i].t) : q.getVideoTrackAt(T[i].t), a = T[i].clip.start.seconds, b = T[i].clip.end.seconds;
        for (j = qt.numTransitions - 1; j >= 0; j--) {   // daftar QE ikut memuat ruang kosong ("Empty")
          var x = null; try { x = qt.getTransitionAt(j); } catch (e) {} if (!x || String(x.type) === "Empty") continue;
          if (x.end.secs >= a - 0.001 && x.start.secs <= b + 0.001) { var before = tk.transitions.numItems; x.remove(false, false); if (tk.transitions.numItems < before) n++; }
        }
      }
      if (!n) throw "Tidak ada transisi di klip ini"; return n + " transisi dihapus";
    },
    hapusEfek: function (s) {
      var q = qseq(), T = targets(s, false), n = 0;
      for (var i = 0; i < T.length; i++) { var b = T[i].clip.components.numItems; qeClip(q, false, T[i]).removeEffects(); n += b - T[i].clip.components.numItems; }
      if (n <= 0) throw "Tidak ada efek yang terhapus"; return n + " efek dihapus dari " + T.length + " klip";
    },
    mulaiDiPlayhead: function (s) { var T = selAny(s), d = now(s).seconds, m = 1e12, i; for (i = 0; i < T.length; i++) m = Math.min(m, T[i].clip.start.seconds); return geser(T, d - m); },
    akhirDiPlayhead: function (s) { var T = selAny(s), d = now(s).seconds, m = 0, i; for (i = 0; i < T.length; i++) m = Math.max(m, T[i].clip.end.seconds); return geser(T, d - m); },
    trimAwal: function (s) { return trim(s, true); },
    trimAkhir: function (s) { return trim(s, false); },
    solo: function (s) {
      var T = selected(s, false); if (!T.length) throw "Pilih klip di track yang mau di-solo"; var k = {}, i, V = s.videoTracks, on = false;
      for (i = 0; i < T.length; i++) k[T[i].t] = 1;
      for (i = 0; i < V.numTracks; i++) V[i].setMute(k[i] ? 0 : 1); return "track lain disembunyikan";
    },
    semuaTrack: function (s) { for (var i = 0; i < s.videoTracks.numTracks; i++) s.videoTracks[i].setMute(0); return "semua track video tampil"; },
    marker: function (s, a) { var m = s.markers.createMarker(now(s).seconds); if (a.text) m.name = a.text; return "marker ditambah"; },
    markerKlip: function (s, a) { var T = selAny(s), seen = {}, n = 0; for (var i = 0; i < T.length; i++) { var c = T[i].clip, k = c.start.ticks; if (seen[k]) continue; seen[k] = 1; var m = s.markers.createMarker(c.start.seconds); m.end = c.end.seconds; m.name = a.text || c.name; n++; } return n + " marker"; },
    duplikat: function (s) {
      var n = nextName(s.name), P = app.project, had = {}, i; for (i = 0; i < P.sequences.numSequences; i++) had[P.sequences[i].sequenceID] = 1;
      s.clone(); for (i = 0; i < P.sequences.numSequences; i++) if (!had[P.sequences[i].sequenceID]) { P.sequences[i].name = n; P.activeSequence = P.sequences[i]; return "\"" + n + "\" dibuat"; }
      throw "Sequence gagal diduplikat";
    },
    simpanVersi: function () {
      var f = new File(app.project.path), b = decodeURIComponent(f.name).replace(/\.prproj$/i, ""), g; do { b = nextName(b); g = new File(f.parent.fsName + "/" + b + ".prproj"); } while (g.exists);
      app.project.saveAs(g.fsName); return "\"" + b + "\" disimpan";
    },
    frame: function (s) {
      var d = new Folder(new File(app.project.path).parent.fsName + "/Frame Kusanagi"); if (!d.exists) d.create();
      var q = qseq(), f = d.fsName + "/" + s.name.replace(/[\/\\:*?"<>|]/g, "-") + " " + stamp(s); q.exportFramePNG(q.CTI.timecode, f); return "tersimpan di folder \"Frame Kusanagi\" dekat project";
    },
    pilihSetelah: function (s) { return pilih(s, function (c, t) { return c.end.seconds > t + 0.001; }); },
    pilihSebelum: function (s) { return pilih(s, function (c, t) { return c.start.seconds < t - 0.001; }); },
    balikPilihan: function (s) { return pilih(s, function (c) { return !c.isSelected(); }); },
    playhead: function (s, a) {   // a.f = [jam, menit, detik, frame] atau a.v[0] frame relatif
      var tb = Number(s.timebase), fps = Math.round(TK / tb), cur = Math.round(Number(now(s).ticks) / tb), f = a.v[0];
      if (a.tc) f = (a.tc[0] * 3600 + a.tc[1] * 60 + a.tc[2]) * fps + a.tc[3]; else if (a.rel) f = cur + a.v[0];
      if (f < 0) f = 0; s.setPlayerPosition(String(Math.round(f * tb))); return a.rel ? (a.v[0] > 0 ? "+" : "") + a.v[0] + " frame" : "playhead pindah";
    }
  };
  function geser(T, d) { T.sort(function (a, b) { return d > 0 ? b.clip.start.seconds - a.clip.start.seconds : a.clip.start.seconds - b.clip.start.seconds; }); if (Math.abs(d) < 1e-4) return "sudah pas"; for (var i = 0; i < T.length; i++) { var t = new Time(); t.seconds = d; T[i].clip.move(t); } return T.length + " klip digeser"; }
  function trim(s, awal) {
    var T = selAny(s), p = now(s), n = 0; for (var i = 0; i < T.length; i++) { var c = T[i].clip; if (p.seconds <= c.start.seconds + 1e-4 || p.seconds >= c.end.seconds - 1e-4) continue;
      var t = new Time(); if (awal) { var d = p.seconds - c.start.seconds, e = c.end.seconds; t.seconds = c.inPoint.seconds + d; c.inPoint = t; var u = new Time(); u.seconds = p.seconds; if (Math.abs(c.start.seconds - p.seconds) > 1e-3) c.start = u; if (Math.abs(c.end.seconds - e) > 1e-3) { var w = new Time(); w.seconds = e; c.end = w; } } else { t.seconds = p.seconds; c.end = t; } n++; }
    if (!n) throw "Playhead harus berada di dalam klip yang dipilih"; return n + " klip dipotong";
  }
  function pilih(s, ok) { var t = now(s).seconds, n = 0, A, i, j, L = []; for (A = 0; A < 2; A++) { var T = tracks(s, !!A); for (i = 0; i < T.numTracks; i++) for (j = 0; j < T[i].clips.numItems; j++) L.push([T[i].clips[j], ok(T[i].clips[j], t)]); } for (i = 0; i < L.length; i++) { L[i][0].setSelected(L[i][1] ? 1 : 0, i === L.length - 1); if (L[i][1]) n++; } return n + " klip dipilih"; }
  // --- seret efek ke klip ----------------------------------------------------
  // seretSiap mengosongkan pilihan, app native mengeklik titik jatuhnya, seretCek melihat hasilnya.
  var lama = null;
  function semua(s) { var L = []; for (var a = 0; a < 2; a++) { var T = tracks(s, !!a); for (var t = 0; t < T.numTracks; t++) { var C = T[t].clips; for (var i = 0; i < C.numItems; i++) L.push(C[i]); } } return L; }
  function pulihkan() { for (var i = 0; i < lama.pilih.length; i++) lama.pilih[i].setSelected(1, 1); }
  K.seretSiap = function () {
    var s = seq(), L = semua(s), i; lama = { n: L.length, pilih: [], id: {} };
    for (i = 0; i < L.length; i++) if (L[i].isSelected()) { lama.pilih.push(L[i]); lama.id["_" + L[i].nodeId] = 1; }
    for (i = 0; i < lama.pilih.length; i++) lama.pilih[i].setSelected(0, 1);
    return "siap";
  };
  K.seretCek = function (o) {
    if (!lama) throw "Coba seret lagi";
    var L = semua(seq()), P = [], i;
    if (L.length !== lama.n) { lama = null; throw "Klip kepotong karena alat potong (Razor) aktif. Tekan Cmd+Z, pilih Selection Tool (V), lalu seret lagi"; }
    for (i = 0; i < L.length; i++) if (L[i].isSelected()) P.push(L[i]);
    if (!P.length) { if (o.akhir) { pulihkan(); lama = null; } throw "Tidak ada klip di situ. Lepas di tengah klip, dan pastikan Selection Tool (V) aktif"; }
    // jatuh di salah satu klip yang tadi dipilih bareng: pasang ke semuanya
    for (i = 0; i < P.length; i++) if (lama.id["_" + P[i].nodeId]) { pulihkan(); break; }
    lama = null; return "ok";
  };
  K.command = function (o) { if (!C.hasOwnProperty(o.id)) throw "Perintah tidak dikenal"; return C[o.id](seq(), o.arg || { v: [] }); };
  return K;
})();
function kusanagi(o) { try { return "OK|" + KSN[o.cmd](o); } catch (e) { return "ERR|" + (e.message ? e.message + " (baris " + e.line + ")" : e); } }
