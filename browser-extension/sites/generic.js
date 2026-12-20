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
  let mainBtn = null;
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
        font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", system-ui, sans-serif;
      }
      .glass-btn {
        all: unset;
        box-sizing: border-box;
        cursor: pointer;
        display: inline-flex;
        align-items: center;
        justify-content: center;
        height: 30px;
        padding: 0 14px;
        border-radius: 999px;
        background: rgba(255, 255, 255, 0.085);
        backdrop-filter: blur(22px) saturate(175%);
        -webkit-backdrop-filter: blur(22px) saturate(175%);
        border: 1px solid rgba(254, 254, 253, 0.10);
        box-shadow: inset 0 1px 0 rgba(254, 254, 253, 0.18), 0 8px 22px rgba(0, 0, 0, 0.35);
        color: rgba(254, 254, 253, 0.94);
        font-size: 12px;
        font-weight: 600;
        letter-spacing: 0.01em;
        user-select: none;
        transition: background-color 0.15s ease, border-color 0.15s ease, color 0.15s ease, box-shadow 0.15s ease;
      }
      .glass-btn:hover,
      .glass-btn.active {
        background: rgba(253, 70, 7, 0.22);
        border-color: rgba(253, 70, 7, 0.45);
        box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.22), 0 8px 24px rgba(253, 70, 7, 0.24);
        color: #FEFEFD;
      }
      .glass-btn.ok {
        background: rgba(52, 211, 153, 0.18);
        border-color: rgba(52, 211, 153, 0.45);
        color: #34D399;
      }
    `;

    mainBtn = document.createElement("button");
    mainBtn.type = "button";
    mainBtn.className = "glass-btn";
    mainBtn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets & site options)";
    mainBtn.textContent = "Connect";

    shadowRoot.appendChild(styleEl);
    shadowRoot.appendChild(mainBtn);

    hostEl.addEventListener("mouseenter", () => {
      isPointerInside = true;
    });
    hostEl.addEventListener("mouseleave", () => {
      isPointerInside = false;
    });

    const controller = {
      idleLabel: "Connect",
      isAlive: () => Boolean(hostEl && hostEl.isConnected),
      setState(kind, text) {
        mainBtn.textContent = text || "Connect";
        mainBtn.classList.toggle("active", kind === "active" || kind === "sending");
        mainBtn.classList.toggle("ok", kind === "success");
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: mainBtn,
      siteKey: siteKey || C.siteKeyForHost(),
      videoElResolver: () => activeTarget || hoveredTarget,
      urlResolver: () => {
        const t = activeTarget || hoveredTarget;
        if (t?.tagName === "IFRAME" && t.src?.startsWith("http")) return t.src;
        return window.location.href;
      },
      controller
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

    // Strictly stay outside the video canvas: prefer right above top-right, or right-below if top is flush
    const canPlaceAbove = !document.fullscreenElement && rect.top >= 40;
    const canPlaceBelow = !document.fullscreenElement && window.innerHeight - rect.bottom >= 42;
    const targetTop = canPlaceAbove
      ? rect.top - 38
      : canPlaceBelow
      ? rect.bottom + 8
      : Math.max(10, window.innerHeight - 44);

    const rightOffset = Math.min(
      Math.max(window.innerWidth - rect.right + 4, 12),
      window.innerWidth - 130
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