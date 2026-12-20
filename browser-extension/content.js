(() => {
  if (window.__izzVideoIDMInitialized) return;
  window.__izzVideoIDMInitialized = true;

  const PRESETS = [
    { id: "bestMP4", label: "Best MP4", badge: "H.264 Ready" },
    { id: "hd1080", label: "1080p HD", badge: "1080P MP4" },
    { id: "maxQuality", label: "4K / Max", badge: "4K / 8K MP4" },
    { id: "proResMOV", label: "ProRes 422", badge: ".MOV MASTER" },
    { id: "audioWAV", label: "Audio WAV", badge: "PCM WAV" },
    { id: "audioMP3", label: "Audio MP3", badge: "MP3 V0" }
  ];

  const EMBED_IFRAME_HOSTS = [
    "player.vimeo.com", "vimeo.com/video", "youtube.com/embed", "youtube-nocookie.com/embed",
    "dailymotion.com/embed", "streamable.com", "loom.com/embed", "fast.wistia.",
    "iframe.mediadelivery.net", "videodelivery.net", "cloudflarestream.com", "player.twitch.tv"
  ];

  const HOST_ID = "izzvideo-connect-shadow-host";
  let showFloatingButton = true;
  let defaultPreset = "bestMP4";
  let dismissedForURL = null;
  let activeVideo = null;
  let hoveredVideo = null;
  let isPointerInsideWidget = false;
  let isMenuOpen = false;
  let feedbackTimer = null;
  let lastURL = window.location.href;
  let cachedTabStreams = [];
  let lastStreamPollAt = 0;

  let hostEl = null;
  let shadowRoot = null;
  let mainBtn = null;
  let chevronBtn = null;
  let closeBtn = null;
  let menuEl = null;
  let streamListEl = null;
  let statusDot = null;
  let labelEl = null;

  function ensureWidget() {
    if (hostEl && hostEl.isConnected) {
      attachToAppropriateParent();
      return;
    }

    hostEl = document.createElement("div");
    hostEl.id = HOST_ID;
    hostEl.setAttribute("data-hidden", "true");

    shadowRoot = hostEl.attachShadow({ mode: "open" });
    shadowRoot.innerHTML = `
      <style>
        :host {
          all: initial;
          font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", sans-serif;
        }
        .wrap {
          position: relative;
          display: inline-flex;
          flex-direction: column;
          align-items: flex-end;
          user-select: none;
        }
        .pill {
          display: inline-flex;
          align-items: center;
          height: 32px;
          background: rgba(0, 0, 0, 0.78);
          backdrop-filter: blur(18px) saturate(160%);
          -webkit-backdrop-filter: blur(18px) saturate(160%);
          border: 1px solid rgba(254, 254, 253, 0.20);
          border-radius: 10px;
          box-shadow: 0 10px 28px rgba(0, 0, 0, 0.62);
          overflow: hidden;
        }
        .pill:hover {
          border-color: rgba(253, 70, 7, 0.85);
        }
        button {
          all: unset;
          cursor: pointer;
          display: inline-flex;
          align-items: center;
          justify-content: center;
          height: 100%;
          box-sizing: border-box;
          transition: background-color 0.14s ease, color 0.14s ease;
        }
        .grab-btn {
          gap: 7px;
          padding: 0 11px;
          color: #FEFEFD;
          font-size: 12px;
          font-weight: 700;
          letter-spacing: 0.01em;
        }
        .grab-btn:hover {
          background: rgba(253, 70, 7, 0.22);
        }
        .dot {
          width: 8px;
          height: 8px;
          border-radius: 999px;
          background: #FD4607;
          box-shadow: 0 0 8px rgba(253, 70, 7, 0.90);
          flex-shrink: 0;
        }
        .dot.ok {
          background: #34D399;
          box-shadow: 0 0 8px rgba(52, 211, 153, 0.85);
        }
        .divider {
          width: 1px;
          height: 18px;
          background: rgba(254, 254, 253, 0.16);
        }
        .chev-btn {
          width: 26px;
          color: rgba(254, 254, 253, 0.68);
          font-size: 11px;
        }
        .chev-btn:hover {
          color: #FEFEFD;
          background: rgba(255, 255, 255, 0.09);
        }
        .close-btn {
          width: 24px;
          color: rgba(254, 254, 253, 0.58);
          font-size: 13px;
          font-weight: 500;
        }
        .close-btn:hover {
          color: #FEFEFD;
          background: rgba(255, 255, 255, 0.09);
        }
        .menu {
          margin-top: 6px;
          width: 248px;
          max-height: 320px;
          overflow-y: auto;
          background: rgba(0, 0, 0, 0.88);
          backdrop-filter: blur(18px) saturate(160%);
          -webkit-backdrop-filter: blur(18px) saturate(160%);
          border: 1px solid rgba(254, 254, 253, 0.20);
          border-radius: 11px;
          padding: 6px;
          box-shadow: 0 14px 36px rgba(0, 0, 0, 0.70);
          display: none;
          flex-direction: column;
          gap: 3px;
        }
        .menu.open {
          display: flex;
        }
        .section-title {
          font-size: 9.5px;
          font-weight: 700;
          letter-spacing: 0.08em;
          color: rgba(254, 254, 253, 0.50);
          padding: 4px 8px 2px;
        }
        .menu-sep {
          height: 1px;
          background: rgba(254, 254, 253, 0.14);
          margin: 4px 2px;
        }
        .menu-item {
          width: 100%;
          justify-content: space-between;
          gap: 8px;
          padding: 7px 9px;
          border-radius: 7px;
          color: #FEFEFD;
          font-size: 11.5px;
          font-weight: 600;
        }
        .menu-item:hover {
          background: rgba(253, 70, 7, 0.24);
        }
        .menu-badge {
          color: rgba(254, 254, 253, 0.60);
          font-size: 9.5px;
          font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
          flex-shrink: 0;
        }
        .stream-name {
          overflow: hidden;
          text-overflow: ellipsis;
          white-space: nowrap;
          font-weight: 500;
          font-size: 11px;
          max-width: 162px;
        }
        .stream-kind {
          color: #000000;
          font-size: 9.5px;
          font-weight: 800;
          font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
          background: #FD4607;
          padding: 2px 5px;
          border-radius: 5px;
          flex-shrink: 0;
        }
      </style>
      <div class="wrap">
        <div class="pill">
          <button class="grab-btn" id="eg-main" title="Connect Video with IZZ Video">
            <span class="dot" id="eg-dot"></span>
            <span id="eg-label">Connect Video</span>
          </button>
          <span class="divider"></span>
          <button class="chev-btn" id="eg-chev" title="Presets & Detected Streams">▾</button>
          <span class="divider"></span>
          <button class="close-btn" id="eg-close" title="Hide on this page">×</button>
        </div>
        <div class="menu" id="eg-menu">
          <div class="section-title">EXPORT PRESETS</div>
          <div id="eg-presets"></div>
          <div id="eg-streams-wrap" style="display:none;flex-direction:column;gap:3px;">
            <div class="menu-sep"></div>
            <div class="section-title">DETECTED STREAMS</div>
            <div id="eg-streams" style="display:flex;flex-direction:column;gap:3px;"></div>
          </div>
        </div>
      </div>
    `;

    mainBtn = shadowRoot.getElementById("eg-main");
    chevronBtn = shadowRoot.getElementById("eg-chev");
    closeBtn = shadowRoot.getElementById("eg-close");
    menuEl = shadowRoot.getElementById("eg-menu");
    const presetsWrap = shadowRoot.getElementById("eg-presets");
    streamListEl = shadowRoot.getElementById("eg-streams");
    statusDot = shadowRoot.getElementById("eg-dot");
    labelEl = shadowRoot.getElementById("eg-label");

    for (const preset of PRESETS) {
      const btn = document.createElement("button");
      btn.className = "menu-item";
      btn.innerHTML = `<span>${preset.label}</span><span class="menu-badge">${preset.badge}</span>`;
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        closeMenu();
        triggerGrab({ preset: preset.id });
      });
      presetsWrap.appendChild(btn);
    }

    hostEl.addEventListener("mouseenter", () => {
      isPointerInsideWidget = true;
    });
    hostEl.addEventListener("mouseleave", () => {
      isPointerInsideWidget = false;
    });

    mainBtn.addEventListener("click", (e) => {
      e.stopPropagation();
      closeMenu();
      triggerGrab({ preset: defaultPreset });
    });

    chevronBtn.addEventListener("click", async (e) => {
      e.stopPropagation();
      isMenuOpen = !isMenuOpen;
      if (isMenuOpen) {
        await refreshStreamsMenu();
      }
      menuEl.classList.toggle("open", isMenuOpen);
    });

    closeBtn.addEventListener("click", (e) => {
      e.stopPropagation();
      dismissedForURL = window.location.href;
      closeMenu();
      hideWidget();
    });

    document.addEventListener("click", () => {
      if (isMenuOpen) closeMenu();
    });

    attachToAppropriateParent();
  }

  function closeMenu() {
    isMenuOpen = false;
    if (menuEl) menuEl.classList.remove("open");
  }

  function formatStreamBytes(bytes) {
    if (!bytes || bytes <= 0) return "";
    const mb = bytes / (1024 * 1024);
    if (mb >= 1) return `${mb.toFixed(1)} MB`;
    return `${Math.round(bytes / 1024)} KB`;
  }

  function collectDOMVideoStreams(videoEl) {
    const urls = [];
    const add = (raw, kindHint) => {
      if (!raw || raw.startsWith("blob:") || raw.startsWith("data:")) return;
      const abs = toAbsoluteURL(raw);
      if (!urls.some((x) => x.url === abs)) {
        let filenameHint = "video";
        try {
          filenameHint = decodeURIComponent(new URL(abs).pathname.split("/").filter(Boolean).pop() || "video");
        } catch {}
        urls.push({
          url: abs,
          kind: abs.toLowerCase().includes(".m3u8") ? "HLS" : (kindHint || "MP4"),
          filenameHint,
          sizeBytes: null
        });
      }
    };

    const target = videoEl || activeVideo || hoveredVideo;
    if (target) {
      add(target.currentSrc);
      add(target.src);
      for (const source of target.querySelectorAll("source")) {
        add(source.src || source.getAttribute("src"), source.type?.includes("mpegurl") ? "HLS" : "MP4");
      }
    }
    return urls;
  }

  async function refreshStreamsMenu() {
    if (!shadowRoot || !streamListEl) return;
    const streamsWrap = shadowRoot.getElementById("eg-streams-wrap");
    try {
      const resp = await chrome.runtime.sendMessage({ type: "GET_TAB_STREAMS" });
      cachedTabStreams = Array.isArray(resp?.streams) ? resp.streams : [];
    } catch {
      cachedTabStreams = [];
    }

    const domStreams = collectDOMVideoStreams(activeVideo || hoveredVideo);
    const merged = [...domStreams];
    for (const s of cachedTabStreams) {
      if (s?.url && !merged.some((m) => m.url === s.url)) {
        merged.push(s);
      }
    }

    streamListEl.innerHTML = "";
    if (merged.length === 0) {
      streamsWrap.style.display = "none";
      return;
    }

    streamsWrap.style.display = "flex";
    for (const stream of merged.slice(0, 6)) {
      const btn = document.createElement("button");
      btn.className = "menu-item";
      const sizeText = formatStreamBytes(stream.sizeBytes);
      const label = stream.filenameHint || stream.url;
      const nameSpan = document.createElement("span");
      nameSpan.className = "stream-name";
      nameSpan.textContent = sizeText ? `${label} (${sizeText})` : label;

      const kindSpan = document.createElement("span");
      kindSpan.className = "stream-kind";
      kindSpan.textContent = stream.kind || "MEDIA";

      btn.appendChild(nameSpan);
      btn.appendChild(kindSpan);
      btn.title = stream.url;
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        closeMenu();
        triggerGrab({ preset: defaultPreset, explicitURL: stream.url });
      });
      streamListEl.appendChild(btn);
    }
  }

  function attachToAppropriateParent() {
    if (!hostEl) return;
    const targetParent = document.fullscreenElement || document.documentElement;
    if (hostEl.parentElement !== targetParent) {
      targetParent.appendChild(hostEl);
    }
  }

  function setLabelFeedback(text, isSuccess = false, durationMs = 2400) {
    if (feedbackTimer) clearTimeout(feedbackTimer);
    if (labelEl) labelEl.textContent = text;
    if (statusDot) statusDot.classList.toggle("ok", isSuccess);

    if (durationMs > 0) {
      feedbackTimer = setTimeout(() => {
        if (labelEl) labelEl.textContent = "Connect Video";
        if (statusDot) statusDot.classList.remove("ok");
      }, durationMs);
    }
  }

  function toAbsoluteURL(href) {
    try {
      return new URL(href, window.location.origin).href;
    } catch {
      return window.location.href;
    }
  }

  function resolveMediaURL(video) {
    const pageURL = window.location.href;
    const host = window.location.hostname.toLowerCase();

    if (host.includes("instagram.com")) {
      if (/\/(reel|reels|p|tv)\//.test(window.location.pathname)) return pageURL;
      const article = video?.closest("article") || video?.closest("[role='presentation']") || video?.parentElement?.parentElement;
      const link = article?.querySelector("a[href*='/reel/'], a[href*='/reels/'], a[href*='/p/']");
      if (link?.getAttribute("href")) return toAbsoluteURL(link.getAttribute("href"));
      return pageURL;
    }

    if (host === "x.com" || host.endsWith(".x.com") || host.includes("twitter.com")) {
      if (/\/status\/\d+/.test(window.location.pathname)) return pageURL;
      const tweet = video?.closest("article[data-testid='tweet']") || video?.closest("article");
      const statusLink = tweet?.querySelector("a[href*='/status/']");
      if (statusLink?.getAttribute("href")) return toAbsoluteURL(statusLink.getAttribute("href"));
      return pageURL;
    }

    if (host.includes("facebook.com") || host.includes("fb.watch")) {
      if (/\/(reel|watch|videos)\b/.test(window.location.pathname) || new URLSearchParams(window.location.search).has("v")) {
        return pageURL;
      }
      const post = video?.closest("[role='article']") || video?.parentElement?.parentElement;
      const link = post?.querySelector("a[href*='/reel/'], a[href*='/videos/'], a[href*='/watch']");
      if (link?.getAttribute("href")) return toAbsoluteURL(link.getAttribute("href"));
      return pageURL;
    }

    if (host.includes("youtube.com")) {
      if (window.location.pathname.startsWith("/watch") || window.location.pathname.startsWith("/shorts/")) {
        return pageURL;
      }
      const card = video?.closest("ytd-rich-item-renderer, ytd-video-renderer, ytd-reel-video-renderer");
      const link = card?.querySelector("a[href*='/watch?v='], a[href*='/shorts/']");
      if (link?.getAttribute("href")) return toAbsoluteURL(link.getAttribute("href"));
      return pageURL;
    }

    return pageURL;
  }

  async function triggerGrab({ preset, explicitURL = null }) {
    const targetRef = activeVideo || hoveredVideo;
    const domStreams = collectDOMVideoStreams(targetRef).map((s) => s.url);
    if (targetRef?.tagName === "IFRAME" && targetRef.src && targetRef.src.startsWith("http")) {
      domStreams.unshift(targetRef.src);
    }
    const targetURL = explicitURL || resolveMediaURL(targetRef);

    setLabelFeedback("Sending…", false, 0);

    try {
      const response = await chrome.runtime.sendMessage({
        type: "GRAB_MEDIA",
        url: targetURL,
        preset,
        source: explicitURL ? "floating-stream-pick" : "floating-idm-button",
        referer: window.location.href,
        userAgent: navigator.userAgent,
        pageTitle: document.title || null,
        fallbackStreams: domStreams
      });

      if (response?.ok) {
        if (response.queued) {
          setLabelFeedback(`Queued (#${response.queuePosition})`, true, 2600);
        } else if (response.launchedViaDeepLink) {
          setLabelFeedback("Opening IZZ Video…", true, 2600);
        } else {
          setLabelFeedback("Connected in Menu Bar ✓", true, 2400);
        }
      } else {
        setLabelFeedback("Failed — Check App", false, 2400);
      }
    } catch {
      setLabelFeedback("Extension Reloaded", false, 2400);
    }
  }

  function isYouTubeAdPlaying() {
    return Boolean(document.querySelector(".html5-video-player.ad-showing"));
  }

  function isVideoEmbedIframe(iframe) {
    const src = (iframe.getAttribute("src") || "").toLowerCase();
    if (!src.startsWith("http")) return false;
    return EMBED_IFRAME_HOSTS.some((token) => src.includes(token));
  }

  function pickTargetElement(pointerX = null, pointerY = null) {
    const videos = Array.from(document.querySelectorAll("video"));
    const iframes = Array.from(document.querySelectorAll("iframe"));
    const candidates = [
      ...videos.map((el) => ({ el, isIframe: false })),
      ...iframes
        .filter((el) => isVideoEmbedIframe(el) || cachedTabStreams.length > 0)
        .map((el) => ({ el, isIframe: true }))
    ];

    let pointerMatch = null;
    let bestVisible = null;
    let bestScore = 0;

    for (const item of candidates) {
      const { el, isIframe } = item;
      const rect = el.getBoundingClientRect();
      const minW = isIframe ? 280 : 220;
      const minH = isIframe ? 160 : 140;
      if (rect.width < minW || rect.height < minH) continue;
      if (rect.bottom < 40 || rect.top > window.innerHeight - 40) continue;
      if (rect.right < 40 || rect.left > window.innerWidth - 40) continue;

      const style = window.getComputedStyle(el);
      if (style.display === "none" || style.visibility === "hidden" || parseFloat(style.opacity) === 0) continue;

      if (
        pointerX !== null &&
        pointerY !== null &&
        pointerX >= rect.left &&
        pointerX <= rect.right &&
        pointerY >= rect.top &&
        pointerY <= rect.bottom
      ) {
        pointerMatch = el;
      }

      const visibleW = Math.min(rect.right, window.innerWidth) - Math.max(rect.left, 0);
      const visibleH = Math.min(rect.bottom, window.innerHeight) - Math.max(rect.top, 0);
      const visibleArea = Math.max(0, visibleW) * Math.max(0, visibleH);
      const weight = isIframe
        ? (isVideoEmbedIframe(el) ? 0.9 : 0.7)
        : (!el.paused && !el.ended ? 1.5 : 1.0);
      const score = visibleArea * weight;

      if (score > bestScore) {
        bestScore = score;
        bestVisible = el;
      }
    }

    return pointerMatch || bestVisible;
  }

  function hideWidget() {
    if (hostEl) {
      hostEl.setAttribute("data-hidden", "true");
    }
  }

  function maybePollTabStreams() {
    const now = Date.now();
    if (now - lastStreamPollAt < 1800) return;
    lastStreamPollAt = now;
    chrome.runtime.sendMessage({ type: "GET_TAB_STREAMS" }).then((resp) => {
      if (Array.isArray(resp?.streams)) {
        cachedTabStreams = resp.streams;
      }
    }).catch(() => {});
  }

  function positionWidget(pointerX = null, pointerY = null) {
    if (window.location.href !== lastURL) {
      lastURL = window.location.href;
      dismissedForURL = null;
      cachedTabStreams = [];
    }

    if (!showFloatingButton || dismissedForURL === window.location.href || isYouTubeAdPlaying()) {
      hideWidget();
      return;
    }

    maybePollTabStreams();
    const candidate = isPointerInsideWidget ? activeVideo : pickTargetElement(pointerX, pointerY);
    if (!candidate || !candidate.isConnected) {
      activeVideo = null;
      hideWidget();
      return;
    }

    const rect = candidate.getBoundingClientRect();
    if (rect.width < 220 || rect.height < 140 || rect.bottom < 48 || rect.top > window.innerHeight - 48) {
      activeVideo = null;
      hideWidget();
      return;
    }

    activeVideo = candidate;
    hoveredVideo = candidate;
    ensureWidget();

    const clampedTop = Math.min(Math.max(rect.top + 12, 10), window.innerHeight - 54);
    const clampedRightOffset = Math.min(Math.max(window.innerWidth - rect.right + 12, 12), window.innerWidth - 180);

    hostEl.style.top = `${Math.round(clampedTop)}px`;
    hostEl.style.right = `${Math.round(clampedRightOffset)}px`;
    hostEl.style.left = "auto";
    hostEl.setAttribute("data-hidden", "false");
  }

  let rafPending = false;
  let lastPointer = { x: null, y: null };

  function scheduleUpdate(x = null, y = null) {
    if (x !== null && y !== null) {
      lastPointer = { x, y };
    }
    if (rafPending) return;
    rafPending = true;
    requestAnimationFrame(() => {
      rafPending = false;
      positionWidget(lastPointer.x, lastPointer.y);
    });
  }

  async function syncSettings() {
    try {
      const settings = await chrome.runtime.sendMessage({ type: "GET_SETTINGS" });
      if (settings) {
        showFloatingButton = settings.showFloatingButton !== false;
        defaultPreset = settings.defaultPreset || "bestMP4";
        scheduleUpdate();
      }
    } catch {}
  }

  chrome.storage.onChanged.addListener((changes, areaName) => {
    if (areaName !== "local") return;
    if (changes.showFloatingButton) {
      showFloatingButton = changes.showFloatingButton.newValue !== false;
    }
    if (changes.defaultPreset) {
      defaultPreset = changes.defaultPreset.newValue || "bestMP4";
    }
    scheduleUpdate();
  });

  window.addEventListener("mousemove", (e) => scheduleUpdate(e.clientX, e.clientY), { passive: true });
  window.addEventListener("scroll", () => scheduleUpdate(), { passive: true, capture: true });
  window.addEventListener("resize", () => scheduleUpdate(), { passive: true });
  document.addEventListener("fullscreenchange", () => scheduleUpdate());
  document.addEventListener("yt-navigate-finish", () => setTimeout(() => scheduleUpdate(), 250));

  const observer = new MutationObserver(() => scheduleUpdate());
  if (document.body) {
    observer.observe(document.body, { childList: true, subtree: true });
  }

  setInterval(() => scheduleUpdate(), 900);
  syncSettings();
  scheduleUpdate();
})();
