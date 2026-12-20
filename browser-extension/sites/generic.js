(() => {
  const C = window.__IZZVideoCommon;
  if (!C) return;

  const HOST_ID = "izzvideo-edge-dock-host";
  const EMBED_IFRAME_HOSTS = [
    "player.vimeo.com", "vimeo.com/video", "youtube.com/embed", "youtube-nocookie.com/embed",
    "dailymotion.com/embed", "streamable.com", "loom.com/embed", "fast.wistia.",
    "iframe.mediadelivery.net", "videodelivery.net", "cloudflarestream.com", "player.twitch.tv"
  ];

  let hostEl = null;
  let shadowRoot = null;
  let pillEl = null;
  let mainBtn = null;
  let chevBtn = null;
  let closeBtn = null;
  let dotEl = null;
  let labelEl = null;

  let activeTarget = null;
  let hoveredTarget = null;
  let isPointerInside = false;
  let dismissedForURL = null;

  function isVideoEmbedIframe(iframe) {
    const src = (iframe.getAttribute("src") || "").toLowerCase();
    if (!src.startsWith("http")) return false;
    return EMBED_IFRAME_HOSTS.some((token) => src.includes(token));
  }

  function ensureEdgeDock(siteKey) {
    if (hostEl && hostEl.isConnected) {
      const targetParent = document.fullscreenElement || document.documentElement;
      if (hostEl.parentElement !== targetParent) targetParent.appendChild(hostEl);
      return;
    }

    hostEl = document.createElement("div");
    hostEl.id = HOST_ID;
    hostEl.setAttribute("data-hidden", "true");

    shadowRoot = hostEl.attachShadow({ mode: "open" });

    const styleEl = document.createElement("style");
    styleEl.textContent = `
      :host {
        all: initial;
        font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", sans-serif;
      }
      .pill {
        display: inline-flex;
        align-items: center;
        height: 30px;
        background: rgba(8, 8, 10, 0.80);
        backdrop-filter: blur(18px) saturate(160%);
        -webkit-backdrop-filter: blur(18px) saturate(160%);
        border: 1px solid rgba(254, 254, 253, 0.18);
        border-radius: 9px;
        box-shadow: 0 8px 24px rgba(0, 0, 0, 0.56);
        overflow: hidden;
        opacity: 0.72;
        transition: opacity 0.15s ease, border-color 0.15s ease, transform 0.15s ease;
        user-select: none;
      }
      .pill:hover, .pill.active {
        opacity: 1;
        border-color: rgba(253, 70, 7, 0.82);
      }
      button {
        all: unset;
        cursor: pointer;
        display: inline-flex;
        align-items: center;
        justify-content: center;
        height: 100%;
        box-sizing: border-box;
      }
      .main-btn {
        gap: 6px;
        padding: 0 10px;
        color: #FEFEFD;
        font-size: 11.5px;
        font-weight: 700;
      }
      .main-btn:hover { background: rgba(253, 70, 7, 0.22); }
      .dot {
        width: 7px;
        height: 7px;
        border-radius: 999px;
        background: #FD4607;
        box-shadow: 0 0 8px rgba(253, 70, 7, 0.85);
      }
      .dot.ok {
        background: #34D399;
        box-shadow: 0 0 8px rgba(52, 211, 153, 0.85);
      }
      .sep {
        width: 1px;
        height: 16px;
        background: rgba(254, 254, 253, 0.15);
      }
      .chev-btn {
        width: 24px;
        color: rgba(254, 254, 253, 0.72);
      }
      .chev-btn:hover { color: #FEFEFD; background: rgba(255, 255, 255, 0.10); }
      .close-btn {
        width: 22px;
        font-size: 13px;
        color: rgba(254, 254, 253, 0.56);
      }
      .close-btn:hover { color: #FEFEFD; background: rgba(255, 255, 255, 0.10); }
    `;

    pillEl = document.createElement("div");
    pillEl.className = "pill";

    mainBtn = document.createElement("button");
    mainBtn.type = "button";
    mainBtn.className = "main-btn";
    mainBtn.title = "Connect Video to IZZ Menu Bar (Right-click for presets & options)";

    dotEl = document.createElement("span");
    dotEl.className = "dot";
    labelEl = document.createElement("span");
    labelEl.textContent = "Connect Video";
    mainBtn.appendChild(dotEl);
    mainBtn.appendChild(labelEl);

    const sep1 = document.createElement("span");
    sep1.className = "sep";

    chevBtn = document.createElement("button");
    chevBtn.type = "button";
    chevBtn.className = "chev-btn";
    chevBtn.title = "Quality Presets & Site Settings";
    chevBtn.appendChild(C.createIcon("chevron", { size: 12, strokeWidth: 2 }));

    const sep2 = document.createElement("span");
    sep2.className = "sep";

    closeBtn = document.createElement("button");
    closeBtn.type = "button";
    closeBtn.className = "close-btn";
    closeBtn.title = "Hide on this page";
    closeBtn.textContent = "×";

    pillEl.appendChild(mainBtn);
    pillEl.appendChild(sep1);
    pillEl.appendChild(chevBtn);
    pillEl.appendChild(sep2);
    pillEl.appendChild(closeBtn);

    shadowRoot.appendChild(styleEl);
    shadowRoot.appendChild(pillEl);

    hostEl.addEventListener("mouseenter", () => {
      isPointerInside = true;
    });
    hostEl.addEventListener("mouseleave", () => {
      isPointerInside = false;
    });

    const controller = {
      idleLabel: "Connect Video",
      isAlive: () => Boolean(hostEl && hostEl.isConnected),
      setState(kind, text) {
        labelEl.textContent = text || "Connect Video";
        dotEl.classList.toggle("ok", kind === "success");
        pillEl.classList.toggle("active", kind === "active" || kind === "sending" || kind === "success");
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: mainBtn,
      menuTriggerEl: chevBtn,
      siteKey: siteKey || C.siteKeyForHost(),
      videoElResolver: () => activeTarget || hoveredTarget,
      urlResolver: () => {
        const t = activeTarget || hoveredTarget;
        if (t?.tagName === "IFRAME" && t.src?.startsWith("http")) return t.src;
        return window.location.href;
      },
      controller
    });

    closeBtn.addEventListener("click", (e) => {
      e.stopPropagation();
      dismissedForURL = window.location.href;
      hide();
    });

    (document.fullscreenElement || document.documentElement).appendChild(hostEl);
  }

  function pickTargetElement(pointerX = null, pointerY = null) {
    const videos = Array.from(document.querySelectorAll("video"));
    const iframes = Array.from(document.querySelectorAll("iframe"));
    const candidates = [
      ...videos.map((el) => ({ el, isIframe: false })),
      ...iframes
        .filter((el) => isVideoEmbedIframe(el) || C.state.cachedStreams.length > 0)
        .map((el) => ({ el, isIframe: true }))
    ];

    let pointerMatch = null;
    let bestVisible = null;
    let bestScore = 0;

    for (const { el, isIframe } of candidates) {
      const rect = el.getBoundingClientRect();
      const minW = isIframe ? 280 : 220;
      const minH = isIframe ? 160 : 140;
      if (rect.width < minW || rect.height < minH) continue;
      if (rect.bottom < 48 || rect.top > window.innerHeight - 48) continue;
      if (rect.right < 48 || rect.left > window.innerWidth - 48) continue;
      if (!C.isElementVisible(el, minW, minH)) continue;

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
        ? isVideoEmbedIframe(el)
          ? 0.9
          : 0.7
        : !el.paused && !el.ended
        ? 1.5
        : 1.0;
      const score = visibleArea * weight;

      if (score > bestScore) {
        bestScore = score;
        bestVisible = el;
      }
    }

    return pointerMatch || bestVisible;
  }

  function hide() {
    if (hostEl) hostEl.setAttribute("data-hidden", "true");
  }

  function resetDismissal() {
    dismissedForURL = null;
  }

  function update({ pointerX = null, pointerY = null, siteKey = "generic" } = {}) {
    if (dismissedForURL === window.location.href) {
      hide();
      return;
    }

    if (document.querySelector(".html5-video-player.ad-showing")) {
      hide();
      return;
    }

    const candidate = isPointerInside ? activeTarget : pickTargetElement(pointerX, pointerY);
    if (!candidate || !candidate.isConnected) {
      activeTarget = null;
      hide();
      return;
    }

    const rect = candidate.getBoundingClientRect();
    if (rect.width < 220 || rect.height < 140) {
      activeTarget = null;
      hide();
      return;
    }

    activeTarget = candidate;
    hoveredTarget = candidate;
    ensureEdgeDock(siteKey);

    // Prefer docking OUTSIDE above the top-right edge when >= 40px headroom exists
    // so zero video pixels are obstructed. Fall back to tucked inside edge on fullscreen/flush videos.
    const preferOutsideAbove = !document.fullscreenElement && rect.top >= 40;
    const targetTop = preferOutsideAbove
      ? rect.top - 36
      : Math.min(Math.max(rect.top + 10, 10), window.innerHeight - 48);

    const rightOffset = Math.min(
      Math.max(window.innerWidth - rect.right + 4, 12),
      window.innerWidth - 190
    );

    hostEl.style.top = `${Math.round(targetTop)}px`;
    hostEl.style.right = `${Math.round(rightOffset)}px`;
    hostEl.style.left = "auto";
    hostEl.setAttribute("data-hidden", "false");
  }

  window.__IZZVideoGenericDock = {
    update,
    hide,
    resetDismissal
  };
})();