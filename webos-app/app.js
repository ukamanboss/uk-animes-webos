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
