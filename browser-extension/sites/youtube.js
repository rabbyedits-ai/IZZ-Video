(() => {
  const C = window.__IZZVideoCommon;
  if (!C) return;

  const MARKER_ATTR = "data-izzvideo-yt";

  function cleanupAllYouTubeNodes(exceptNodes = new Set()) {
    for (const el of document.querySelectorAll(`[${MARKER_ATTR}]`)) {
      if (!exceptNodes.has(el)) el.remove();
    }
  }

  function findWatchActionsContainer() {
    const selectors = [
      "ytd-watch-metadata #actions #top-level-buttons-computed",
      "#above-the-fold #actions #top-level-buttons-computed",
      "ytd-watch-metadata #top-level-buttons-computed",
      "#actions-inner #top-level-buttons-computed",
      "#menu-container #top-level-buttons-computed"
    ];
    for (const sel of selectors) {
      const candidates = document.querySelectorAll(sel);
      for (const el of candidates) {
        if (C.isElementVisible(el, 80, 24)) return el;
      }
    }
    return null;
  }

  function buildWatchLandscapePill(container) {
    const dark = C.isDarkSurface(container) || document.documentElement.hasAttribute("dark");
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "izz-glass-pill izz-yt-landscape";
    btn.setAttribute(MARKER_ATTR, "watch-pill");
    btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
    btn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets & streams)";
    btn.textContent = "Connect";

    const controller = {
      idleLabel: "Connect",
      isAlive: () => btn.isConnected,
      setState(kind, text) {
        btn.setAttribute("data-izz-state", kind);
        btn.textContent = text || "Connect";
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: btn,
      siteKey: "youtube",
      videoElResolver: () => document.querySelector("#movie_player video, video.html5-main-video"),
      urlResolver: () => window.location.href,
      controller,
      supportsPlayerBar: true
    });

    return btn;
  }

  function mountWatchActionPill() {
    const container = findWatchActionsContainer();
    if (!container) return null;

    let existing = container.querySelector(`[${MARKER_ATTR}="watch-pill"]`);
    if (existing) {
      const dark = C.isDarkSurface(container) || document.documentElement.hasAttribute("dark");
      existing.setAttribute("data-izz-theme", dark ? "dark" : "light");
      return existing;
    }

    const pill = buildWatchLandscapePill(container);
    const shareOrDownload = Array.from(container.children).find((child) => {
      const txt = (child.textContent || "").toLowerCase();
      return txt.includes("download") || child.tagName === "YTD-DOWNLOAD-BUTTON-RENDERER";
    });
    if (shareOrDownload) {
      container.insertBefore(pill, shareOrDownload);
    } else {
      container.appendChild(pill);
    }
    return pill;
  }

  function mountPlayerControlBar() {
    const player = document.querySelector(".html5-video-player:not(.ad-showing)");
    if (!player) return null;
    const rightControls = player.querySelector(".ytp-right-controls");
    if (!rightControls || !C.isElementVisible(rightControls, 40, 20)) return null;

    let existing = rightControls.querySelector(`[${MARKER_ATTR}="player-btn"]`);
    if (existing) return existing;

    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "ytp-button izz-glass-pill izz-yt-player-pill";
    btn.setAttribute(MARKER_ATTR, "player-btn");
    btn.setAttribute("data-izz-theme", "dark");
    btn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets)";
    btn.textContent = "Connect";

    const controller = {
      idleLabel: "Connect",
      isAlive: () => btn.isConnected,
      setState(kind, text) {
        btn.setAttribute("data-izz-state", kind);
        btn.textContent = text || "Connect";
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: btn,
      siteKey: "youtube",
      videoElResolver: () => player.querySelector("video"),
      urlResolver: () => window.location.href,
      controller,
      supportsPlayerBar: true
    });

    rightControls.insertBefore(btn, rightControls.firstChild);
    return btn;
  }

  function pickActiveShortRenderer() {
    const renderers = Array.from(document.querySelectorAll("ytd-reel-video-renderer"));
    for (const r of renderers) {
      if (r.hasAttribute("is-active") && C.isElementVisible(r, 200, 300)) return r;
    }
    let best = null;
    let bestDist = Infinity;
    const centerY = window.innerHeight / 2;
    for (const r of renderers) {
      if (!C.isElementVisible(r, 200, 300)) continue;
      const rect = r.getBoundingClientRect();
      const dist = Math.abs(rect.top + rect.height / 2 - centerY);
      if (dist < bestDist) {
        bestDist = dist;
        best = r;
      }
    }
    return best;
  }

  function resolveShortURL(renderer) {
    if (!renderer) return window.location.href;
    const canonicalLink = renderer.querySelector("a[href*='/shorts/']");
    if (canonicalLink?.getAttribute("href")) {
      return C.toAbsoluteURL(canonicalLink.getAttribute("href"));
    }
    return window.location.href;
  }

  function mountShortsRailButton() {
    const activeShort = pickActiveShortRenderer();
    if (!activeShort) return null;

    const actionsContainer =
      activeShort.querySelector("ytd-reel-player-overlay-renderer #actions") ||
      activeShort.querySelector("reel-action-bar-view-model") ||
      activeShort.querySelector("#actions");

    if (!actionsContainer || !C.isElementVisible(actionsContainer, 36, 80)) return null;

    let existing = actionsContainer.querySelector(`[${MARKER_ATTR}="shorts-btn"]`);
    if (existing) return existing;

    const dark = C.isDarkSurface(activeShort) || document.documentElement.hasAttribute("dark");
    const wrapper = document.createElement("div");
    wrapper.className = "izz-vertical-wrap";
    wrapper.setAttribute(MARKER_ATTR, "shorts-btn");

    const pillBtn = document.createElement("button");
    pillBtn.type = "button";
    pillBtn.className = "izz-glass-pill izz-vertical-pill";
    pillBtn.setAttribute("data-izz-theme", dark ? "dark" : "light");
    pillBtn.title = "Connect Short to IZZ Menu Bar (Right-click for quality presets)";
    pillBtn.textContent = "Connect";

    wrapper.appendChild(pillBtn);

    const controller = {
      idleLabel: "Connect",
      isAlive: () => wrapper.isConnected,
      setState(kind, text) {
        pillBtn.setAttribute("data-izz-state", kind);
        pillBtn.textContent = text || "Connect";
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: pillBtn,
      siteKey: "youtube",
      videoElResolver: () => activeShort.querySelector("video"),
      urlResolver: () => resolveShortURL(activeShort),
      controller,
      supportsPlayerBar: false
    });

    actionsContainer.insertBefore(wrapper, actionsContainer.firstChild);
    return wrapper;
  }

  function update(cfg) {
    if (cfg.mode === "hidden" || cfg.mode === "edge") {
      cleanupAllYouTubeNodes();
      return false;
    }

    const keep = new Set();
    const path = window.location.pathname || "/";

    if (path.startsWith("/shorts/")) {
      const shortsBtn = mountShortsRailButton();
      if (shortsBtn) keep.add(shortsBtn);
      cleanupAllYouTubeNodes(keep);
      return keep.size > 0;
    }

    if (path.startsWith("/watch") || document.querySelector("ytd-watch-flexy")) {
      if (cfg.mode === "playerBar") {
        const playerBtn = mountPlayerControlBar();
        if (playerBtn) keep.add(playerBtn);
      } else {
        const watchPill = mountWatchActionPill();
        if (watchPill) keep.add(watchPill);

        if (document.fullscreenElement) {
          const fsBtn = mountPlayerControlBar();
          if (fsBtn) keep.add(fsBtn);
        }
      }
      cleanupAllYouTubeNodes(keep);
      return keep.size > 0;
    }

    cleanupAllYouTubeNodes();
    return false;
  }

  window.__IZZVideoAdapters = window.__IZZVideoAdapters || {};
  window.__IZZVideoAdapters.youtube = {
    update,
    cleanup: () => cleanupAllYouTubeNodes()
  };
})();