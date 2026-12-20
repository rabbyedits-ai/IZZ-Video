(() => {
  if (window.__IZZVideoCommon) return;

  const PRESETS = [
    { id: "bestMP4", label: "Best MP4", badge: "H.264 Ready" },
    { id: "hd1080", label: "1080p HD", badge: "1080P MP4" },
    { id: "maxQuality", label: "4K / Max", badge: "4K / 8K MP4" },
    { id: "proResMOV", label: "ProRes 422", badge: ".MOV MASTER" },
    { id: "audioWAV", label: "Audio WAV", badge: "PCM WAV" },
    { id: "audioFLAC", label: "Audio FLAC", badge: "LOSSLESS" },
    { id: "audioMP3", label: "Audio MP3", badge: "MP3 V0" },
    { id: "audioM4A", label: "Audio M4A", badge: "M4A AAC" }
  ];

  const SITE_CATALOG = {
    youtube: { label: "YouTube", supportsPlayerBar: true, hasNative: true },
    facebook: { label: "Facebook", supportsPlayerBar: false, hasNative: true },
    instagram: { label: "Instagram", supportsPlayerBar: false, hasNative: true },
    x: { label: "X", supportsPlayerBar: false, hasNative: true },
    tiktok: { label: "TikTok", supportsPlayerBar: false, hasNative: true },
    threads: { label: "Threads", supportsPlayerBar: false, hasNative: true },
    reddit: { label: "Reddit", supportsPlayerBar: false, hasNative: true },
    linkedin: { label: "LinkedIn", supportsPlayerBar: false, hasNative: true },
    vimeo: { label: "Vimeo", supportsPlayerBar: false, hasNative: true },
    twitch: { label: "Twitch", supportsPlayerBar: false, hasNative: true },
    generic: { label: "Website", supportsPlayerBar: false, hasNative: false }
  };

  let state = {
    settings: {
      defaultPreset: "bestMP4",
      autoStart: true,
      syncCookies: true,
      showFloatingButton: true,
      siteOverrides: {}
    },
    cachedStreams: []
  };

  let popoverHost = null;
  let popoverShadow = null;
  let activePopoverAnchor = null;
  let healthPollTimer = null;
  let activeFeedbackController = null;
  let activeResetTimer = null;

  function siteKeyForHost(hostname = window.location.hostname) {
    const host = (hostname || "").toLowerCase();
    if (host.includes("youtube.com") || host.includes("youtu.be")) return "youtube";
    if (host.includes("facebook.com") || host.includes("fb.watch")) return "facebook";
    if (host.includes("instagram.com")) return "instagram";
    if (host === "x.com" || host.endsWith(".x.com") || host.includes("twitter.com")) return "x";
    if (host.includes("tiktok.com")) return "tiktok";
    if (host.includes("threads.net") || host.includes("threads.com")) return "threads";
    if (host.includes("reddit.com")) return "reddit";
    if (host.includes("linkedin.com")) return "linkedin";
    if (host.includes("vimeo.com")) return "vimeo";
    if (host.includes("twitch.tv")) return "twitch";
    return "generic";
  }

  function siteInfo(siteKey = siteKeyForHost()) {
    return SITE_CATALOG[siteKey] || SITE_CATALOG.generic;
  }

  function getSiteConfig(siteKey = siteKeyForHost()) {
    const overrides = state.settings.siteOverrides || {};
    const entry = overrides[siteKey] || {};
    const catalog = siteInfo(siteKey);
    const defaultMode = catalog.hasNative ? "native" : "edge";
    const mode = entry.mode || defaultMode;
    const preset = entry.defaultPreset || state.settings.defaultPreset || "bestMP4";
    return {
      siteKey,
      label: catalog.label,
      mode,
      preset,
      supportsPlayerBar: Boolean(catalog.supportsPlayerBar),
      hasNative: Boolean(catalog.hasNative)
    };
  }

  function updateSettings(nextSettings) {
    if (!nextSettings || typeof nextSettings !== "object") return;
    state.settings = {
      ...state.settings,
      ...nextSettings,
      siteOverrides: nextSettings.siteOverrides || state.settings.siteOverrides || {}
    };
  }

  async function saveSiteOverride(siteKey, patch) {
    const current = { ...(state.settings.siteOverrides || {}) };
    current[siteKey] = { ...(current[siteKey] || {}), ...patch };
    state.settings = { ...state.settings, siteOverrides: current };
    try {
      await chrome.runtime.sendMessage({
        type: "SAVE_SETTINGS",
        patch: { siteOverrides: current }
      });
    } catch {
      // Ignore transient runtime messaging errors
    }
    window.dispatchEvent(new CustomEvent("izzvideo-settings-updated"));
  }

  function toAbsoluteURL(href) {
    try {
      return new URL(href, window.location.origin).href;
    } catch {
      return window.location.href;
    }
  }

  function parseRGB(colorString) {
    if (!colorString) return null;
    const m = colorString.match(/rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?\)/i);
    if (!m) return null;
    const alpha = m[4] === undefined ? 1 : parseFloat(m[4]);
    return { r: Number(m[1]), g: Number(m[2]), b: Number(m[3]), a: alpha };
  }

  function isDarkSurface(element) {
    let cursor = element;
    let steps = 0;
    while (cursor && steps < 10) {
      try {
        const bg = window.getComputedStyle(cursor).backgroundColor;
        const parsed = parseRGB(bg);
        if (parsed && parsed.a > 0.25) {
          const lum = (0.2126 * parsed.r + 0.7152 * parsed.g + 0.0722 * parsed.b) / 255;
          return lum < 0.5;
        }
      } catch {
        // Ignore detached elements
      }
      cursor = cursor.parentElement;
      steps += 1;
    }

    const html = document.documentElement;
    if (
      html.hasAttribute("dark") ||
      html.classList.contains("__fb-dark-mode") ||
      html.getAttribute("data-theme") === "dark" ||
      html.getAttribute("data-bs-theme") === "dark"
    ) {
      return true;
    }

    try {
      const bodyBg = parseRGB(window.getComputedStyle(document.body || html).backgroundColor);
      if (bodyBg && bodyBg.a > 0.25) {
        const lum = (0.2126 * bodyBg.r + 0.7152 * bodyBg.g + 0.0722 * bodyBg.b) / 255;
        return lum < 0.5;
      }
    } catch {
      // Ignore
    }

    return window.matchMedia?.("(prefers-color-scheme: dark)")?.matches ?? true;
  }

  function isElementVisible(el, minW = 10, minH = 10) {
    if (!el || !el.isConnected) return false;
    const rect = el.getBoundingClientRect();
    if (rect.width < minW || rect.height < minH) return false;
    const style = window.getComputedStyle(el);
    if (style.display === "none" || style.visibility === "hidden" || parseFloat(style.opacity) === 0) {
      return false;
    }
    return true;
  }

  function collectDOMVideoStreams(videoEl) {
    const urls = [];
    const add = (raw, kindHint) => {
      if (!raw || raw.startsWith("blob:") || raw.startsWith("data:")) return;
      const abs = toAbsoluteURL(raw);
      if (!urls.some((x) => x.url === abs)) {
        let filenameHint = "video";
        try {
          filenameHint = decodeURIComponent(
            new URL(abs).pathname.split("/").filter(Boolean).pop() || "video"
          );
        } catch {
          // Ignore URL parse error
        }
        urls.push({
          url: abs,
          kind: abs.toLowerCase().includes(".m3u8") ? "HLS" : kindHint || "MP4",
          filenameHint,
          sizeBytes: null
        });
      }
    };

    if (videoEl) {
      add(videoEl.currentSrc);
      add(videoEl.src);
      for (const source of videoEl.querySelectorAll("source")) {
        add(
          source.src || source.getAttribute("src"),
          source.type?.includes("mpegurl") ? "HLS" : "MP4"
        );
      }
    }
    return urls;
  }

  async function fetchTabStreams() {
    try {
      const resp = await chrome.runtime.sendMessage({ type: "GET_TAB_STREAMS" });
      state.cachedStreams = Array.isArray(resp?.streams) ? resp.streams : [];
    } catch {
      state.cachedStreams = [];
    }
    return state.cachedStreams;
  }

  function createSvgEl(tag, attrs = {}) {
    const el = document.createElementNS("http://www.w3.org/2000/svg", tag);
    for (const [k, v] of Object.entries(attrs)) {
      el.setAttribute(k, String(v));
    }
    return el;
  }

  /**
   * Builds crisp vector icons completely free of innerHTML so YouTube/Meta Trusted Types never block them.
   * Modes:
   * - "download-arrow": clean minimalist arrow + tray matching YT/FB/TT icons
   * - "hairline-connect": razor-clean 24px vector outline matching Instagram/Threads icons
   * - "x-connect": crisp 18.75px vector action icon matching X Tweet bars
   * - "chevron": clean 12px downward chevron
   * - "check": crisp checkmark for connected state
   */
  function createIcon(kind, { size = 20, strokeWidth = 2, className = "" } = {}) {
    const svg = createSvgEl("svg", {
      viewBox: "0 0 24 24",
      width: size,
      height: size,
      fill: "none",
      "aria-hidden": "true"
    });
    if (className) svg.setAttribute("class", className);

    if (kind === "check") {
      svg.appendChild(
        createSvgEl("path", {
          d: "M5.5 12.5L10 17L18.5 7.5",
          stroke: "currentColor",
          "stroke-width": strokeWidth,
          "stroke-linecap": "round",
          "stroke-linejoin": "round"
        })
      );
      return svg;
    }

    if (kind === "chevron") {
      svg.appendChild(
        createSvgEl("path", {
          d: "M6.5 9.5L12 15L17.5 9.5",
          stroke: "currentColor",
          "stroke-width": strokeWidth,
          "stroke-linecap": "round",
          "stroke-linejoin": "round"
        })
      );
      return svg;
    }

    if (kind === "hairline-connect") {
      // Matched to Instagram / Threads 24px stroke weight & rounded aesthetic
      svg.appendChild(
        createSvgEl("path", {
          d: "M12 3.75V14.75",
          stroke: "currentColor",
          "stroke-width": strokeWidth,
          "stroke-linecap": "round"
        })
      );
      svg.appendChild(
        createSvgEl("path", {
          d: "M7.75 10.75L12 15.25L16.25 10.75",
          stroke: "currentColor",
          "stroke-width": strokeWidth,
          "stroke-linecap": "round",
          "stroke-linejoin": "round"
        })
      );
      svg.appendChild(
        createSvgEl("path", {
          d: "M4.5 15.5V17.75C4.5 19.13 5.62 20.25 7 20.25H17C18.38 20.25 19.5 19.13 19.5 17.75V15.5",
          stroke: "currentColor",
          "stroke-width": strokeWidth,
          "stroke-linecap": "round",
          "stroke-linejoin": "round"
        })
      );
      return svg;
    }

    if (kind === "x-connect") {
      svg.appendChild(
        createSvgEl("path", {
          d: "M12 3.5V14.5M12 14.5L7.75 10.25M12 14.5L16.25 10.25",
          stroke: "currentColor",
          "stroke-width": strokeWidth,
          "stroke-linecap": "round",
          "stroke-linejoin": "round"
        })
      );
      svg.appendChild(
        createSvgEl("path", {
          d: "M4.75 16.25V18.25C4.75 19.22 5.53 20 6.5 20H17.5C18.47 20 19.25 19.22 19.25 18.25V16.25",
          stroke: "currentColor",
          "stroke-width": strokeWidth,
          "stroke-linecap": "round"
        })
      );
      return svg;
    }

    // Default crisp "download-arrow": clean modern YouTube / Facebook / TikTok tray+arrow
    svg.appendChild(
      createSvgEl("path", {
        d: "M12 3.75V14.5M12 14.5L7.6 10.1M12 14.5L16.4 10.1",
        stroke: "currentColor",
        "stroke-width": strokeWidth,
        "stroke-linecap": "round",
        "stroke-linejoin": "round"
      })
    );
    svg.appendChild(
      createSvgEl("path", {
        d: "M5 17.75H19",
        stroke: "currentColor",
        "stroke-width": strokeWidth,
        "stroke-linecap": "round"
      })
    );
    return svg;
  }

  function stopHealthPolling() {
    if (healthPollTimer) {
      clearInterval(healthPollTimer);
      healthPollTimer = null;
    }
  }

  function applyFeedbackToController(controller, stateKind, text) {
    if (!controller) return;
    try {
      controller.setState(stateKind, text);
    } catch {
      // Ignore stale DOM controller
    }
  }

  function scheduleResetController(controller, ms = 2600) {
    if (activeResetTimer) clearTimeout(activeResetTimer);
    activeResetTimer = setTimeout(() => {
      stopHealthPolling();
      applyFeedbackToController(controller, "idle", controller.idleLabel || "Connect");
    }, ms);
  }

  function startLiveProgressMonitor(controller) {
    stopHealthPolling();
    let ticks = 0;
    let sawActive = false;

    healthPollTimer = setInterval(async () => {
      ticks += 1;
      if (ticks > 200 || !controller?.isAlive?.()) {
        stopHealthPolling();
        return;
      }

      try {
        const health = await chrome.runtime.sendMessage({ type: "CHECK_HEALTH" });
        if (!health?.online) return;

        if (health.stage === "downloading" || health.stage === "fetchingMetadata" || health.stage === "processing") {
          sawActive = true;
          const pct = Math.max(0, Math.min(100, Math.round(health.percent || 0)));
          const shortText = health.stage === "downloading" && pct > 0 ? `${pct}%` : "Syncing…";
          applyFeedbackToController(controller, "active", shortText);
        } else if (sawActive) {
          stopHealthPolling();
          applyFeedbackToController(controller, "success", "Saved ✓");
          scheduleResetController(controller, 2400);
        }
      } catch {
        stopHealthPolling();
      }
    }, 900);
  }

  async function grabFromAdapter({
    url,
    preset = null,
    autoStart = null,
    source = "site-native-button",
    videoEl = null,
    explicitStreamURL = null,
    controller = null
  }) {
    const siteKey = siteKeyForHost();
    const siteCfg = getSiteConfig(siteKey);
    const chosenPreset = preset || siteCfg.preset || state.settings.defaultPreset || "bestMP4";
    const resolvedAutoStart = typeof autoStart === "boolean" ? autoStart : state.settings.autoStart !== false;

    const targetURL = explicitStreamURL || url || window.location.href;
    const domStreams = collectDOMVideoStreams(videoEl).map((s) => s.url);
    if (videoEl?.tagName === "IFRAME" && videoEl.src?.startsWith("http")) {
      domStreams.unshift(videoEl.src);
    }

    if (activeResetTimer) clearTimeout(activeResetTimer);
    activeFeedbackController = controller;
    applyFeedbackToController(controller, "sending", "Sending…");

    try {
      const response = await chrome.runtime.sendMessage({
        type: "GRAB_MEDIA",
        url: targetURL,
        preset: chosenPreset,
        autoStart: resolvedAutoStart,
        source,
        referer: window.location.href,
        userAgent: navigator.userAgent,
        pageTitle: document.title || null,
        fallbackStreams: domStreams
      });

      if (response?.ok) {
        if (response.queued) {
          applyFeedbackToController(controller, "success", `Queue #${response.queuePosition}`);
          scheduleResetController(controller, 2800);
        } else if (response.launchedViaDeepLink) {
          applyFeedbackToController(controller, "success", "Opening…");
          scheduleResetController(controller, 2600);
        } else if (!resolvedAutoStart) {
          applyFeedbackToController(controller, "success", "Preview ✓");
          scheduleResetController(controller, 2400);
        } else {
          applyFeedbackToController(controller, "success", "Menu Bar ✓");
          startLiveProgressMonitor(controller);
          scheduleResetController(controller, 12000);
        }
      } else {
        applyFeedbackToController(controller, "error", "App Offline");
        scheduleResetController(controller, 2500);
      }
      return response;
    } catch {
      applyFeedbackToController(controller, "error", "Reload Ext");
      scheduleResetController(controller, 2500);
      return { ok: false };
    }
  }

  function formatStreamBytes(bytes) {
    if (!bytes || bytes <= 0) return "";
    const mb = bytes / (1024 * 1024);
    return mb >= 1 ? `${mb.toFixed(1)} MB` : `${Math.round(bytes / 1024)} KB`;
  }

  function ensurePopover() {
    if (popoverHost && popoverHost.isConnected) {
      const parent = document.fullscreenElement || document.documentElement;
      if (popoverHost.parentElement !== parent) parent.appendChild(popoverHost);
      return;
    }

    popoverHost = document.createElement("div");
    popoverHost.id = "izzvideo-native-popover-host";
    popoverHost.style.position = "fixed";
    popoverHost.style.zIndex = "2147483646";
    popoverHost.style.display = "none";

    popoverShadow = popoverHost.attachShadow({ mode: "open" });

    const styleEl = document.createElement("style");
    styleEl.textContent = `
      :host {
        all: initial;
        font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", sans-serif;
      }
      .menu {
        width: 268px;
        max-height: 410px;
        overflow-y: auto;
        background: rgba(14, 14, 16, 0.78);
        backdrop-filter: blur(26px) saturate(185%);
        -webkit-backdrop-filter: blur(26px) saturate(185%);
        border: 1px solid rgba(254, 254, 253, 0.09);
        border-radius: 14px;
        padding: 7px;
        box-shadow: inset 0 1px 0 rgba(254, 254, 253, 0.18), 0 18px 46px rgba(0, 0, 0, 0.65);
        display: flex;
        flex-direction: column;
        gap: 3px;
        color: #FEFEFD;
        user-select: none;
      }
      .header {
        display: flex;
        align-items: center;
        justify-content: space-between;
        padding: 4px 8px 5px;
      }
      .brand-title {
        display: inline-flex;
        align-items: center;
        gap: 6px;
        font-size: 11px;
        font-weight: 800;
        letter-spacing: 0.02em;
        color: #FEFEFD;
      }
      .brand-dot {
        width: 7px;
        height: 7px;
        border-radius: 999px;
        background: #FD4607;
        box-shadow: 0 0 8px rgba(253, 70, 7, 0.9);
      }
      .site-tag {
        font-size: 9.5px;
        font-weight: 700;
        padding: 2px 6px;
        border-radius: 999px;
        background: rgba(253, 70, 7, 0.22);
        color: #FF7847;
        font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
      }
      .section-title {
        font-size: 9.5px;
        font-weight: 700;
        letter-spacing: 0.08em;
        color: rgba(254, 254, 253, 0.48);
        padding: 4px 8px 2px;
      }
      .sep {
        height: 1px;
        background: rgba(254, 254, 253, 0.12);
        margin: 4px 2px;
      }
      .item {
        all: unset;
        box-sizing: border-box;
        cursor: pointer;
        width: 100%;
        display: flex;
        align-items: center;
        justify-content: space-between;
        gap: 8px;
        padding: 7px 9px;
        border-radius: 8px;
        font-size: 11.5px;
        font-weight: 600;
        color: #FEFEFD;
        transition: background-color 0.12s ease;
      }
      .item:hover {
        background: rgba(253, 70, 7, 0.22);
      }
      .item.active {
        background: rgba(253, 70, 7, 0.26);
        box-shadow: 0 0 0 1px rgba(253, 70, 7, 0.55) inset;
      }
      .badge {
        font-size: 9.5px;
        color: rgba(254, 254, 253, 0.62);
        font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
        flex-shrink: 0;
      }
      .orange-badge {
        color: #000000;
        background: #FD4607;
        font-weight: 800;
        font-size: 9.5px;
        padding: 2px 6px;
        border-radius: 5px;
        font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
        flex-shrink: 0;
      }
      .stream-name {
        overflow: hidden;
        text-overflow: ellipsis;
        white-space: nowrap;
        max-width: 170px;
        font-size: 11px;
        font-weight: 500;
      }
      .mode-row {
        display: flex;
        gap: 4px;
        padding: 2px 4px 4px;
      }
      .mode-chip {
        all: unset;
        box-sizing: border-box;
        cursor: pointer;
        flex: 1;
        text-align: center;
        padding: 5px 4px;
        border-radius: 7px;
        font-size: 10px;
        font-weight: 700;
        background: rgba(255, 255, 255, 0.06);
        color: rgba(254, 254, 253, 0.78);
        border: 1px solid rgba(254, 254, 253, 0.10);
      }
      .mode-chip:hover {
        background: rgba(255, 255, 255, 0.12);
        color: #FEFEFD;
      }
      .mode-chip.active {
        background: #FD4607;
        color: #000000;
        border-color: #FD4607;
      }
      .mode-chip.danger:hover {
        background: rgba(239, 68, 68, 0.28);
        border-color: rgba(239, 68, 68, 0.55);
        color: #FECACA;
      }
    `;

    const menuBox = document.createElement("div");
    menuBox.className = "menu";
    popoverShadow.appendChild(styleEl);
    popoverShadow.appendChild(menuBox);

    (document.fullscreenElement || document.documentElement).appendChild(popoverHost);

    document.addEventListener(
      "click",
      (e) => {
        if (!popoverHost || popoverHost.style.display === "none") return;
        const path = e.composedPath ? e.composedPath() : [];
        if (path.includes(popoverHost) || (activePopoverAnchor && path.includes(activePopoverAnchor))) {
          return;
        }
        closePopover();
      },
      true
    );

    window.addEventListener(
      "keydown",
      (e) => {
        if (e.key === "Escape") closePopover();
      },
      true
    );
  }

  function closePopover() {
    if (popoverHost) {
      popoverHost.style.display = "none";
    }
    activePopoverAnchor = null;
  }

  async function openPopoverMenu({
    anchorEl,
    siteKey = siteKeyForHost(),
    videoEl = null,
    urlResolver = () => window.location.href,
    controller = null,
    supportsPlayerBar = false
  }) {
    ensurePopover();

    if (activePopoverAnchor === anchorEl && popoverHost.style.display === "block") {
      closePopover();
      return;
    }

    activePopoverAnchor = anchorEl;
    const menuBox = popoverShadow.querySelector(".menu");
    while (menuBox.firstChild) menuBox.removeChild(menuBox.firstChild);

    const cfg = getSiteConfig(siteKey);

    // Header
    const header = document.createElement("div");
    header.className = "header";
    const brandTitle = document.createElement("span");
    brandTitle.className = "brand-title";
    const dot = document.createElement("span");
    dot.className = "brand-dot";
    const titleTxt = document.createElement("span");
    titleTxt.textContent = "IZZ VIDEO";
    brandTitle.appendChild(dot);
    brandTitle.appendChild(titleTxt);

    const siteTag = document.createElement("span");
    siteTag.className = "site-tag";
    siteTag.textContent = cfg.label.toUpperCase();

    header.appendChild(brandTitle);
    header.appendChild(siteTag);
    menuBox.appendChild(header);

    // Preview Only quick button
    const previewBtn = document.createElement("button");
    previewBtn.className = "item";
    const pName = document.createElement("span");
    pName.textContent = "Preview Only (Inspect in App)";
    const pBadge = document.createElement("span");
    pBadge.className = "orange-badge";
    pBadge.textContent = "PREVIEW";
    previewBtn.appendChild(pName);
    previewBtn.appendChild(pBadge);
    previewBtn.addEventListener("click", (e) => {
      e.stopPropagation();
      closePopover();
      grabFromAdapter({
        url: urlResolver(),
        preset: cfg.preset,
        autoStart: false,
        source: `native-${siteKey}-preview`,
        videoEl,
        controller
      });
    });
    menuBox.appendChild(previewBtn);

    const sep1 = document.createElement("div");
    sep1.className = "sep";
    menuBox.appendChild(sep1);

    const secPresets = document.createElement("div");
    secPresets.className = "section-title";
    secPresets.textContent = "CONNECT & EXPORT AS";
    menuBox.appendChild(secPresets);

    for (const preset of PRESETS) {
      const btn = document.createElement("button");
      btn.className = "item" + (cfg.preset === preset.id ? " active" : "");
      const nameSpan = document.createElement("span");
      nameSpan.textContent = preset.label;
      const badgeSpan = document.createElement("span");
      badgeSpan.className = "badge";
      badgeSpan.textContent = preset.badge;
      btn.appendChild(nameSpan);
      btn.appendChild(badgeSpan);
      btn.addEventListener("click", async (e) => {
        e.stopPropagation();
        closePopover();
        await saveSiteOverride(siteKey, { defaultPreset: preset.id });
        grabFromAdapter({
          url: urlResolver(),
          preset: preset.id,
          autoStart: true,
          source: `native-${siteKey}-preset`,
          videoEl,
          controller
        });
      });
      menuBox.appendChild(btn);
    }

    // Streams section (async fetch merged with DOM)
    const tabStreams = await fetchTabStreams();
    const domStreams = collectDOMVideoStreams(videoEl);
    const merged = [...domStreams];
    for (const s of tabStreams) {
      if (s?.url && !merged.some((m) => m.url === s.url)) {
        merged.push(s);
      }
    }

    if (merged.length > 0) {
      const sepS = document.createElement("div");
      sepS.className = "sep";
      menuBox.appendChild(sepS);

      const secStreams = document.createElement("div");
      secStreams.className = "section-title";
      secStreams.textContent = "DETECTED STREAMS";
      menuBox.appendChild(secStreams);

      for (const stream of merged.slice(0, 5)) {
        const sBtn = document.createElement("button");
        sBtn.className = "item";
        sBtn.title = stream.url;

        const nameEl = document.createElement("span");
        nameEl.className = "stream-name";
        const sizeText = formatStreamBytes(stream.sizeBytes);
        const label = stream.filenameHint || stream.url;
        nameEl.textContent = sizeText ? `${label} (${sizeText})` : label;

        const kindEl = document.createElement("span");
        kindEl.className = "orange-badge";
        kindEl.textContent = stream.kind || "MEDIA";

        sBtn.appendChild(nameEl);
        sBtn.appendChild(kindEl);
        sBtn.addEventListener("click", (e) => {
          e.stopPropagation();
          closePopover();
          grabFromAdapter({
            url: stream.url,
            explicitStreamURL: stream.url,
            preset: cfg.preset,
            source: `native-${siteKey}-stream`,
            videoEl,
            controller
          });
        });
        menuBox.appendChild(sBtn);
      }
    }

    // Per-site button customization section
    const sepMode = document.createElement("div");
    sepMode.className = "sep";
    menuBox.appendChild(sepMode);

    const secMode = document.createElement("div");
    secMode.className = "section-title";
    secMode.textContent = `BUTTON STYLE ON ${cfg.label.toUpperCase()}`;
    menuBox.appendChild(secMode);

    const modeRow = document.createElement("div");
    modeRow.className = "mode-row";

    const choices = cfg.hasNative
      ? [
          { id: "native", label: "Native Bar" },
          ...(supportsPlayerBar || cfg.supportsPlayerBar ? [{ id: "playerBar", label: "Player Bar" }] : []),
          { id: "edge", label: "Edge Dock" },
          { id: "hidden", label: "Hide Site", danger: true }
        ]
      : [
          { id: "edge", label: "Edge Dock" },
          { id: "hidden", label: "Hide Site", danger: true }
        ];

    for (const c of choices) {
      const chip = document.createElement("button");
      chip.className = "mode-chip" + (cfg.mode === c.id ? " active" : "") + (c.danger ? " danger" : "");
      chip.textContent = c.label;
      chip.addEventListener("click", async (e) => {
        e.stopPropagation();
        closePopover();
        await saveSiteOverride(siteKey, { mode: c.id });
      });
      modeRow.appendChild(chip);
    }

    menuBox.appendChild(modeRow);

    // Position fixed popover safely inside viewport
    popoverHost.style.display = "block";
    popoverHost.style.left = "0px";
    popoverHost.style.top = "0px";

    const rect = anchorEl.getBoundingClientRect();
    const menuW = 268;
    const menuH = Math.min(menuBox.scrollHeight || 360, 410);
    const pad = 10;

    let left = rect.right - menuW;
    if (left < pad) left = Math.min(rect.left, window.innerWidth - menuW - pad);
    left = Math.max(pad, Math.min(left, window.innerWidth - menuW - pad));

    let top = rect.bottom + 8;
    if (top + menuH > window.innerHeight - pad) {
      const aboveTop = rect.top - menuH - 8;
      top = aboveTop >= pad ? aboveTop : Math.max(pad, window.innerHeight - menuH - pad);
    }

    popoverHost.style.left = `${Math.round(left)}px`;
    popoverHost.style.top = `${Math.round(top)}px`;
  }

  function bindInteractiveHandlers({
    primaryEl,
    menuTriggerEl = null,
    siteKey,
    videoElResolver = () => null,
    urlResolver = () => window.location.href,
    controller,
    supportsPlayerBar = false
  }) {
    if (!primaryEl) return;

    primaryEl.addEventListener("click", (e) => {
      e.preventDefault();
      e.stopPropagation();
      if (e.altKey || e.shiftKey) {
        openPopoverMenu({
          anchorEl: primaryEl,
          siteKey,
          videoEl: videoElResolver(),
          urlResolver,
          controller,
          supportsPlayerBar
        });
        return;
      }
      closePopover();
      grabFromAdapter({
        url: urlResolver(),
        source: `native-${siteKey}`,
        videoEl: videoElResolver(),
        controller
      });
    });

    primaryEl.addEventListener("contextmenu", (e) => {
      e.preventDefault();
      e.stopPropagation();
      openPopoverMenu({
        anchorEl: primaryEl,
        siteKey,
        videoEl: videoElResolver(),
        urlResolver,
        controller,
        supportsPlayerBar
      });
    });

    if (menuTriggerEl) {
      menuTriggerEl.addEventListener("click", (e) => {
        e.preventDefault();
        e.stopPropagation();
        openPopoverMenu({
          anchorEl: menuTriggerEl,
          siteKey,
          videoEl: videoElResolver(),
          urlResolver,
          controller,
          supportsPlayerBar
        });
      });
    }
  }

  function createConnectPill({
    orientation = "landscape",
    compact = false,
    dark = true,
    siteKey,
    videoElResolver = () => null,
    urlResolver = () => window.location.href,
    supportsPlayerBar = false,
    idleLabel = "Connect Video"
  }) {
    const shell = document.createElement("div");
    shell.className =
      `izz-pill-shell ${orientation === "vertical" ? "izz-vertical" : "izz-landscape"}` +
      (compact ? " izz-compact" : "");
    shell.setAttribute("data-izz-theme", dark ? "dark" : "light");
    shell.setAttribute("data-izz-state", "idle");

    const mainBtn = document.createElement("button");
    mainBtn.type = "button";
    mainBtn.className = "izz-pill-main";
    mainBtn.title = "Connect Video to IZZ Menu Bar (or click ▾ for quality presets)";

    const dot = document.createElement("span");
    dot.className = "izz-pill-dot";

    const labelEl = document.createElement("span");
    labelEl.className = "izz-pill-text";
    labelEl.textContent = idleLabel;

    mainBtn.appendChild(dot);
    mainBtn.appendChild(labelEl);

    const chevBtn = document.createElement("button");
    chevBtn.type = "button";
    chevBtn.className = "izz-pill-chev";
    chevBtn.title = "Export Presets, Preview & Streams";
    chevBtn.textContent = "▾";

    shell.appendChild(mainBtn);
    shell.appendChild(chevBtn);

    const controller = {
      idleLabel,
      isAlive: () => shell.isConnected,
      setTheme(isDark) {
        shell.setAttribute("data-izz-theme", isDark ? "dark" : "light");
      },
      setState(kind, text) {
        shell.setAttribute("data-izz-state", kind);
        labelEl.textContent = text || idleLabel;
      }
    };

    bindInteractiveHandlers({
      primaryEl: mainBtn,
      menuTriggerEl: chevBtn,
      siteKey,
      videoElResolver,
      urlResolver,
      controller,
      supportsPlayerBar
    });

    return { shell, mainBtn, chevBtn, controller };
  }

  window.__IZZVideoCommon = {
    PRESETS,
    SITE_CATALOG,
    state,
    siteKeyForHost,
    siteInfo,
    getSiteConfig,
    updateSettings,
    saveSiteOverride,
    toAbsoluteURL,
    isDarkSurface,
    isElementVisible,
    collectDOMVideoStreams,
    fetchTabStreams,
    createSvgEl,
    createIcon,
    grabFromAdapter,
    openPopoverMenu,
    closePopover,
    bindInteractiveHandlers,
    createConnectPill
  };
})();