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

  function buildWatchPillController(container) {
    const dark = C.isDarkSurface(container) || document.documentElement.hasAttribute("dark");
    const wrap = document.createElement("div");
    wrap.className = "izz-yt-pill";
    wrap.setAttribute(MARKER_ATTR, "watch-pill");
    wrap.setAttribute("data-izz-theme", dark ? "dark" : "light");

    const mainBtn = document.createElement("button");
    mainBtn.type = "button";
    mainBtn.className = "izz-yt-pill-main";
    mainBtn.title = "Connect Video to IZZ Video Menu Bar (Right-click for quality presets)";

    const iconSlot = document.createElement("span");
    iconSlot.className = "izz-yt-pill-icon";
    iconSlot.appendChild(C.createIcon("download-arrow", { size: 18, strokeWidth: 1.9 }));

    const labelEl = document.createElement("span");
    labelEl.className = "izz-yt-pill-label";
    labelEl.textContent = "Connect";

    const stateDot = document.createElement("span");
    stateDot.className = "izz-state-dot";

    mainBtn.appendChild(iconSlot);
    mainBtn.appendChild(labelEl);
    mainBtn.appendChild(stateDot);

    const divider = document.createElement("span");
    divider.className = "izz-yt-pill-sep";

    const chevBtn = document.createElement("button");
    chevBtn.type = "button";
    chevBtn.className = "izz-yt-pill-chev";
    chevBtn.title = "Presets, Preview & Streams";
    chevBtn.appendChild(C.createIcon("chevron", { size: 14, strokeWidth: 2 }));

    wrap.appendChild(mainBtn);
    wrap.appendChild(divider);
    wrap.appendChild(chevBtn);

    const controller = {
      idleLabel: "Connect",
      isAlive: () => wrap.isConnected,
      setState(kind, text) {
        wrap.setAttribute("data-izz-state", kind);
        labelEl.textContent = text || "Connect";
        while (iconSlot.firstChild) iconSlot.removeChild(iconSlot.firstChild);
        iconSlot.appendChild(
          C.createIcon(kind === "success" ? "check" : "download-arrow", {
            size: 18,
            strokeWidth: kind === "success" ? 2.4 : 1.9
          })
        );
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: mainBtn,
      menuTriggerEl: chevBtn,
      siteKey: "youtube",
      videoElResolver: () => document.querySelector("#movie_player video, video.html5-main-video"),
      urlResolver: () => window.location.href,
      controller,
      supportsPlayerBar: true
    });

    return wrap;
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

    const pill = buildWatchPillController(container);
    // Insert right before Share or native Download if present, or append cleanly alongside buttons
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
    btn.className = "ytp-button izz-yt-player-btn";
    btn.setAttribute(MARKER_ATTR, "player-btn");
    btn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets)";

    const inner = document.createElement("span");
    inner.className = "izz-yt-player-inner";
    const iconEl = C.createIcon("download-arrow", { size: 22, strokeWidth: 2 });
    const badgeEl = document.createElement("span");
    badgeEl.className = "izz-yt-player-badge";
    inner.appendChild(iconEl);
    inner.appendChild(badgeEl);
    btn.appendChild(inner);

    const controller = {
      idleLabel: "",
      isAlive: () => btn.isConnected,
      setState(kind, text) {
        btn.setAttribute("data-izz-state", kind);
        badgeEl.textContent =
          kind === "active" || kind === "sending" ? text : kind === "success" ? "✓" : "";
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
    wrapper.className = "izz-yt-shorts-wrap";
    wrapper.setAttribute(MARKER_ATTR, "shorts-btn");
    wrapper.setAttribute("data-izz-theme", dark ? "dark" : "light");

    const circleBtn = document.createElement("button");
    circleBtn.type = "button";
    circleBtn.className = "izz-yt-shorts-circle";
    circleBtn.title = "Connect Short to IZZ Menu Bar (Right-click for presets)";

    const iconSlot = document.createElement("span");
    iconSlot.className = "izz-yt-shorts-icon";
    iconSlot.appendChild(C.createIcon("download-arrow", { size: 22, strokeWidth: 2 }));
    circleBtn.appendChild(iconSlot);

    const caption = document.createElement("span");
    caption.className = "izz-yt-shorts-label";
    caption.textContent = "Connect";

    wrapper.appendChild(circleBtn);
    wrapper.appendChild(caption);

    const controller = {
      idleLabel: "Connect",
      isAlive: () => wrapper.isConnected,
      setState(kind, text) {
        wrapper.setAttribute("data-izz-state", kind);
        caption.textContent = text || "Connect";
        while (iconSlot.firstChild) iconSlot.removeChild(iconSlot.firstChild);
        iconSlot.appendChild(
          C.createIcon(kind === "success" ? "check" : "download-arrow", {
            size: 22,
            strokeWidth: kind === "success" ? 2.4 : 2
          })
        );
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: circleBtn,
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

        // When entering fullscreen, also offer unobtrusive player bottom-bar access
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