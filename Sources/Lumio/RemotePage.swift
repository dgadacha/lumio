import Foundation

// La page que le téléphone ouvre : une télécommande tenue d'une main. Tout est dans ce fichier
// (styles, icônes, script) ; la page ne charge rien d'extérieur, hormis les vignettes des vidéos.
// Les textes venus de l'app sont toujours posés avec textContent, jamais interprétés.

enum RemotePage {
    /// Texte prêt à être posé dans le HTML, comme contenu ou comme valeur d'attribut.
    private static func h(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    /// Textes utilisés par le script, sous forme d'objet JavaScript. Tout y est échappé : une
    /// apostrophe, un guillemet ou un « < » dans une traduction ne peut ni casser le script ni en sortir.
    private static let scriptTexts: String = {
        let texts: [String: String] = [
            "gateMissing": L("Lien incomplet"),
            "gateMissingText": L("Scannez le QR code affiché par Lumio pour relier ce téléphone."),
            "gateExpired": L("Lien expiré"),
            "gateExpiredText": L("Ce téléphone n'est plus relié. Scannez le nouveau QR code affiché par Lumio."),
            "connected": L("Connecté"),
            "offline": L("Lumio ne répond pas"),
            "notSent": L("Commande non transmise"),
            "preparing": L("Préparation de la lecture…"),
            "idle": L("Choisissez une vidéo avec la croix ou dans « Parcourir »."),
            "skippedBack": L("{0} · Revenir"),
            "tvExit": L("Quitter le mode TV"),
            "tvMode": L("Mode TV"),
            "searchHint": L("Cherchez une vidéo : elle se lancera sur l'écran de Lumio."),
            "noResults": L("Aucun résultat."),
            "noSubs": L("Aucune vidéo de vos abonnements pour l'instant."),
            "queueEmpty": L("La file d'attente est vide. Touchez + sur une vidéo pour l'y ajouter."),
            "laterEmpty": L("Rien dans « À regarder plus tard »."),
            "playAll": L("Tout lire"),
            "starting": L("Lancement sur l'écran…"),
            "unqueue": L("Retirer de la file d'attente"),
            "enqueue": L("Ajouter à la file d'attente"),
            "queued": L("Ajoutée à la file ({0})"),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: texts, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else { return "{}" }
        return json
            .replacingOccurrences(of: "<", with: "\\u003c")
            .replacingOccurrences(of: ">", with: "\\u003e")
            .replacingOccurrences(of: "&", with: "\\u0026")
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }()

    static let html = #"""
<!doctype html>
<html lang="\#(Lang.current.rawValue)">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover, user-scalable=no">
<meta name="theme-color" content="#0b0b0d">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="apple-mobile-web-app-title" content="Lumio">
<title>\#(h(L("Lumio · Télécommande")))</title>
<style>
:root{--bg:#0b0b0d;--s1:#17171a;--s2:#232328;--s3:#2f2f36;--line:rgba(255,255,255,.08);--txt:#fff;--dim:rgba(255,255,255,.62);--faint:rgba(255,255,255,.38);--acc:#fa3c20}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html,body{height:100%;margin:0}
body{background:var(--bg);color:var(--txt);font:15px/1.35 -apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI",Roboto,sans-serif;overscroll-behavior:none;-webkit-user-select:none;user-select:none;touch-action:manipulation}
button{font:inherit;color:inherit;background:none;border:0;padding:0;cursor:pointer}
svg{display:block;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
svg.f{fill:currentColor;stroke:none}
[hidden]{display:none!important}
#app{display:flex;flex-direction:column;height:100%;max-width:520px;margin:0 auto}
header{display:flex;align-items:center;justify-content:space-between;padding:calc(env(safe-area-inset-top) + 14px) 20px 10px}
.brand{font-weight:900;font-size:21px;letter-spacing:.5px;color:var(--acc)}
.status{display:flex;align-items:center;gap:7px;font-size:12px;font-weight:600;color:var(--dim);background:var(--s1);padding:6px 11px;border-radius:99px}
.status i{width:7px;height:7px;border-radius:50%;background:#3ddc84;box-shadow:0 0 8px rgba(61,220,132,.7)}
.status.off i{background:#ffb020;box-shadow:none}
main{flex:1;overflow-y:auto;-webkit-overflow-scrolling:touch;padding:6px 16px 20px}
section{display:flex;flex-direction:column;gap:16px}

/* Lecture en cours */
.now{background:var(--s1);border:1px solid var(--line);border-radius:20px;padding:14px;display:flex;flex-direction:column;gap:12px}
.art{position:relative;aspect-ratio:16/9;border-radius:12px;overflow:hidden;background:linear-gradient(135deg,#2a2a31,#17171a)}
.art img{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}
.art .glyph{position:absolute;inset:0;display:grid;place-items:center;color:var(--faint)}
.title{font-size:17px;font-weight:700;line-height:1.25;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
.sub{font-size:13px;color:var(--dim);margin-top:3px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.times{display:flex;justify-content:space-between;font-size:11.5px;font-weight:600;color:var(--dim);font-variant-numeric:tabular-nums;margin-top:2px}
input[type=range]{-webkit-appearance:none;appearance:none;width:100%;height:28px;margin:0;background:transparent;--p:0%}
input[type=range]::-webkit-slider-runnable-track{height:5px;border-radius:9px;background:linear-gradient(to right,var(--acc) var(--p),var(--s3) var(--p))}
input[type=range]::-moz-range-track{height:5px;border-radius:9px;background:var(--s3)}
input[type=range]::-moz-range-progress{height:5px;border-radius:9px;background:var(--acc)}
input[type=range]::-webkit-slider-thumb{-webkit-appearance:none;width:18px;height:18px;border-radius:50%;background:#fff;margin-top:-6.5px;box-shadow:0 2px 8px rgba(0,0,0,.5)}
input[type=range]::-moz-range-thumb{width:18px;height:18px;border:0;border-radius:50%;background:#fff}
input.vol{--acc:#fff}
.transport{display:flex;align-items:center;justify-content:space-between;padding:0 4px}
.tb{width:52px;height:52px;border-radius:50%;display:grid;place-items:center;color:#fff;transition:transform .08s,background .15s}
.tb:active,.tb.on{transform:scale(.9);background:var(--s2)}
.tb:disabled{color:var(--faint)}
.tb.main{width:68px;height:68px;background:#fff;color:#000}
.tb.main:active{background:#ddd}
.unskip{align-self:center;border:1px solid var(--line,rgba(255,255,255,.18));background:rgba(56,209,107,.14);color:inherit;border-radius:999px;padding:10px 18px;font:600 15px/1 inherit;font-family:inherit}
.unskip[hidden]{display:none}
.volume{display:flex;align-items:center;gap:10px;color:var(--dim)}
.ghost{align-self:center;font-size:13px;font-weight:600;color:var(--dim);padding:8px 14px;border-radius:99px;background:var(--s2)}
.ghost:active{background:var(--s3)}
.idle{background:var(--s1);border:1px dashed var(--line);border-radius:20px;padding:18px;text-align:center;color:var(--dim);font-size:13.5px}
.idle b{display:block;color:#fff;font-size:15px;margin-bottom:3px}

/* Croix directionnelle */
.pad{position:relative;width:min(74vw,290px);aspect-ratio:1;margin:4px auto 0;border-radius:50%;background:radial-gradient(circle at 50% 35%,#2a2a31,#151518);border:1px solid var(--line);box-shadow:0 18px 40px rgba(0,0,0,.5),inset 0 1px 0 rgba(255,255,255,.06)}
.pad button,.key[data-repeat]{touch-action:none}
.pad button{position:absolute;display:grid;place-items:center;color:var(--dim);transition:color .1s,transform .08s}
.pad button:active,.pad button.on{color:#fff;transform:scale(.92)}
.pad .u,.pad .d{left:30%;width:40%;height:32%}
.pad .l,.pad .r{top:30%;height:40%;width:32%}
.pad .u{top:0}.pad .d{bottom:0}.pad .l{left:0}.pad .r{right:0}
.pad .ok{left:31%;top:31%;width:38%;height:38%;border-radius:50%;background:var(--s3);color:#fff;font-weight:800;font-size:17px;letter-spacing:.5px;box-shadow:0 6px 18px rgba(0,0,0,.45),inset 0 1px 0 rgba(255,255,255,.1)}
.pad .ok:active,.pad .ok.on{background:var(--acc)}
.keys{display:grid;grid-template-columns:repeat(3,1fr);gap:10px}
.key{height:50px;border-radius:14px;background:var(--s1);border:1px solid var(--line);display:flex;align-items:center;justify-content:center;gap:7px;font-size:13.5px;font-weight:600;color:var(--dim)}
.key:active,.key.on{background:var(--s2);color:#fff}
.key.lit{color:var(--acc);border-color:rgba(250,60,32,.45)}
.label{font-size:10.5px;font-weight:800;letter-spacing:1.4px;color:var(--faint);margin:6px 4px -6px}
.chips{display:flex;gap:8px;overflow-x:auto;padding-bottom:2px;scrollbar-width:none}
.chips::-webkit-scrollbar{display:none}
.chip{flex:none;padding:9px 14px;border-radius:99px;background:var(--s1);border:1px solid var(--line);font-size:13px;font-weight:600;color:var(--dim)}
.chip.sel{background:#fff;color:#000;border-color:#fff}

/* Parcourir */
.search{display:flex;align-items:center;gap:10px;background:var(--s1);border:1px solid var(--line);border-radius:14px;padding:0 14px;color:var(--dim)}
.search:focus-within{border-color:rgba(255,255,255,.35)}
.search input{flex:1;min-width:0;height:48px;background:none;border:0;outline:0;color:#fff;font:inherit;font-size:16px;-webkit-user-select:text;user-select:text}
.search input::placeholder{color:var(--faint)}
.seg{display:grid;grid-template-columns:repeat(3,1fr);background:var(--s1);border-radius:12px;padding:3px}
.seg button{height:36px;border-radius:9px;font-size:13px;font-weight:600;color:var(--dim)}
.seg button.sel{background:var(--s3);color:#fff}
.list{display:flex;flex-direction:column;gap:4px}
.item{display:flex;gap:12px;align-items:center;padding:8px;border-radius:14px;text-align:left;width:100%}
.item:active{background:var(--s1)}
.item .th{position:relative;flex:none;width:124px;aspect-ratio:16/9;border-radius:9px;overflow:hidden;background:var(--s2)}
.item .th img{width:100%;height:100%;object-fit:cover;display:block}
.item .th span{position:absolute;right:4px;bottom:4px;font-size:10.5px;font-weight:700;background:rgba(0,0,0,.78);padding:1px 5px;border-radius:4px;font-variant-numeric:tabular-nums}
.item .t{font-size:14px;font-weight:600;line-height:1.25;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
.item .m{font-size:12px;color:var(--dim);margin-top:3px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.item>div:last-child{min-width:0}
.line{display:flex;align-items:center;gap:2px}
.line .item{flex:1;min-width:0}
.qb{flex:none;width:44px;height:44px;border-radius:50%;display:grid;place-items:center;color:var(--dim);font-size:22px;font-weight:500;line-height:1}
.qb:active{background:var(--s1);color:#fff}
.qall{align-self:flex-start;margin:0 0 8px 8px;padding:9px 16px;border-radius:99px;background:#fff;color:#000;font-size:13px;font-weight:700}
.empty{text-align:center;color:var(--dim);font-size:13.5px;padding:34px 20px}
.spin{width:22px;height:22px;border-radius:50%;border:2.5px solid var(--s3);border-top-color:#fff;margin:34px auto;animation:sp .8s linear infinite}
@keyframes sp{to{transform:rotate(360deg)}}

nav{display:grid;grid-template-columns:1fr 1fr;border-top:1px solid var(--line);background:rgba(11,11,13,.92);padding:6px 16px calc(env(safe-area-inset-bottom) + 6px)}
nav button{display:flex;flex-direction:column;align-items:center;gap:3px;padding:6px 0;font-size:10.5px;font-weight:700;color:var(--faint)}
nav button.sel{color:#fff}
.toast{position:fixed;left:50%;bottom:calc(env(safe-area-inset-bottom) + 86px);transform:translate(-50%,12px);background:#fff;color:#000;font-size:13px;font-weight:700;padding:9px 16px;border-radius:99px;opacity:0;pointer-events:none;transition:opacity .2s,transform .2s;white-space:nowrap;max-width:90vw;overflow:hidden;text-overflow:ellipsis}
.toast.show{opacity:1;transform:translate(-50%,0)}
.gate{position:fixed;inset:0;background:var(--bg);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;padding:32px;text-align:center}
.gate h1{margin:0;font-size:20px}
.gate p{margin:0;color:var(--dim);max-width:300px}
</style>
</head>
<body>
<div id="app">
  <header>
    <div class="brand">LUMIO</div>
    <div class="status off" id="status"><i></i><span id="statusText">\#(h(L("Connexion…")))</span></div>
  </header>

  <main>
    <section id="viewRemote">
      <div class="now" id="now" hidden>
        <div class="art">
          <div class="glyph"><svg width="42" height="42" viewBox="0 0 24 24"><rect x="3" y="5" width="18" height="12" rx="2"/><path d="M8 21h8M12 17v4"/></svg></div>
          <img id="art" alt="" hidden>
        </div>
        <div>
          <div class="title" id="title"></div>
          <div class="sub" id="sub"></div>
        </div>
        <div>
          <input type="range" id="seek" min="0" max="1000" value="0" aria-label="\#(h(L("Position")))">
          <div class="times"><span id="tNow">0:00</span><span id="tLeft">0:00</span></div>
        </div>
        <div class="transport">
          <button class="tb" data-c="seekby" data-v="-10" aria-label="\#(h(L("Reculer de 10 secondes")))"><svg width="30" height="30" viewBox="0 0 24 24"><path d="M4 4v5h5"/><path d="M4.6 9A8 8 0 1 1 4 13"/><text x="12" y="16" text-anchor="middle" font-size="7" font-weight="700" fill="currentColor" stroke="none">10</text></svg></button>
          <button class="tb main" id="play" data-c="toggle" aria-label="\#(h(L("Lecture ou pause")))"><svg class="f" width="30" height="30" viewBox="0 0 24 24"><path id="playIcon" d="M8 5v14l11-7z"/></svg></button>
          <button class="tb" data-c="seekby" data-v="10" aria-label="\#(h(L("Avancer de 10 secondes")))"><svg width="30" height="30" viewBox="0 0 24 24"><path d="M20 4v5h-5"/><path d="M19.4 9A8 8 0 1 0 20 13"/><text x="12" y="16" text-anchor="middle" font-size="7" font-weight="700" fill="currentColor" stroke="none">10</text></svg></button>
          <button class="tb" id="next" data-c="next" aria-label="\#(h(L("Vidéo suivante")))"><svg class="f" width="28" height="28" viewBox="0 0 24 24"><path d="M6 5v14l10-7zM17 5h2v14h-2z"/></svg></button>
        </div>
        <button class="unskip" id="unskip" data-c="unskip" hidden></button>
        <div class="volume">
          <button data-c="mute" aria-label="\#(h(L("Couper le son")))"><svg width="22" height="22" viewBox="0 0 24 24"><path d="M11 5 6 9H3v6h3l5 4z" class="f" fill="currentColor"/><path id="volWave" d="M15.5 8.5a5 5 0 0 1 0 7M18.5 5.5a9 9 0 0 1 0 13"/></svg></button>
          <input type="range" class="vol" id="vol" min="0" max="100" value="100" aria-label="\#(h(L("Volume")))">
        </div>
        <button class="ghost" data-c="close">\#(h(L("Arrêter la lecture")))</button>
      </div>

      <div class="idle" id="idle"><b>\#(h(L("Rien en lecture")))</b><span id="idleText">\#(h(L("Choisissez une vidéo avec la croix ou dans « Parcourir ».")))</span></div>

      <div class="pad">
        <button class="u" data-k="up" aria-label="\#(h(L("Haut")))"><svg width="30" height="30" viewBox="0 0 24 24"><path d="m6 15 6-6 6 6"/></svg></button>
        <button class="l" data-k="left" aria-label="\#(h(L("Gauche")))"><svg width="30" height="30" viewBox="0 0 24 24"><path d="m15 6-6 6 6 6"/></svg></button>
        <button class="ok" data-k="ok">\#(h(L("OK")))</button>
        <button class="r" data-k="right" aria-label="\#(h(L("Droite")))"><svg width="30" height="30" viewBox="0 0 24 24"><path d="m9 6 6 6-6 6"/></svg></button>
        <button class="d" data-k="down" aria-label="\#(h(L("Bas")))"><svg width="30" height="30" viewBox="0 0 24 24"><path d="m6 9 6 6 6-6"/></svg></button>
      </div>

      <div class="keys">
        <button class="key" data-k="back"><svg width="18" height="18" viewBox="0 0 24 24"><path d="M9 14 4 9l5-5"/><path d="M4 9h10a6 6 0 0 1 0 12h-3"/></svg>\#(h(L("Retour")))</button>
        <button class="key" data-c="scroll" data-v="-0.8" data-repeat><svg width="18" height="18" viewBox="0 0 24 24"><path d="m6 11 6-6 6 6M6 19l6-6 6 6"/></svg>\#(h(L("Page")))</button>
        <button class="key" data-c="scroll" data-v="0.8" data-repeat><svg width="18" height="18" viewBox="0 0 24 24"><path d="m6 5 6 6 6-6M6 13l6 6 6-6"/></svg>\#(h(L("Page")))</button>
      </div>

      <div class="label">\#(h(L("ALLER À")))</div>
      <div class="chips" id="tabs">
        <button class="chip" data-tab="home">\#(h(L("Accueil")))</button>
        <button class="chip" data-tab="subscriptions">\#(h(L("Abonnements")))</button>
        <button class="chip" data-tab="categories">\#(h(L("Catégories")))</button>
        <button class="chip" data-tab="local">\#(h(L("Films et séries")))</button>
        <button class="chip" data-tab="library">\#(h(L("Bibliothèque")))</button>
        <button class="chip" data-tab="downloads">\#(h(L("Téléchargements")))</button>
      </div>
      <div class="keys" style="grid-template-columns:1fr">
        <button class="key" id="tv" data-c="tv"><svg width="18" height="18" viewBox="0 0 24 24"><rect x="3" y="5" width="18" height="12" rx="2"/><path d="M8 21h8M12 17v4"/></svg><span id="tvText">\#(h(L("Mode TV")))</span></button>
      </div>
    </section>

    <section id="viewBrowse" hidden>
      <form class="search" id="searchForm" action="#">
        <svg width="18" height="18" viewBox="0 0 24 24"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>
        <input id="q" type="search" enterkeyhint="search" autocomplete="off" autocapitalize="none" autocorrect="off" spellcheck="false" maxlength="200" placeholder="\#(h(L("Titres, chaînes ou lien")))">
      </form>
      <div class="seg" id="seg">
        <button data-list="results" class="sel">\#(h(L("Résultats")))</button>
        <button data-list="subs">\#(h(L("Abonnements")))</button>
        <button data-list="later">\#(h(L("Plus tard")))</button>
        <button data-list="queue">\#(h(L("File")))</button>
      </div>
      <div class="list" id="list"></div>
    </section>
  </main>

  <nav>
    <button id="navRemote" class="sel"><svg width="24" height="24" viewBox="0 0 24 24"><rect x="7" y="2" width="10" height="20" rx="3"/><circle cx="12" cy="8" r="2.2"/><path d="M12 14v.01M12 17.5v.01"/></svg>\#(h(L("Télécommande")))</button>
    <button id="navBrowse"><svg width="24" height="24" viewBox="0 0 24 24"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>\#(h(L("Parcourir")))</button>
  </nav>
</div>

<div class="toast" id="toast"></div>
<div class="gate" id="gate" hidden><h1 id="gateTitle"></h1><p id="gateText"></p></div>

<script>
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  // Textes de la page, dans la langue de Lumio.
  var T = \#(scriptTexts);
  function fmt(text, value) { return text.replace('{0}', function () { return String(value); }); }
  var KEY = 'lumio-remote-token';
  var token = '';
  try {
    // Le jeton reste dans l'adresse : un raccourci posé sur l'écran d'accueil le garde avec lui.
    if (location.hash.length > 1) {
      token = decodeURIComponent(location.hash.slice(1));
      localStorage.setItem(KEY, token);
    } else {
      token = localStorage.getItem(KEY) || '';
    }
  } catch (e) { token = location.hash.slice(1); }

  var state = null, failures = 0, timer = null, seeking = false, volTouched = 0;
  var listName = 'results', listStamp = '', listLoaded = '';
  var clock = { time: 0, at: 0, playing: false, duration: 0 };

  function gate(title, text) {
    $('gateTitle').textContent = title;
    $('gateText').textContent = text;
    $('gate').hidden = false;
  }
  if (!token) {
    gate(T.gateMissing, T.gateMissingText);
    return;
  }

  function api(path, body) {
    var options = { headers: { 'X-Lumio-Token': token }, cache: 'no-store' };
    if (body) {
      options.method = 'POST';
      options.headers['Content-Type'] = 'application/json';
      options.body = JSON.stringify(body);
    }
    return fetch(path, options).then(function (response) {
      if (response.status === 401) {
        try { localStorage.removeItem(KEY); } catch (e) {}
        clearTimeout(timer);
        gate(T.gateExpired, T.gateExpiredText);
        throw new Error('401');
      }
      if (!response.ok) throw new Error(String(response.status));
      return response.json();
    });
  }

  function online(ok) {
    $('status').classList.toggle('off', !ok);
    $('statusText').textContent = ok ? T.connected : T.offline;
  }

  function send(command, value) {
    if (navigator.vibrate) navigator.vibrate(8);
    var body = { c: command };
    if (value !== undefined) body.v = value;
    return api('/api/cmd', body).then(function (next) { failures = 0; online(true); render(next); return next; })
      .catch(function (error) { if (error.message !== '401') toast(T.notSent); });
  }

  function poll() {
    clearTimeout(timer);
    if (document.hidden) return;
    api('/api/state').then(function (next) { failures = 0; online(true); render(next); })
      .catch(function () { if (++failures >= 2) online(false); })
      .then(function () { timer = setTimeout(poll, 1000); });
  }
  document.addEventListener('visibilitychange', poll);

  function clockText(seconds) {
    seconds = Math.max(0, Math.floor(seconds || 0));
    var h = Math.floor(seconds / 3600), m = Math.floor(seconds % 3600 / 60), s = seconds % 60;
    return (h ? h + ':' + (m < 10 ? '0' : '') : '') + m + ':' + (s < 10 ? '0' : '') + s;
  }
  function fill(input) {
    var span = input.max - input.min;
    input.style.setProperty('--p', (span ? (input.value - input.min) / span * 100 : 0) + '%');
  }
  function toast(text) {
    var node = $('toast');
    node.textContent = text;
    node.classList.add('show');
    clearTimeout(toast.t);
    toast.t = setTimeout(function () { node.classList.remove('show'); }, 1800);
  }

  var shownArt = null;
  function render(next) {
    state = next;
    var player = next.player;
    $('now').hidden = !player;
    $('idle').hidden = !!player;
    $('idleText').textContent = next.loading ? T.preparing : T.idle;
    if (player) {
      $('title').textContent = player.title;
      $('sub').textContent = player.chapter ? player.channel + ' · ' + player.chapter : player.channel;
      if (shownArt !== player.thumb) {
        shownArt = player.thumb;
        var art = $('art');
        art.hidden = true;
        if (player.thumb) { art.onload = function () { art.hidden = false; }; art.src = player.thumb; }
        else art.removeAttribute('src');
      }
      $('playIcon').setAttribute('d', player.playing ? 'M7 5h4v14H7zM13 5h4v14h-4z' : 'M8 5v14l11-7z');
      $('next').disabled = !player.hasNext;
      $('unskip').hidden = !player.skipped && !player.skippable;
      $('unskip').dataset.c = player.skipped ? 'unskip' : 'skipnow';
      if (player.skipped) $('unskip').textContent = fmt(T.skippedBack, player.skipped);
      else if (player.skippable) $('unskip').textContent = player.skippable;
      $('volWave').style.display = player.volume > 0 ? '' : 'none';
      if (Date.now() - volTouched > 1500) { $('vol').value = Math.round((player.volume || 0) * 100); fill($('vol')); }
      clock = { time: player.time || 0, at: Date.now(), playing: !!player.playing && !player.buffering, duration: player.duration || 0 };
      paint();
    }
    var chips = $('tabs').children;
    for (var i = 0; i < chips.length; i++) chips[i].classList.toggle('sel', !player && chips[i].dataset.tab === next.tab);
    $('tv').classList.toggle('lit', !!next.tv);
    $('tvText').textContent = next.tv ? T.tvExit : T.tvMode;
    syncList();
  }

  // Entre deux relevés, l'heure avance toute seule pour que la barre reste fluide.
  function paint() {
    if (!state || !state.player || seeking) return;
    var now = clock.time + (clock.playing ? (Date.now() - clock.at) / 1000 : 0);
    if (clock.duration > 0) now = Math.min(now, clock.duration);
    $('seek').value = clock.duration > 0 ? Math.round(now / clock.duration * 1000) : 0;
    fill($('seek'));
    $('tNow').textContent = clockText(now);
    $('tLeft').textContent = clock.duration > 0 ? '−' + clockText(clock.duration - now) : '';
  }
  setInterval(paint, 250);

  $('seek').addEventListener('input', function () {
    seeking = true;
    fill(this);
    $('tNow').textContent = clockText(clock.duration * this.value / 1000);
  });
  $('seek').addEventListener('change', function () {
    var fraction = this.value / 1000;
    clock = { time: clock.duration * fraction, at: Date.now(), playing: clock.playing, duration: clock.duration };
    seeking = false;
    send('seekto', fraction);
  });
  var volTimer = null;
  $('vol').addEventListener('input', function () {
    var input = this;
    volTouched = Date.now();
    fill(input);
    clearTimeout(volTimer);
    volTimer = setTimeout(function () { api('/api/cmd', { c: 'volume', v: input.value / 100 }).catch(function () {}); }, 90);
  });

  // Boutons : un appui envoie la commande ; maintenir une flèche la répète.
  function act(button) {
    if (button.dataset.k) return send('key', button.dataset.k);
    if (button.dataset.tab) return send('tab', button.dataset.tab);
    if (button.dataset.c) {
      var value = button.dataset.v;
      return send(button.dataset.c, value === undefined ? undefined : Number(value));
    }
  }
  // Un bouton ordinaire agit au relâchement (un défilement qui part d'un bouton n'envoie rien).
  // Seules les flèches et les touches « Page » agissent dès l'appui, et se répètent si on les maintient.
  var held = null, lastPress = 0;
  function instant(button) {
    return button.hasAttribute('data-repeat') || /^(up|down|left|right)$/.test(button.dataset.k || '');
  }
  function find(event) {
    var button = event.target.closest('button[data-k],button[data-c],button[data-tab]');
    return button && !button.disabled ? button : null;
  }
  function release() {
    if (!held) return;
    clearTimeout(held.wait); clearInterval(held.loop);
    held.button.classList.remove('on');
    held = null;
  }
  document.addEventListener('pointerdown', function (event) {
    var button = find(event);
    if (!button || !instant(button)) return;
    event.preventDefault();
    release();
    lastPress = Date.now();
    button.classList.add('on');
    act(button);
    held = { button: button };
    held.wait = setTimeout(function () { held.loop = setInterval(function () { act(button); }, 150); }, 420);
  });
  ['pointerup', 'pointercancel', 'pointerleave'].forEach(function (name) { document.addEventListener(name, release); });
  window.addEventListener('blur', release);
  document.addEventListener('click', function (event) {
    var button = find(event);
    if (!button) return;
    // Une flèche a déjà agi à l'appui ; le clic qui suit ne compte pas une seconde fois.
    if (instant(button) && Date.now() - lastPress < 800) return;
    act(button);
  });

  // Parcourir
  function show(view) {
    $('viewRemote').hidden = view !== 'remote';
    $('viewBrowse').hidden = view !== 'browse';
    $('navRemote').classList.toggle('sel', view === 'remote');
    $('navBrowse').classList.toggle('sel', view === 'browse');
    if (view === 'browse') syncList(true);
  }
  $('navRemote').addEventListener('click', function () { show('remote'); });
  $('navBrowse').addEventListener('click', function () { show('browse'); });

  $('searchForm').addEventListener('submit', function (event) {
    event.preventDefault();
    var text = $('q').value.trim();
    if (!text) return;
    $('q').blur();
    pick('results');
    listLoaded = '';
    message(null, true);
    send('search', text);
  });
  $('seg').addEventListener('click', function (event) {
    var button = event.target.closest('button[data-list]');
    if (button) { pick(button.dataset.list); syncList(true); }
  });
  function pick(name) {
    listName = name;
    var buttons = $('seg').children;
    for (var i = 0; i < buttons.length; i++) buttons[i].classList.toggle('sel', buttons[i].dataset.list === name);
  }
  function message(text, busy) {
    var list = $('list');
    list.textContent = '';
    var node = document.createElement('div');
    node.className = busy ? 'spin' : 'empty';
    if (!busy) node.textContent = text;
    list.appendChild(node);
  }
  function syncList(force) {
    if (!state || $('viewBrowse').hidden) return;
    var stamp = listName === 'results' ? 'r|' + state.search.stamp + '|' + state.search.busy
      : listName === 'queue' ? 'q|' + state.queueStamp : listName + '|' + state.counts[listName];
    if (!force && stamp === listStamp) return;
    listStamp = stamp;
    if (listName === 'results') {
      if (state.search.busy) return message(null, true);
      if (state.search.error) return message(state.search.error);
      if (!state.search.query) return message(T.searchHint);
    }
    var wanted = listName;
    api('/api/list?name=' + wanted).then(function (data) {
      if (wanted !== listName) return;
      if (!data.items.length) {
        return message(wanted === 'results' ? T.noResults : wanted === 'subs' ? T.noSubs
          : wanted === 'queue' ? T.queueEmpty : T.laterEmpty);
      }
      var list = $('list');
      list.textContent = '';
      if (wanted === 'queue') {
        var all = document.createElement('button');
        all.className = 'qall';
        all.textContent = T.playAll;
        all.addEventListener('click', function () {
          send('playqueue').then(function (next) { if (next) { toast(T.starting); show('remote'); } });
        });
        list.appendChild(all);
      }
      data.items.forEach(function (item) { list.appendChild(row(item, wanted === 'queue')); });
    }).catch(function () {});
  }
  function row(item, queued) {
    var line = document.createElement('div');
    line.className = 'line';
    var side = document.createElement('button');
    side.className = 'qb';
    side.textContent = queued ? '−' : '+';
    side.setAttribute('aria-label', queued ? T.unqueue : T.enqueue);
    side.addEventListener('click', function () {
      send(queued ? 'unqueue' : 'queue', item.id).then(function (next) {
        if (!next) return;
        if (queued) syncList(true); else toast(fmt(T.queued, next.counts.queue));
      });
    });
    var button = document.createElement('button');
    button.className = 'item';
    var thumb = document.createElement('div');
    thumb.className = 'th';
    if (item.thumb) {
      var image = document.createElement('img');
      image.loading = 'lazy'; image.alt = ''; image.src = item.thumb;
      thumb.appendChild(image);
    }
    if (item.duration) {
      var length = document.createElement('span');
      length.textContent = item.duration;
      thumb.appendChild(length);
    }
    var text = document.createElement('div');
    var title = document.createElement('div'); title.className = 't'; title.textContent = item.title;
    var meta = document.createElement('div'); meta.className = 'm'; meta.textContent = item.meta;
    text.appendChild(title); text.appendChild(meta);
    button.appendChild(thumb); button.appendChild(text);
    button.addEventListener('click', function () {
      send('watch', item.id).then(function (next) { if (next) { toast(T.starting); show('remote'); } });
    });
    line.appendChild(button); line.appendChild(side);
    return line;
  }

  poll();
})();
</script>
</body>
</html>
"""#
}
