/// Runs inside the meeting page, before the page's own code.
///
/// The video engine (Jitsi) keeps doing the calling; this hides its whole
/// interface and draws only the pictures: the other person full screen, a
/// draggable self view, or a grid for groups. Every button is drawn by
/// Flutter, which talks to `window.akilil` and hears back through the
/// `akililCall` handler. One interface, so nothing can overlap.
///
/// The `__MODE__` and `__SAVER__` placeholders are filled by
/// `callStageScript`.
library;

String callStageScript({required String mode, required bool dataSaver}) =>
    _script.replaceAll('__MODE__', mode).replaceAll('__SAVER__', dataSaver ? 'true' : 'false');

const _script = r'''
(function () {
  if (window.top !== window || window.akilil) return;
  var MODE = "__MODE__";
  var broadcast = MODE === "broadcastHost" || MODE === "broadcastView";
  var S = {
    joined: false, everJoined: false, left: false, interrupted: false,
    saver: __SAVER__, fit: "auto", swapped: false, quality: -1,
    top: 90, bottom: 130, corner: "tr", ended: false, micProblem: false
  };
  var camera = null;
  var tiles = {}, seen = {}, seq = 0, room = null, lastSent = "", failedAt = 0;
  var stage, grid;

  // Best picture and sound the phone can do, set before the engine reads its
  // settings. The engine still steps down by itself on a weak connection, but
  // not for a slow phone: too big a picture there stalls the whole call.
  var memory = navigator.deviceMemory || 4, cores = navigator.hardwareConcurrency || 4;
  var weak = memory < 4 || cores < 4;
  try {
    if (MODE !== "broadcastView" && location.hash.indexOf("akQ=1") < 0) {
      var h = weak ? 360 : memory >= 8 && cores >= 8 ? 1080 : 720, fps = weak ? 24 : 30;
      var cam = { video: { height: { ideal: h, max: h, min: 180 }, width: { ideal: h * 16 / 9, max: h * 16 / 9, min: 320 }, frameRate: { ideal: fps, max: fps } } };
      camera = cam.video;
      history.replaceState(history.state, "", location.href + (location.hash ? "&" : "#") + [
        "akQ=1", "config.resolution=" + h, "config.constraints=" + encodeURIComponent(JSON.stringify(cam)),
        "config.audioQuality.opusMaxAverageBitrate=64000", "config.audioQuality.enableOpusDtx=false",
        "config.enableOpusRed=true", "config.disableAEC=false", "config.disableNS=false", "config.disableAGC=false"
      ].join("&"));
    }
  } catch (e) {}

  function post(type, data) {
    try { window.flutter_inappwebview.callHandler("akililCall", type, data || {}); } catch (e) {}
    if (window.__akililTest) window.__akililTest(type, data || {});
  }
  function store() { return window.APP && APP.store ? APP.store.getState() : null; }

  var css = `
    #react, #new-toolbox, .atlaskit-portal-container, #notifications-container {
      visibility: hidden !important; pointer-events: none !important; }
    html, body { background: #0E1213 !important; overflow: hidden !important; overscroll-behavior: none; }
    #ak-stage, #ak-stage * { box-sizing: border-box; -webkit-tap-highlight-color: transparent;
      user-select: none; -webkit-user-select: none; }
    #ak-stage { position: fixed; inset: 0; z-index: 2147483000; background: #0E1213; overflow: hidden;
      font-family: system-ui, sans-serif; touch-action: manipulation; }
    .ak-tile { position: absolute; overflow: hidden; background: #182022;
      transition: left .28s cubic-bezier(.2,.8,.2,1), top .28s cubic-bezier(.2,.8,.2,1),
        width .28s cubic-bezier(.2,.8,.2,1), height .28s cubic-bezier(.2,.8,.2,1), border-radius .28s; }
    .ak-tile.drag { transition: none; }
    .ak-tile video { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover;
      background: transparent; opacity: 0; transition: opacity .25s; }
    .ak-tile.on video { opacity: 1; }
    .ak-tile.contain video { object-fit: contain; }
    .ak-tile.mirror video { transform: scaleX(-1); }
    .ak-tile.pip { box-shadow: 0 8px 28px rgba(0,0,0,.45); border: 2px solid rgba(255,255,255,.85);
      border-radius: 20px; z-index: 5; }
    .ak-tile.cell { border-radius: 20px; }
    .ak-tile.talk { box-shadow: 0 0 0 3px #2BB3C4; }
    .ak-face { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; }
    .ak-face b { display: flex; align-items: center; justify-content: center; border-radius: 50%;
      width: min(44%, 132px); aspect-ratio: 1; background: #0EA5B7; color: #fff; font-weight: 800;
      font-size: min(14vw, 52px); }
    .pip .ak-face b, .cell .ak-face b { font-size: 26px; }
    .ak-tile.on .ak-face { opacity: 0; }
    .ak-name { position: absolute; left: 10px; bottom: 10px; max-width: calc(100% - 20px); color: #fff;
      background: rgba(0,0,0,.5); padding: 4px 10px; border-radius: 99px; font-size: 13px; font-weight: 700;
      white-space: nowrap; overflow: hidden; text-overflow: ellipsis; display: none; }
    .cell .ak-name { display: block; }
    .ak-mic { position: absolute; right: 8px; top: 8px; width: 28px; height: 28px; border-radius: 50%;
      background: rgba(0,0,0,.55); display: none; align-items: center; justify-content: center; }
    .ak-tile.muted .ak-mic { display: flex; }
    .ak-tile.full .ak-mic { display: none; }
    .ak-grid { position: absolute; inset: 0; overflow-y: auto; }
    @media (max-width: 280px) { .ak-tile.pip, .ak-mic, .ak-name { display: none !important; } }
  `;

  function build() {
    if (stage || !document.body) return;
    var st = document.createElement("style");
    st.id = "ak-style"; st.textContent = css;
    document.documentElement.appendChild(st);
    stage = document.createElement("div"); stage.id = "ak-stage";
    grid = document.createElement("div"); grid.className = "ak-grid";
    stage.appendChild(grid);
    document.body.appendChild(stage);
    var down = null, lastTap = 0;
    stage.addEventListener("pointerdown", function (e) { down = { x: e.clientX, y: e.clientY }; });
    stage.addEventListener("pointerup", function (e) {
      if (!down || Math.hypot(e.clientX - down.x, e.clientY - down.y) > 10) return;
      var pip = e.target.closest(".ak-tile.pip");
      if (pip) { S.swapped = !S.swapped; layout(); return; }
      var now = Date.now();
      if (now - lastTap < 300) { window.akilil.toggleFit(); lastTap = 0; return; }
      lastTap = now;
      post("tap");
    });
  }

  // { who, at }: whose copy this is and when it arrived. "at" comes from that
  // person's own phone, so two copies of one person compare correctly.
  function identityOf(p) {
    try {
      var mark = p.getProperty && p.getProperty("akililUser");
      if (mark) { var m = String(mark).split("@"); return { who: m[0], at: Number(m[1]) || 0 }; }
      var i = p.getIdentity && p.getIdentity();
      if (i && i.user && i.user.id != null) return { who: String(i.user.id), at: 0 };
    } catch (e) {}
    return null;
  }
  function myIdentity() {
    try {
      var u = store()["features/base/jwt"].user;
      return u && u.id != null ? String(u.id) : null;
    } catch (e) { return null; }
  }

  // One tile per person. Someone who dropped and came back is briefly in the
  // room twice: keep their newest arrival only, and never show me to myself.
  function people() {
    if (!room || !room.getParticipants) return [];
    var me = myIdentity(), myName = "", all = [], known = {}, newest = {};
    try { myName = store()["features/base/participants"].local.name || ""; } catch (e) {}
    room.getParticipants().forEach(function (p) {
      if (p.isHidden && p.isHidden()) return;
      var id = p.getId(), who = identityOf(p);
      if (!seen[id]) seen[id] = ++seq;
      if (who && who.who === me) return;
      var name = p.getDisplayName() || "";
      if (who && name) known[name] = true;
      all.push({ id: id, who: who && who.who, at: who ? who.at : 0, name: name, host: !!p.getRole && p.getRole() === "moderator" });
    });
    all.forEach(function (x) {
      // An unlabelled leftover of me, or of someone who is here with a label.
      if (!x.who && me && x.name && (x.name === myName || known[x.name])) return;
      var key = x.who || x.id, o = newest[key];
      if (!o || x.at > o.at || (x.at === o.at && seen[x.id] > seen[o.id])) newest[key] = x;
    });
    return Object.keys(newest).map(function (k) { return newest[k]; })
      .sort(function (a, b) { return seen[a.id] - seen[b.id]; });
  }

  function trackOf(tracks, id, media) {
    var found = null;
    tracks.forEach(function (t) {
      if (!t.jitsiTrack || t.mediaType === "audio" !== (media === "audio")) return;
      if (id === "local" ? !t.local : (t.local || t.participantId !== id)) return;
      if (!found || (t.videoType === "desktop" && found.videoType !== "desktop") || (found.muted && !t.muted)) found = t;
    });
    return found;
  }

  function tile(id) {
    if (tiles[id]) return tiles[id];
    var el = document.createElement("div"); el.className = "ak-tile";
    el.innerHTML = '<div class="ak-face"><b></b></div><video autoplay playsinline muted></video>' +
      '<div class="ak-name"></div><div class="ak-mic"><svg width="16" height="16" viewBox="0 0 24 24" fill="#fff">' +
      '<path d="M19 11h-1.7a5 5 0 0 1-.5 2.1l1.3 1.3c.6-1 .9-2.2.9-3.4zM15 11.2V5a3 3 0 0 0-6-.2l6 6.4zM4.3 3 3 4.3l6 6V11a3 3 0 0 0 4.3 2.7l1.7 1.7a5.6 5.6 0 0 1-3 .8c-2.8 0-5.3-2.1-5.3-5.2H5c0 3.4 2.7 6.2 6 6.7V21h2v-3.3c.9-.1 1.8-.5 2.5-.9l4.2 4.2 1.3-1.3L4.3 3z"/></svg></div>';
    var v = el.querySelector("video");
    v.muted = true; v.disablePictureInPicture = true;
    v.addEventListener("resize", layout);
    var t = tiles[id] = { el: el, video: v, key: "" };
    drag(id, el);
    return t;
  }

  function setVideo(t, track) {
    var on = !!(track && !track.muted);
    var stream = null, key = "";
    if (on) {
      try { stream = track.jitsiTrack.getOriginalStream(); } catch (e) {}
      var vt = stream && stream.getVideoTracks()[0];
      key = vt ? stream.id + vt.id : "";
      on = !!vt && vt.readyState !== "ended";
    }
    if (key !== t.key) { t.key = key; t.video.srcObject = on ? stream : null; }
    if (on && t.video.paused) { var p = t.video.play(); if (p) p.catch(function () {}); }
    t.on = on;
    t.desktop = !!(track && track.videoType === "desktop");
    t.el.classList.toggle("on", on && t.video.videoWidth > 0);
  }

  function drag(id, el) {
    var s = null;
    el.addEventListener("pointerdown", function (e) {
      if (!el.classList.contains("pip")) return;
      s = { x: e.clientX, y: e.clientY, l: el.offsetLeft, t: el.offsetTop };
      try { el.setPointerCapture(e.pointerId); } catch (x) {}
      el.classList.add("drag");
    });
    el.addEventListener("pointermove", function (e) {
      if (!s) return;
      el.style.left = s.l + e.clientX - s.x + "px";
      el.style.top = s.t + e.clientY - s.y + "px";
    });
    function up() {
      if (!s) return;
      s = null; el.classList.remove("drag");
      var cx = el.offsetLeft + el.offsetWidth / 2, cy = el.offsetTop + el.offsetHeight / 2;
      S.corner = (cy < innerHeight / 2 ? "t" : "b") + (cx < innerWidth / 2 ? "l" : "r");
      layout();
    }
    el.addEventListener("pointerup", up);
    el.addEventListener("pointercancel", up);
  }

  function place(t, parent, cls, x, y, w, h) {
    ["full", "pip", "cell"].forEach(function (c) { t.el.classList.toggle(c, c === cls); });
    if (t.el.parentNode !== parent) parent.appendChild(t.el);
    var s = t.el.style;
    s.left = x + "px"; s.top = y + "px"; s.width = w + "px"; s.height = h + "px";
    // Crop to fill when the shapes are close; otherwise show the whole picture.
    var v = t.video, contain = t.desktop;
    if (cls === "full" && v.videoWidth) {
      var r = (v.videoWidth / v.videoHeight) / (w / h);
      if (r < 1) r = 1 / r;
      contain = t.desktop || (S.fit === "auto" ? r > 2 : S.fit === "contain");
    }
    t.el.classList.toggle("contain", contain);
  }

  var order = [];
  function layout() {
    if (!stage) return;
    var W = innerWidth, H = innerHeight;
    if (order.length <= 2) {
      var big = order[0], small = order[1];
      if (S.swapped && small) { var x = big; big = small; small = x; }
      if (big) place(tiles[big], stage, "full", 0, 0, W, H);
      if (small) {
        var pw = Math.max(92, Math.min(150, W * 0.28)), v = tiles[small].video;
        var ratio = v.videoWidth ? Math.max(0.6, Math.min(1.5, v.videoWidth / v.videoHeight)) : 0.75;
        if (ratio > 1) pw *= 1.25;
        var ph = pw / ratio, m = 14;
        place(tiles[small], stage, "pip",
          S.corner[1] === "l" ? m : W - pw - m,
          S.corner[0] === "t" ? S.top + m : Math.max(S.top + m, H - S.bottom - ph - m), pw, ph);
      }
      return;
    }
    var n = order.length, g = 8, top = S.top, room_ = H - top - S.bottom;
    var cols = W > H ? Math.ceil(Math.sqrt(n * W / H / 1.3)) : (n <= 3 ? 1 : 2);
    cols = Math.max(1, Math.min(cols, n));
    var rows = Math.ceil(n / cols), cw = (W - g * (cols + 1)) / cols;
    var ch = Math.max(Math.min(120, room_ / 2), (room_ - g * (rows - 1)) / rows);
    order.forEach(function (id, i) {
      var c = i % cols, r = Math.floor(i / cols);
      var last = r === rows - 1 ? n - cols * (rows - 1) : cols;
      place(tiles[id], grid, "cell", g + c * (cw + g) + (cols - last) * (cw + g) / 2, top + r * (ch + g), cw, ch);
    });
  }

  function dress(id, name, muted, talking) {
    var t = tiles[id];
    t.el.querySelector(".ak-face b").textContent = (name || "?").trim().charAt(0).toUpperCase() || "?";
    t.el.querySelector(".ak-name").textContent = name;
    t.el.classList.toggle("muted", muted);
    t.el.classList.toggle("talk", talking);
  }

  function hookRoom(r) {
    room = r; seen = {}; seq = 0;
    // The engine asks for pictures sized to its own (hidden) layout. Ask for
    // what is really on screen instead: full detail one to one.
    var ask = r.setReceiverConstraints.bind(r), last = null;
    r.setReceiverConstraints = function (c) {
      last = c;
      var n = people().length;
      var h = S.saver || weak ? 360 : n <= 1 || broadcast ? 1080 : n <= 4 ? 540 : 360;
      var out = Object.assign({}, c, { constraints: {}, lastN: broadcast ? c.lastN : -1 });
      out.defaultConstraints = { maxHeight: h };
      Object.keys(c.constraints || {}).forEach(function (k) { out.constraints[k] = { maxHeight: h }; });
      return ask(out);
    };
    S.refresh = function () { try { r.setReceiverConstraints(last || {}); } catch (e) {} };
    S.refresh();
    r.on("conference.connectionInterrupted", function () { S.interrupted = true; sync(); });
    r.on("conference.connectionRestored", function () { S.interrupted = false; sync(); });
    // The host says goodbye for everyone before closing the room.
    r.on("conference.participant_property_changed", function (p, name, before, now) {
      if (name === "akililEnded" && now && p.getRole && p.getRole() === "moderator") { S.ended = true; sync(); }
    });
    r.on("cq.local_stats_updated", function (s) { S.quality = Math.round(s.connectionQuality); });
    if (S.saver) saver(true);
    // The server does not pass on who is who; say it ourselves.
    var me = myIdentity();
    try { if (me) r.setLocalParticipantProperty("akililUser", me + "@" + Date.now()); } catch (e) {}
  }

  function saver(on) {
    S.saver = on;
    try { room.setSenderVideoConstraint(on ? 360 : 2160); } catch (e) {}
    if (S.refresh) S.refresh();
  }

  // ---- Microphone ---------------------------------------------------------
  // A phone can hand over a microphone that gives nothing: another app holds
  // it, or the system blocks it. The engine's own warning is hidden with the
  // rest of its interface, so watch for it here.
  var quietSince = 0, heard = false, fixes = 0, lastEnergy = -1;
  async function watchMic() {
    if (MODE === "broadcastView" || !room || S.left) return;
    var t = trackOf(store()["features/base/tracks"] || [], "local", "audio");
    if (!S.joined || (t && t.muted)) { quietSince = 0; S.micProblem = false; return; }
    var m = t && t.jitsiTrack.getOriginalStream().getAudioTracks()[0], dead = !m || m.readyState === "ended" || m.muted;
    if (!dead && !heard) {
      var s = room.getActiveMediaSession && room.getActiveMediaSession(), pc = s && s.peerconnection && s.peerconnection.peerconnection;
      if (!pc) return;
      var e = 0;
      (await pc.getStats()).forEach(function (x) { if (x.type === "media-source" && x.kind === "audio") e = Math.max(e, x.totalAudioEnergy || 0); });
      if (e > 0) heard = true;
    }
    if (!dead && heard) { quietSince = 0; S.micProblem = false; return; }
    if (!quietSince) quietSince = Date.now();
    var ms = Date.now() - quietSince;
    if (dead && ms > 4000 && fixes < 2) { fixes++; quietSince = 0; await openMic(); return; }
    // Never a single sound since the call began: a quiet room still has some.
    S.micProblem = ms > (dead ? 6000 : 20000);
  }
  async function openMic() {
    var fresh = await JitsiMeetJS.createLocalTracks({ devices: ["audio"] });
    heard = false; quietSince = 0; S.micProblem = false;
    await APP.conference.useAudioStream(fresh[0]);
    sync();
  }

  // ---- Camera ---------------------------------------------------------------
  function facing(track) {
    try {
      var m = track.getOriginalStream().getVideoTracks()[0], f = m.getSettings().facingMode;
      if (f) return f === "environment" ? "environment" : "user";
      if (/back|rear|environment/i.test(m.label)) return "environment";
      if (/front|user/i.test(m.label)) return "user";
    } catch (e) {}
    return track.akFacing || "user";
  }
  async function openCamera(want, notThis) {
    var list = (await navigator.mediaDevices.enumerateDevices()).filter(function (d) { return d.kind === "videoinput"; });
    var by = want === "user" ? /front|user/i : /back|rear|environment/i;
    var d = list.filter(function (x) { return by.test(x.label); })[0] ||
      (notThis && list.length === 2 ? list.filter(function (x) { return x.deviceId !== notThis; })[0] : null);
    var o = { devices: ["video"], facingMode: want };
    if (camera) { o.constraints = { video: camera }; o.resolution = camera.height.ideal; }
    if (d && d.deviceId) o.cameraDeviceId = d.deviceId;
    var t = (await JitsiMeetJS.createLocalTracks(o))[0];
    t.akFacing = want;
    return t;
  }
  var flipping = false;
  async function flip() {
    var t = trackOf(store()["features/base/tracks"] || [], "local", "video");
    if (flipping || !t || t.muted || t.videoType === "desktop") return;
    flipping = true;
    try {
      var old = t.jitsiTrack, was = facing(old), id = "";
      try { id = old.getOriginalStream().getVideoTracks()[0].getSettings().deviceId; } catch (e) {}
      // Most phones open one camera at a time: let go of this one first.
      old.getOriginalStream().getTracks().forEach(function (x) { x.stop(); });
      var fresh;
      try { fresh = await openCamera(was === "user" ? "environment" : "user", id); }
      catch (e) { post("error", { message: "flip: " + e }); fresh = await openCamera(was); }
      await APP.conference.useVideoStream(fresh);
    } catch (e) { post("error", { message: "flip: " + e }); }
    flipping = false;
    sync();
  }

  var count = -1;
  var since = {};
  function sync() {
    build();
    var st = store();
    if (!stage || !st || S.left) return;
    var c = st["features/base/conference"] || {}, conn = st["features/base/connection"] || {};
    if (c.conference && c.conference !== room) hookRoom(c.conference);
    S.joined = !!(c.conference && c.conference.isJoined && c.conference.isJoined());
    if (S.joined) S.everJoined = true;
    var err = c.error || conn.error;
    if (err && !S.joined) { if (!failedAt) failedAt = Date.now(); } else failedAt = 0;

    var tracks = st["features/base/tracks"] || [];
    var folk = S.joined ? people() : [];
    if (folk.length !== count) { count = folk.length; if (S.refresh) S.refresh(); }
    var parts = st["features/base/participants"] || {};
    var talking = parts.dominantSpeaker;
    var hands = (parts.raisedHandsQueue || []).map(function (h) { return h.id; });
    var mine = trackOf(tracks, "local", "video"), myMic = trackOf(tracks, "local", "audio");

    var shown = [];
    if (MODE === "broadcastHost") shown = ["local"];
    else if (MODE === "broadcastView") {
      var host = folk.filter(function (p) { return p.host; })[0] ||
        folk.filter(function (p) { return trackOf(tracks, p.id, "video"); })[0];
      if (host) shown = [host.id];
    } else shown = folk.map(function (p) { return p.id; }).concat("local");

    Object.keys(tiles).forEach(function (id) {
      if (shown.indexOf(id) < 0) { tiles[id].video.srcObject = null; tiles[id].el.remove(); delete tiles[id]; }
    });
    if (shown.length !== 2) S.swapped = false;

    var info = folk.map(function (p) {
      var a = trackOf(tracks, p.id, "audio");
      // No sound track at all is as silent as a muted one; give it a moment to arrive.
      if (!since[p.id]) since[p.id] = Date.now();
      return { id: p.id, name: p.name, muted: a ? !!a.muted : Date.now() - since[p.id] > 6000, hand: hands.indexOf(p.id) >= 0 };
    });
    shown.forEach(function (id) {
      var t = tile(id);
      var vt = id === "local" ? mine : trackOf(tracks, id, "video");
      setVideo(t, vt);
      if (id === "local") {
        t.el.classList.toggle("mirror", !!(vt && vt.videoType !== "desktop" && facing(vt.jitsiTrack) === "user"));
        dress(id, (parts.local && parts.local.name) || "", !myMic || !!myMic.muted, false);
      } else {
        var p = info.filter(function (x) { return x.id === id; })[0];
        dress(id, (p.hand ? "✋ " : "") + p.name, p.muted, talking === id && shown.length > 2);
      }
    });
    order = shown; layout();

    var first = shown[0] && shown[0] !== "local" ? tiles[shown[0]] : null;
    var msgs = ((st["features/chat"] || {}).messages || []).filter(function (m) {
      return !m.isReaction && (m.messageType === "local" || m.messageType === "remote");
    }).map(function (m) {
      return { id: m.messageId || String(m.timestamp), mine: m.messageType === "local", name: m.displayName || "", text: m.message, at: m.timestamp };
    });
    msgs.sort(function (a, b) { return a.at - b.at; });
    var state = {
      joined: S.joined, everJoined: S.everJoined, interrupted: S.interrupted || navigator.onLine === false,
      failed: !!failedAt && Date.now() - failedAt > 3000,
      micOn: !!(myMic && !myMic.muted), camOn: !!(mine && !mine.muted),
      hasMic: !!myMic, hasCam: !!mine,
      front: !(mine && facing(mine.jitsiTrack) === "environment"),
      micProblem: S.micProblem, ended: S.ended,
      people: info, remoteVideo: !!(first && first.on),
      hand: parts.local ? hands.indexOf(parts.local.id) >= 0 : false,
      quality: S.quality, saver: S.saver, messages: msgs.slice(-200)
    };
    var json = JSON.stringify(state);
    if (json !== lastSent) { lastSent = json; post("state", state); }
  }

  window.akilil = {
    mic: function (on) { APP.conference.muteAudio(!on, false); setTimeout(sync, 60); },
    cam: function (on) { APP.conference.muteVideo(!on, false); setTimeout(sync, 60); },
    flip: flip,
    fixMic: function () { openMic().catch(function (e) { post("error", { message: "mic: " + e }); }); },
    // Answers whether it went out, so the app can keep the text if it did not.
    send: function (text) {
      if (!room || !S.joined) return false;
      try { room.sendTextMessage(text); } catch (e) { post("error", { message: "chat: " + e }); return false; }
      setTimeout(sync, 60);
      return true;
    },
    hand: function (up) { APP.store.dispatch({ type: "LOCAL_PARTICIPANT_RAISE_HAND", raisedHandTimestamp: up ? Date.now() : 0 }); },
    muteOther: function (id) { room.muteParticipant(id, "audio"); },
    saver: function (on) { saver(on); sync(); },
    insets: function (top, bottom) { S.top = top; S.bottom = bottom; layout(); },
    toggleFit: function () {
      var big = stage.querySelector(".ak-tile.full");
      S.fit = big && big.classList.contains("contain") ? "cover" : "contain";
      layout();
    },
    // Really leave: say goodbye to the room and let go of the camera, so
    // coming back does not find an old copy of this person still inside.
    // A host who is finished closes the room behind them.
    leave: async function (forEveryone) {
      if (S.left) return true;
      S.left = true;
      if (forEveryone && room) {
        try {
          room.setLocalParticipantProperty("akililEnded", "1");
          await new Promise(function (ok) { setTimeout(ok, 500); });
        } catch (e) {}
      }
      try {
        ((store() || {})["features/base/tracks"] || []).forEach(function (t) {
          if (t.local && t.jitsiTrack) t.jitsiTrack.getOriginalStream().getTracks().forEach(function (x) { x.stop(); });
        });
      } catch (e) {}
      if (forEveryone) {
        try { if (room.isEndConferenceSupported()) { room.end(); await new Promise(function (ok) { setTimeout(ok, 250); }); } } catch (e) {}
      }
      try { await APP.conference.leaveRoom(true); } catch (e) {}
      return true;
    }
  };

  window.addEventListener("resize", layout);
  window.addEventListener("offline", sync);
  window.addEventListener("online", sync);
  document.addEventListener("DOMContentLoaded", build);
  setInterval(function () { watchMic().catch(function () {}); }, 2000);
  setInterval(function () { try { sync(); } catch (e) { post("error", { message: String(e) }); } }, 350);
})();
''';
