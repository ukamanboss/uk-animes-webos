#!/data/data/com.termux/files/usr/bin/bash
set -e

OWNER="ukamanboss"
REPO_NAME="uk-animes-webos"
FULL_REPO="$OWNER/$REPO_NAME"
APP_DIR="webos-app"

mkdir -p "$APP_DIR" .github/workflows

echo "[1/6] Detecting backend API URL from Android project..."
API_BASE=$(python3 -c '
import glob, re
urls = []
for p in glob.glob("/data/data/com.termux/files/home/workspace/uk-animes-app/app/src/main/java/com/ukanimes/stream/data/**/*.kt", recursive=True):
    txt = open(p, encoding="utf-8", errors="ignore").read()
    for u in re.findall(r"https?://[a-zA-Z0-9._:/-]+", txt):
        if any(x in u for x in ["github", "bauval", "auctionr", "t.me", "telegram", "w3.org", "schemas"]):
            continue
        urls.append(u.rstrip("/"))
print(urls[0] if urls else "https://www.ukanimes.in")
' 2>/dev/null || echo "https://www.ukanimes.in")
echo ">>> Using API Base: $API_BASE"

echo "[2/6] Generating crisp UK ANIMES PNG icons (80x80 & 130x130)..."
python3 -c '
import struct, zlib

def write_png(path, w, h):
    bg = (0, 0, 0)
    red = (229, 9, 20)
    white = (255, 255, 255)
    grid = [[bg for _ in range(w)] for _ in range(h)]

    def fill_rect(x0, y0, x1, y1, col):
        for y in range(max(0, int(y0)), min(h, int(y1))):
            for x in range(max(0, int(x0)), min(w, int(x1))):
                grid[y][x] = col

    # Subtle red border
    b = max(2, w // 26)
    fill_rect(0, 0, w, b, red)
    fill_rect(0, h - b, w, h, red)
    fill_rect(0, 0, b, h, red)
    fill_rect(w - b, 0, w, h, red)

    # Letter U (left half) in #E50914
    t = max(3, w // 11)
    y_top, y_bot = int(h * 0.24), int(h * 0.76)
    u_l, u_r = int(w * 0.14), int(w * 0.45)
    fill_rect(u_l, y_top, u_l + t, y_bot, red)
    fill_rect(u_r - t, y_top, u_r, y_bot, red)
    fill_rect(u_l, y_bot - t, u_r, y_bot, red)

    # Letter K (right half) in crisp White
    k_l, k_r = int(w * 0.54), int(w * 0.86)
    fill_rect(k_l, y_top, k_l + t, y_bot, white)
    mid_y = (y_top + y_bot) // 2
    steps = max(1, (y_bot - y_top) // 2)
    for i in range(steps):
        frac = i / float(steps)
        x_pos = int(k_l + t + frac * (k_r - k_l - t))
        fill_rect(x_pos - t // 2, mid_y - i, x_pos + t // 2, mid_y - i + t, white)
        fill_rect(x_pos - t // 2, mid_y + i - t // 2, x_pos + t // 2, mid_y + i + t // 2, white)

    raw = bytearray()
    for row in grid:
        raw.append(0)
        for r, g, bl in row:
            raw.extend((r, g, bl))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)

write_png("webos-app/icon.png", 80, 80)
write_png("webos-app/largeIcon.png", 130, 130)
print(">>> Generated icon.png (80x80) and largeIcon.png (130x130).")
'

echo "[3/6] Writing appinfo.json & webos-app files..."
cat << 'EOF' > "$APP_DIR/appinfo.json"
{
  "id": "com.ukanimes.webos",
  "version": "1.0.0",
  "vendor": "UK AMAN BOSS",
  "type": "web",
  "main": "index.html",
  "title": "UK ANIMES",
  "icon": "icon.png",
  "largeIcon": "largeIcon.png",
  "bgColor": "#000000",
  "iconColor": "#000000",
  "resolution": "1920x1080",
  "disableBackHistoryAPI": true,
  "handlesRelaunch": true
}
EOF

cat << EOF > "$APP_DIR/config.js"
window.UK_CONFIG = {
  DEFAULT_API_BASE: "$API_BASE",
  VERSION: "1.0.0"
};
EOF

cat << 'EOF' > "$APP_DIR/index.html"
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=1920, height=1080, initial-scale=1.0" />
  <title>UK ANIMES</title>
  <link rel="stylesheet" href="style.css" />
  <script src="config.js"></script>
  <script src="https://cdn.jsdelivr.net/npm/hls.js@1.5.17/dist/hls.min.js" defer></script>
  <script src="app.js" defer></script>
</head>
<body>
  <canvas id="weatherCanvas"></canvas>

  <!-- Top Navigation Bar -->
  <header class="topbar">
    <div class="brand">
      <span class="brand-red">UK</span><span class="brand-white">ANIMES</span>
      <span class="tv-badge">TV</span>
    </div>
    <nav class="nav-row" id="topNav">
      <button class="nav-btn focusable active" data-action="tab" data-tab="home">Home</button>
      <button class="nav-btn focusable" data-action="tab" data-tab="search">Search</button>
      <button class="nav-btn focusable" data-action="tab" data-tab="watchlist">Watchlist</button>
      <button class="nav-btn focusable" data-action="weather" id="weatherBtn">Weather: Off</button>
      <button class="nav-btn focusable" data-action="tab" data-tab="settings">Settings</button>
    </nav>
  </header>

  <!-- Main Content Area -->
  <main id="mainView" class="main-view">
    <div class="loader">Loading UK ANIMES...</div>
  </main>

  <!-- Detail Modal Overlay -->
  <section id="detailModal" class="modal hidden">
    <div class="detail-shell" id="detailContent"></div>
  </section>

  <!-- Fullscreen TV Player Overlay -->
  <section id="playerModal" class="player-modal hidden">
    <video id="tvVideo" autoplay playsinline></video>
    <div id="playerHud" class="player-hud">
      <div class="hud-top">
        <button class="hud-btn focusable" data-action="close-player">Back</button>
        <div id="playerTitle" class="player-title">Now Playing</div>
      </div>
      <div class="hud-bottom">
        <div class="progress-wrap">
          <div id="progressFill" class="progress-fill"></div>
        </div>
        <div class="hud-controls">
          <button class="hud-btn focusable" data-action="seek" data-sec="-10">-10s</button>
          <button class="hud-btn primary focusable" data-action="toggle-play" id="playPauseBtn">Pause</button>
          <button class="hud-btn focusable" data-action="seek" data-sec="10">+10s</button>
          <button class="hud-btn focusable" data-action="seek" data-sec="85">+85s Skip</button>
          <button class="hud-btn focusable" data-action="next-ep" id="nextEpBtn">Next Ep</button>
          <span id="timeLabel" class="time-label">00:00 / 00:00</span>
        </div>
      </div>
    </div>
  </section>

  <div id="toast" class="toast hidden"></div>
</body>
</html>
EOF

cat << 'EOF' > "$APP_DIR/style.css"
:root {
  --bg: #000000;
  --surface: #0e0e0e;
  --card: #141414;
  --border: #262626;
  --red: #e50914;
  --text: #ffffff;
  --muted: #a3a3a3;
}

* { box-sizing: border-box; margin: 0; padding: 0; }

html, body {
  width: 1920px;
  height: 1080px;
  overflow: hidden;
  background: var(--bg);
  color: var(--text);
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
}

#weatherCanvas {
  position: fixed;
  inset: 0;
  width: 1920px;
  height: 1080px;
  pointer-events: none;
  z-index: 50;
}

.topbar {
  height: 92px;
  padding: 0 56px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  background: linear-gradient(180deg, rgba(0,0,0,0.95) 0%, rgba(0,0,0,0.6) 100%);
  border-bottom: 1px solid #181818;
  position: relative;
  z-index: 20;
}

.brand { font-size: 34px; font-weight: 900; letter-spacing: 2px; display: flex; align-items: center; gap: 10px; }
.brand-red { color: var(--red); }
.tv-badge {
  font-size: 14px;
  font-weight: 800;
  padding: 4px 10px;
  border-radius: 6px;
  background: rgba(229, 9, 20, 0.2);
  border: 1px solid var(--red);
  color: #fff;
}

.nav-row { display: flex; gap: 14px; }

.nav-btn, .cta-btn, .hud-btn {
  background: var(--card);
  color: var(--text);
  border: 2px solid var(--border);
  border-radius: 14px;
  padding: 12px 26px;
  font-size: 20px;
  font-weight: 700;
  cursor: pointer;
  transition: transform 0.16s ease, border-color 0.16s ease, background 0.16s ease;
  outline: none;
}

.nav-btn.active { background: rgba(229, 9, 20, 0.2); border-color: var(--red); }
.cta-btn.primary, .hud-btn.primary { background: var(--red); border-color: var(--red); }

.focusable.focused, .focusable:focus {
  transform: scale(1.06);
  border-color: var(--red) !important;
  box-shadow: 0 0 0 4px rgba(229, 9, 20, 0.45);
  z-index: 5;
}

.main-view {
  height: calc(1080px - 92px);
  overflow-y: auto;
  padding: 28px 56px 64px;
  scroll-behavior: smooth;
}
.main-view::-webkit-scrollbar { display: none; }

.hero {
  position: relative;
  height: 430px;
  border-radius: 24px;
  overflow: hidden;
  border: 1px solid var(--border);
  margin-bottom: 34px;
  background: var(--surface);
  display: flex;
  align-items: flex-end;
  padding: 42px;
}

.hero-bg {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  object-fit: cover;
  opacity: 0.48;
}

.hero-grad {
  position: absolute;
  inset: 0;
  background: linear-gradient(90deg, rgba(0,0,0,0.95) 0%, rgba(0,0,0,0.55) 55%, rgba(0,0,0,0.15) 100%),
              linear-gradient(0deg, rgba(0,0,0,0.96) 0%, transparent 65%);
}

.hero-body { position: relative; z-index: 2; max-width: 920px; }
.hero-title { font-size: 46px; font-weight: 900; margin-bottom: 12px; }
.hero-desc { font-size: 20px; color: var(--muted); line-height: 1.45; margin-bottom: 24px; max-height: 88px; overflow: hidden; }
.hero-actions { display: flex; gap: 16px; }

.section-title {
  font-size: 26px;
  font-weight: 800;
  margin: 26px 0 16px;
  padding-left: 14px;
  border-left: 5px solid var(--red);
}

.rail {
  display: flex;
  gap: 22px;
  overflow-x: auto;
  padding: 10px 6px 18px;
}
.rail::-webkit-scrollbar { display: none; }

.grid {
  display: grid;
  grid-template-columns: repeat(6, 1fr);
  gap: 24px;
  padding: 12px 4px;
}

.card {
  flex: 0 0 230px;
  background: var(--card);
  border: 2px solid var(--border);
  border-radius: 16px;
  overflow: hidden;
  cursor: pointer;
  transition: transform 0.16s ease, border-color 0.16s ease;
}
.grid .card { width: 100%; }

.card img { width: 100%; height: 320px; object-fit: cover; display: block; background: #111; }
.card-meta { padding: 12px 14px; }
.card-title { font-size: 18px; font-weight: 700; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.card-sub { font-size: 14px; color: var(--muted); margin-top: 4px; }

.search-bar, .settings-box {
  display: flex;
  gap: 16px;
  align-items: center;
  margin-bottom: 24px;
}

.tv-input {
  flex: 1;
  background: var(--card);
  color: #fff;
  border: 2px solid var(--border);
  border-radius: 14px;
  padding: 16px 22px;
  font-size: 22px;
  outline: none;
}

.modal {
  position: fixed;
  inset: 0;
  background: rgba(0, 0, 0, 0.94);
  z-index: 30;
  padding: 44px 64px;
  overflow-y: auto;
}
.modal.hidden, .player-modal.hidden, .toast.hidden { display: none; }

.detail-header { display: flex; gap: 36px; margin-bottom: 32px; }
.detail-poster { width: 280px; height: 400px; border-radius: 18px; object-fit: cover; border: 2px solid var(--border); }
.detail-info { flex: 1; }
.detail-info h1 { font-size: 42px; font-weight: 900; margin-bottom: 14px; }
.detail-info p { font-size: 20px; color: var(--muted); line-height: 1.5; margin-bottom: 22px; }

.ep-grid {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 20px;
  margin-top: 18px;
}

.ep-card {
  background: var(--card);
  border: 2px solid var(--border);
  border-radius: 14px;
  overflow: hidden;
  cursor: pointer;
}
.ep-thumb-wrap { position: relative; width: 100%; height: 170px; background: #111; }
.ep-thumb-wrap img { width: 100%; height: 100%; object-fit: cover; }
.ep-badge {
  position: absolute;
  bottom: 10px;
  left: 10px;
  background: rgba(229, 9, 20, 0.92);
  color: #fff;
  font-size: 14px;
  font-weight: 800;
  padding: 4px 10px;
  border-radius: 6px;
}
.ep-title { padding: 12px 14px; font-size: 17px; font-weight: 700; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }

.player-modal {
  position: fixed;
  inset: 0;
  background: #000;
  z-index: 40;
}
#tvVideo { width: 1920px; height: 1080px; background: #000; object-fit: contain; }

.player-hud {
  position: absolute;
  inset: 0;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  padding: 36px 52px;
  background: linear-gradient(180deg, rgba(0,0,0,0.8) 0%, transparent 25%, transparent 72%, rgba(0,0,0,0.9) 100%);
  transition: opacity 0.25s ease;
}
.player-hud.faded { opacity: 0; }
.hud-top { display: flex; align-items: center; gap: 22px; }
.player-title { font-size: 28px; font-weight: 800; }
.progress-wrap { width: 100%; height: 8px; background: rgba(255,255,255,0.2); border-radius: 4px; margin-bottom: 18px; overflow: hidden; }
.progress-fill { width: 0%; height: 100%; background: var(--red); }
.hud-controls { display: flex; align-items: center; gap: 16px; }
.time-label { margin-left: auto; font-size: 20px; font-weight: 700; color: var(--muted); }

.loader, .empty-msg { font-size: 24px; color: var(--muted); text-align: center; padding: 80px 0; }

.toast {
  position: fixed;
  bottom: 42px;
  left: 50%;
  transform: translateX(-50%);
  background: rgba(20, 20, 20, 0.96);
  border: 2px solid var(--red);
  color: #fff;
  padding: 14px 28px;
  border-radius: 14px;
  font-size: 20px;
  font-weight: 700;
  z-index: 60;
}
EOF

cat << 'EOF' > "$APP_DIR/app.js"
(function () {
  const STORAGE_API = "uk_webos_api_base";
  const STORAGE_WL = "uk_webos_watchlist";
  const STORAGE_WEATHER = "uk_webos_weather";
  const WEATHERS = ["Off", "Sakura", "Rain", "Snow", "Embers"];

  let state = {
    tab: "home",
    apiBase: (localStorage.getItem(STORAGE_API) || (window.UK_CONFIG && window.UK_CONFIG.DEFAULT_API_BASE) || "https://www.ukanimes.in").replace(/\/+$/, ""),
    weatherIdx: parseInt(localStorage.getItem(STORAGE_WEATHER) || "0", 10) % WEATHERS.length,
    homeSections: [],
    currentDetail: null,
    currentEpisodes: [],
    currentEpIdx: 0,
    hls: null,
    hudTimer: null
  };

  const mainView = document.getElementById("mainView");
  const detailModal = document.getElementById("detailModal");
  const detailContent = document.getElementById("detailContent");
  const playerModal = document.getElementById("playerModal");
  const videoEl = document.getElementById("tvVideo");
  const playerHud = document.getElementById("playerHud");
  const toastEl = document.getElementById("toast");

  function showToast(msg) {
    toastEl.textContent = msg;
    toastEl.classList.remove("hidden");
    clearTimeout(toastEl._t);
    toastEl._t = setTimeout(() => toastEl.classList.add("hidden"), 2400);
  }

  function getWatchlist() {
    try { return JSON.parse(localStorage.getItem(STORAGE_WL) || "[]"); } catch { return []; }
  }

  function toggleWatchlist(item) {
    let list = getWatchlist();
    const exists = list.some(x => String(x.id) === String(item.id));
    list = exists ? list.filter(x => String(x.id) !== String(item.id)) : [item, ...list];
    localStorage.setItem(STORAGE_WL, JSON.stringify(list));
    showToast(exists ? "Removed from Watchlist" : "Added to Watchlist");
    return !exists;
  }

  async function apiGet(paths) {
    for (const p of paths) {
      try {
        const res = await fetch(state.apiBase + p, { headers: { Accept: "application/json" } });
        if (res.ok) return await res.json();
      } catch (_) {}
    }
    throw new Error("API unreachable");
  }

  function normalizeItem(raw) {
    if (!raw || typeof raw !== "object") return null;
    const id = raw.id || raw.subjectId || raw.slug || raw._id || "";
    const title = raw.title || raw.name || "Untitled";
    const poster = (raw.cover && raw.cover.url) || raw.poster || raw.image || raw.thumbnail || "";
    const rating = raw.imdbRatingValue || raw.rating || raw.score || "";
    const desc = raw.description || raw.synopsis || raw.overview || "";
    return { id: String(id), title, poster, rating: String(rating), desc, raw };
  }

  function extractSections(json) {
    const out = [];
    const data = json.data || json;
    if (Array.isArray(data.operatingList)) {
      data.operatingList.forEach(sec => {
        const items = (sec.subjects || sec.items || []).map(normalizeItem).filter(Boolean);
        if (items.length) out.push({ title: sec.title || "Featured", items });
      });
    } else if (Array.isArray(data.sections)) {
      data.sections.forEach(sec => {
        const items = (sec.items || sec.list || []).map(normalizeItem).filter(Boolean);
        if (items.length) out.push({ title: sec.title || "Featured", items });
      });
    } else if (Array.isArray(data.items || data.results || data)) {
      const arr = (data.items || data.results || data).map(normalizeItem).filter(Boolean);
      if (arr.length) out.push({ title: "Featured Anime", items: arr });
    }
    return out;
  }

  async function loadHome() {
    mainView.innerHTML = '<div class="loader">Loading UK ANIMES catalog...</div>';
    try {
      const json = await apiGet(["/api/home", "/home", "/api/trending"]);
      state.homeSections = extractSections(json);
      renderHome();
    } catch (e) {
      mainView.innerHTML = `
        <div class="empty-msg">
          <p>Could not reach API: <b>${state.apiBase}</b></p>
          <p style="margin-top:12px;font-size:18px;">Open <b>Settings</b> tab on top to set your Vercel/Render CORS API URL.</p>
        </div>`;
    }
  }

  function renderHome() {
    if (!state.homeSections.length) {
      mainView.innerHTML = '<div class="empty-msg">No titles found. Check API URL in Settings.</div>';
      return;
    }
    const hero = state.homeSections[0].items[0];
    let html = "";
    if (hero) {
      html += `
        <section class="hero">
          <img class="hero-bg" src="${hero.poster}" alt="" />
          <div class="hero-grad"></div>
          <div class="hero-body">
            <h1 class="hero-title">${hero.title}</h1>
            <p class="hero-desc">${hero.desc || "Stream HD Anime in Hindi & Sub on LG webOS TV."}</p>
            <div class="hero-actions">
              <button class="cta-btn primary focusable" data-action="open-detail" data-sec="0" data-idx="0">Play / Episodes</button>
              <button class="cta-btn focusable" data-action="wl-hero">Add Watchlist</button>
            </div>
          </div>
        </section>`;
    }

    state.homeSections.forEach((sec, sIdx) => {
      html += `<h2 class="section-title">${sec.title}</h2><div class="rail">`;
      sec.items.forEach((it, iIdx) => {
        html += `
          <div class="card focusable" tabindex="0" data-action="open-detail" data-sec="${sIdx}" data-idx="${iIdx}">
            <img src="${it.poster}" alt="${it.title}" loading="lazy" />
            <div class="card-meta">
              <div class="card-title">${it.title}</div>
              <div class="card-sub">${it.rating ? "Rating " + it.rating : "HD Stream"}</div>
            </div>
          </div>`;
      });
      html += `</div>`;
    });

    mainView.innerHTML = html;
    focusFirstIn(mainView);
  }

  function renderSearch() {
    mainView.innerHTML = `
      <div class="search-bar">
        <input id="searchInput" class="tv-input focusable" type="text" placeholder="Search anime (e.g. Jujutsu Kaisen, Naruto)..." />
        <button class="cta-btn primary focusable" data-action="do-search">Search</button>
      </div>
      <div id="searchResults" class="grid"></div>`;
    focusFirstIn(mainView);
  }

  async function doSearch() {
    const q = (document.getElementById("searchInput")?.value || "").trim();
    const box = document.getElementById("searchResults");
    if (!q || !box) return;
    box.innerHTML = '<div class="loader" style="grid-column:1/-1">Searching...</div>';
    try {
      const json = await apiGet([`/api/search?q=${encodeURIComponent(q)}`, `/search?q=${encodeURIComponent(q)}`]);
      const secs = extractSections(json);
      const items = secs.flatMap(s => s.items);
      state._searchItems = items;
      if (!items.length) {
        box.innerHTML = `<div class="empty-msg" style="grid-column:1/-1">No results for "${q}"</div>`;
        return;
      }
      box.innerHTML = items.map((it, idx) => `
        <div class="card focusable" tabindex="0" data-action="open-search-detail" data-idx="${idx}">
          <img src="${it.poster}" alt="${it.title}" loading="lazy" />
          <div class="card-meta">
            <div class="card-title">${it.title}</div>
            <div class="card-sub">${it.rating || "Anime"}</div>
          </div>
        </div>`).join("");
    } catch (_) {
      box.innerHTML = '<div class="empty-msg" style="grid-column:1/-1">Search failed. Check API URL in Settings.</div>';
    }
  }

  function renderWatchlist() {
    const list = getWatchlist();
    state._wlItems = list;
    if (!list.length) {
      mainView.innerHTML = '<div class="empty-msg">Your Watchlist is empty.</div>';
      return;
    }
    mainView.innerHTML = `<h2 class="section-title">Your Watchlist</h2><div class="grid">` +
      list.map((it, idx) => `
        <div class="card focusable" tabindex="0" data-action="open-wl-detail" data-idx="${idx}">
          <img src="${it.poster}" alt="${it.title}" />
          <div class="card-meta"><div class="card-title">${it.title}</div></div>
        </div>`).join("") + `</div>`;
    focusFirstIn(mainView);
  }

  function renderSettings() {
    mainView.innerHTML = `
      <h2 class="section-title">UK ANIMES TV Settings</h2>
      <div class="settings-box">
        <input id="apiInput" class="tv-input focusable" type="text" value="${state.apiBase}" placeholder="https://your-backend.vercel.app" />
        <button class="cta-btn primary focusable" data-action="save-api">Save & Reload</button>
      </div>
      <p style="font-size:19px;color:#a3a3a3;line-height:1.6;">
        Developer: <b>UK AMAN BOSS</b> &nbsp;|&nbsp; Version: <b>v${window.UK_CONFIG.VERSION} (webOS)</b><br/>
        Remote Controls: Arrows to navigate, OK to select, Back button to close Player/Detail.<br/>
        Note: Make sure your backend API sends <code>Access-Control-Allow-Origin: *</code> for Smart TV streaming.
      </p>`;
    focusFirstIn(mainView);
  }

  async function openDetail(item) {
    state.currentDetail = item;
    detailModal.classList.remove("hidden");
    detailContent.innerHTML = '<div class="loader">Loading episodes...</div>';

    let eps = [];
    let desc = item.desc;
    try {
      const json = await apiGet([`/api/detail/${encodeURIComponent(item.id)}`, `/detail?id=${encodeURIComponent(item.id)}`]);
      const d = json.data || json;
      desc = d.description || d.synopsis || desc;
      const rawEps = d.episodes || (d.seasons && d.seasons[0] && d.seasons[0].episodes) || [];
      eps = rawEps.map((e, i) => ({
        ep: e.episode || e.number || (i + 1),
        title: e.title || `Episode ${e.episode || (i + 1)}`,
        thumb: (e.cover && e.cover.url) || e.thumbnail || e.image || item.poster,
        streamUrl: e.streamUrl || e.url || e.hls || "",
        id: e.id || e.episodeId || String(i + 1)
      }));
    } catch (_) {}

    if (!eps.length) {
      eps = [{ ep: 1, title: "Watch Movie / Episode 1", thumb: item.poster, streamUrl: "", id: item.id }];
    }
    state.currentEpisodes = eps;

    const inWl = getWatchlist().some(x => String(x.id) === String(item.id));
    detailContent.innerHTML = `
      <div class="detail-header">
        <img class="detail-poster" src="${item.poster}" alt="" />
        <div class="detail-info">
          <h1>${item.title}</h1>
          <p>${desc || "Watch in HD on UK ANIMES TV."}</p>
          <div class="hero-actions">
            <button class="cta-btn primary focusable" data-action="play-ep" data-idx="0">Play Episode 1</button>
            <button class="cta-btn focusable" data-action="wl-detail" id="wlDetailBtn">${inWl ? "In Watchlist" : "Add Watchlist"}</button>
            <button class="cta-btn focusable" data-action="close-detail">Close</button>
          </div>
        </div>
      </div>
      <h2 class="section-title">Episodes (${eps.length})</h2>
      <div class="ep-grid">
        ${eps.map((ep, idx) => `
          <div class="ep-card focusable" tabindex="0" data-action="play-ep" data-idx="${idx}">
            <div class="ep-thumb-wrap">
              <img src="${ep.thumb}" alt="" loading="lazy" />
              <span class="ep-badge">EP ${ep.ep}</span>
            </div>
            <div class="ep-title">${ep.title}</div>
          </div>`).join("")}
      </div>`;
    focusFirstIn(detailModal);
  }

  async function playEpisode(idx) {
    const ep = state.currentEpisodes[idx];
    if (!ep) return;
    state.currentEpIdx = idx;
    let src = ep.streamUrl;

    if (!src) {
      showToast("Fetching stream...");
      try {
        const json = await apiGet([
          `/api/stream?id=${encodeURIComponent(state.currentDetail.id)}&ep=${encodeURIComponent(ep.ep)}`,
          `/stream/${encodeURIComponent(ep.id)}`
        ]);
        const d = json.data || json;
        src = d.url || d.streamUrl || d.hls || (d.sources && d.sources[0] && d.sources[0].url) || "";
      } catch (_) {}
    }

    if (!src) {
      showToast("No direct stream URL returned by API");
      return;
    }

    playerModal.classList.remove("hidden");
    document.getElementById("playerTitle").textContent = `${state.currentDetail.title} - EP ${ep.ep}`;
    revealHud();

    if (state.hls) { state.hls.destroy(); state.hls = null; }
    if (src.includes(".m3u8") && window.Hls && window.Hls.isSupported()) {
      state.hls = new window.Hls({ maxBufferLength: 30 });
      state.hls.loadSource(src);
      state.hls.attachMedia(videoEl);
    } else {
      videoEl.src = src;
    }
    videoEl.play().catch(() => {});
    focusFirstIn(playerModal);
  }

  function closePlayer() {
    videoEl.pause();
    videoEl.removeAttribute("src");
    videoEl.load();
    if (state.hls) { state.hls.destroy(); state.hls = null; }
    playerModal.classList.add("hidden");
    focusFirstIn(detailModal.classList.contains("hidden") ? mainView : detailModal);
  }

  function revealHud() {
    playerHud.classList.remove("faded");
    clearTimeout(state.hudTimer);
    state.hudTimer = setTimeout(() => {
      if (!videoEl.paused) playerHud.classList.add("faded");
    }, 4500);
  }

  function fmt(sec) {
    if (!isFinite(sec)) return "00:00";
    const m = Math.floor(sec / 60);
    const s = Math.floor(sec % 60);
    return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
  }

  videoEl.addEventListener("timeupdate", () => {
    const pct = videoEl.duration ? (videoEl.currentTime / videoEl.duration) * 100 : 0;
    document.getElementById("progressFill").style.width = pct + "%";
    document.getElementById("timeLabel").textContent = `${fmt(videoEl.currentTime)} / ${fmt(videoEl.duration)}`;
  });

  // Action Dispatcher
  function triggerElement(el) {
    if (!el) return;
    const act = el.dataset.action;
    if (act === "tab") {
      state.tab = el.dataset.tab;
      document.querySelectorAll(".nav-btn[data-action='tab']").forEach(b => b.classList.toggle("active", b === el));
      if (state.tab === "home") loadHome();
      else if (state.tab === "search") renderSearch();
      else if (state.tab === "watchlist") renderWatchlist();
      else if (state.tab === "settings") renderSettings();
    } else if (act === "weather") {
      state.weatherIdx = (state.weatherIdx + 1) % WEATHERS.length;
      localStorage.setItem(STORAGE_WEATHER, String(state.weatherIdx));
      updateWeatherButton();
      showToast("Weather: " + WEATHERS[state.weatherIdx]);
    } else if (act === "open-detail") {
      const item = state.homeSections[el.dataset.sec]?.items[el.dataset.idx];
      if (item) openDetail(item);
    } else if (act === "open-search-detail") {
      const item = state._searchItems?.[el.dataset.idx];
      if (item) openDetail(item);
    } else if (act === "open-wl-detail") {
      const item = state._wlItems?.[el.dataset.idx];
      if (item) openDetail(item);
    } else if (act === "wl-hero") {
      const hero = state.homeSections[0]?.items[0];
      if (hero) toggleWatchlist(hero);
    } else if (act === "wl-detail") {
      if (state.currentDetail) {
        const added = toggleWatchlist(state.currentDetail);
        el.textContent = added ? "In Watchlist" : "Add Watchlist";
      }
    } else if (act === "close-detail") {
      detailModal.classList.add("hidden");
      focusFirstIn(mainView);
    } else if (act === "play-ep") {
      playEpisode(parseInt(el.dataset.idx, 10));
    } else if (act === "close-player") {
      closePlayer();
    } else if (act === "toggle-play") {
      if (videoEl.paused) { videoEl.play(); el.textContent = "Pause"; }
      else { videoEl.pause(); el.textContent = "Play"; }
      revealHud();
    } else if (act === "seek") {
      videoEl.currentTime = Math.max(0, videoEl.currentTime + parseInt(el.dataset.sec, 10));
      revealHud();
    } else if (act === "next-ep") {
      if (state.currentEpIdx + 1 < state.currentEpisodes.length) playEpisode(state.currentEpIdx + 1);
      else showToast("Last episode reached");
    } else if (act === "do-search") {
      doSearch();
    } else if (act === "save-api") {
      const v = (document.getElementById("apiInput")?.value || "").trim().replace(/\/+$/, "");
      if (v) {
        state.apiBase = v;
        localStorage.setItem(STORAGE_API, v);
        showToast("API Saved!");
        state.tab = "home";
        loadHome();
      }
    }
  }

  document.addEventListener("click", (e) => {
    const target = e.target.closest(".focusable");
    if (target) {
      setFocus(target);
      triggerElement(target);
    }
  });

  // Spatial D-Pad Navigation for LG webOS Remote
  let currentFocus = null;
  function getActiveScope() {
    if (!playerModal.classList.contains("hidden")) return playerModal;
    if (!detailModal.classList.contains("hidden")) return detailModal;
    return document.body;
  }

  function setFocus(el) {
    if (!el) return;
    if (currentFocus) currentFocus.classList.remove("focused");
    currentFocus = el;
    el.classList.add("focused");
    el.focus({ preventScroll: false });
    el.scrollIntoView({ behavior: "smooth", block: "nearest", inline: "center" });
  }

  function focusFirstIn(container) {
    const first = container.querySelector(".focusable");
    if (first) setFocus(first);
  }

  function moveFocus(dir) {
    const scope = getActiveScope();
    const nodes = Array.from(scope.querySelectorAll(".focusable")).filter(n => n.offsetParent !== null);
    if (!nodes.length) return;
    if (!currentFocus || !nodes.includes(currentFocus)) { setFocus(nodes[0]); return; }

    const r1 = currentFocus.getBoundingClientRect();
    const cx1 = r1.left + r1.width / 2;
    const cy1 = r1.top + r1.height / 2;
    let best = null, bestScore = Infinity;

    for (const n of nodes) {
      if (n === currentFocus) continue;
      const r2 = n.getBoundingClientRect();
      const cx2 = r2.left + r2.width / 2;
      const cy2 = r2.top + r2.height / 2;
      const dx = cx2 - cx1, dy = cy2 - cy1;

      if (dir === "left" && dx >= -10) continue;
      if (dir === "right" && dx <= 10) continue;
      if (dir === "up" && dy >= -10) continue;
      if (dir === "down" && dy <= 10) continue;

      const primary = (dir === "left" || dir === "right") ? Math.abs(dx) : Math.abs(dy);
      const secondary = (dir === "left" || dir === "right") ? Math.abs(dy) : Math.abs(dx);
      const score = primary + secondary * 2.4;
      if (score < bestScore) { bestScore = score; best = n; }
    }
    if (best) setFocus(best);
  }

  document.addEventListener("keydown", (e) => {
    const k = e.keyCode;
    if (!playerModal.classList.contains("hidden")) revealHud();

    // LG Back (461) / Escape (27)
    if (k === 461 || k === 27) {
      e.preventDefault();
      if (!playerModal.classList.contains("hidden")) closePlayer();
      else if (!detailModal.classList.contains("hidden")) {
        detailModal.classList.add("hidden");
        focusFirstIn(mainView);
      } else if (typeof webOS !== "undefined" && webOS.platformBack) {
        webOS.platformBack();
      }
      return;
    }

    // Media keys on LG Magic Remote
    if (!playerModal.classList.contains("hidden")) {
      if (k === 415) { videoEl.play(); return; }
      if (k === 19) { videoEl.pause(); return; }
      if (k === 412) { videoEl.currentTime = Math.max(0, videoEl.currentTime - 10); return; }
      if (k === 417) { videoEl.currentTime += 10; return; }
    }

    // Allow typing inside input boxes
    if (document.activeElement && document.activeElement.tagName === "INPUT") {
      if (k === 13) {
        e.preventDefault();
        if (state.tab === "search") doSearch();
      }
      if (k === 38 || k === 40) { e.preventDefault(); moveFocus(k === 38 ? "up" : "down"); }
      return;
    }

    if (k === 37) { e.preventDefault(); moveFocus("left"); }
    else if (k === 39) { e.preventDefault(); moveFocus("right"); }
    else if (k === 38) { e.preventDefault(); moveFocus("up"); }
    else if (k === 40) { e.preventDefault(); moveFocus("down"); }
    else if (k === 13) { e.preventDefault(); triggerElement(currentFocus); }
  });

  // Lightweight TV Weather Canvas
  const canvas = document.getElementById("weatherCanvas");
  const ctx = canvas.getContext("2d");
  canvas.width = 1920; canvas.height = 1080;
  const particles = Array.from({ length: 28 }, () => ({
    x: Math.random() * 1920,
    y: Math.random() * 1080,
    s: 3 + Math.random() * 5,
    v: 0.7 + Math.random() * 1.8
  }));

  function updateWeatherButton() {
    const btn = document.getElementById("weatherBtn");
    if (btn) btn.textContent = "Weather: " + WEATHERS[state.weatherIdx];
  }

  function tickWeather() {
    ctx.clearRect(0, 0, 1920, 1080);
    const mode = WEATHERS[state.weatherIdx];
    if (mode !== "Off") {
      for (const p of particles) {
        if (mode === "Embers") { p.y -= p.v * 1.4; if (p.y < 0) p.y = 1080; }
        else { p.y += p.v * (mode === "Rain" ? 7 : 1.5); if (p.y > 1080) p.y = 0; }
        p.x += (mode === "Sakura" ? 0.9 : 0);
        if (p.x > 1920) p.x = 0;

        ctx.beginPath();
        if (mode === "Rain") {
          ctx.strokeStyle = "rgba(147,197,253,0.55)";
          ctx.lineWidth = 2;
          ctx.moveTo(p.x, p.y);
          ctx.lineTo(p.x - 3, p.y + 18);
          ctx.stroke();
        } else {
          ctx.fillStyle = mode === "Sakura" ? "rgba(255,158,187,0.75)"
            : mode === "Snow" ? "rgba(255,255,255,0.75)"
            : "rgba(229,9,20,0.75)";
          ctx.arc(p.x, p.y, p.s, 0, Math.PI * 2);
          ctx.fill();
        }
      }
    }
    requestAnimationFrame(tickWeather);
  }

  updateWeatherButton();
  tickWeather();
  loadHome();
})();
EOF

echo "[4/6] Writing GitHub Actions workflow (.github/workflows/webos-build.yml)..."
cat << 'EOF' > .github/workflows/webos-build.yml
name: Build UK ANIMES webOS IPK

on:
  push:
    branches: [ main ]
    tags: [ 'v*' ]
  workflow_dispatch:

permissions:
  contents: write

jobs:
  build-ipk:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Setup Node.js 20
        uses: actions/setup-node@v4
        with:
          node-version: '20'

      - name: Install LG webOS CLI (ares-package)
        run: npm install -g @webos-tools/cli

      - name: Package webOS IPK
        run: |
          mkdir -p dist
          ares-package ./webos-app -o ./dist
          IPK_FILE=$(ls dist/*.ipk | head -n 1)
          cp "$IPK_FILE" dist/UK-ANIMES-webos.ipk
          ls -lh dist/

      - name: Upload IPK Artifact
        uses: actions/upload-artifact@v4
        with:
          name: UKAnimes-webos-ipk
          path: dist/UK-ANIMES-webos.ipk

      - name: Publish Public Release on Version Tag
        if: startsWith(github.ref, 'refs/tags/v')
        env:
          GH_TOKEN: ${{ github.token }}
        run: |
          TAG="${GITHUB_REF#refs/tags/}"
          gh release create "$TAG" dist/UK-ANIMES-webos.ipk \
            --title "UK ANIMES webOS $TAG" \
            --notes "Official LG webOS Smart TV IPK release ($TAG)." \
            --latest || gh release upload "$TAG" dist/UK-ANIMES-webos.ipk --clobber
EOF

echo "[5/6] Creating build-webos.sh helper..."
cat << 'EOF' > build-webos.sh
#!/data/data/com.termux/files/usr/bin/bash
set -e
TAG="${1:-v1.0.0}"
MSG="${2:-release: UK ANIMES webOS $TAG}"

git add -A
if ! git diff --cached --quiet; then
  git commit -m "$MSG"
fi
git push -u origin main
git tag -f "$TAG"
git push -f origin "$TAG"

echo ">>> Waiting for GitHub Actions to pack IPK..."
sleep 6
RUN_ID=$(gh run list --limit 1 --json databaseId --jq '.[0].databaseId')
gh run watch "$RUN_ID" --exit-status

mkdir -p /sdcard/Download/UKAnimes-webOS
rm -f /sdcard/Download/UKAnimes-webOS/*.ipk
gh run download "$RUN_ID" -n UKAnimes-webos-ipk -D /sdcard/Download/UKAnimes-webOS
ls -lh /sdcard/Download/UKAnimes-webOS/
echo ">>> Direct Download Link:"
echo "https://github.com/ukamanboss/uk-animes-webos/releases/latest/download/UK-ANIMES-webos.ipk"
EOF
chmod +x build-webos.sh

echo "[6/6] Creating Public GitHub Repo ($FULL_REPO) & Publishing v1.0.0 IPK..."
git init -b main
git config user.name "UK AMAN BOSS"
git config user.email "ukamanboss@users.noreply.github.com"

if ! gh repo view "$FULL_REPO" >/dev/null 2>&1; then
  gh repo create "$FULL_REPO" --public --source=. --remote=origin --description "UK ANIMES for LG webOS Smart TV (.ipk)"
else
  git remote remove origin 2>/dev/null || true
  git remote add origin "https://github.com/$FULL_REPO.git"
fi

./build-webos.sh v1.0.0 "feat: initial UK ANIMES LG webOS TV app"
