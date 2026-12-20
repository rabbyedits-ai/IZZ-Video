(() => {
  if (window.__izzVideoCoordinatorInitialized) return;
  window.__izzVideoCoordinatorInitialized = true;

  const C = window.__IZZVideoCommon;
  const Adapters = window.__IZZVideoAdapters || {};
  const EdgeDock = window.__IZZVideoGenericDock;

  let lastURL = window.location.href;
  let lastStreamPollAt = 0;
  let rafPending = false;
  let lastPointer = { x: null, y: null };

  function maybePollTabStreams() {
    const now = Date.now();
    if (now - lastStreamPollAt < 2000) return;
    lastStreamPollAt = now;
    C.fetchTabStreams();
  }

  function cleanupOtherAdapters(activeKey) {
    for (const [key, adapter] of Object.entries(Adapters)) {
      if (key !== activeKey && typeof adapter?.cleanup === "function") {
        adapter.cleanup();
      }
    }
  }

  function runCoordinator(pointerX = null, pointerY = null) {
    if (window.location.href !== lastURL) {
      lastURL = window.location.href;
      C.state.cachedStreams = [];
      C.closePopover();
      EdgeDock?.resetDismissal?.();
    }

    const globalEnabled = C.state.settings.showFloatingButton !== false;
    const siteKey = C.siteKeyForHost();
    const cfg = C.getSiteConfig(siteKey);

    if (!globalEnabled || cfg.mode === "hidden") {
      cleanupOtherAdapters("__none__");
      EdgeDock?.hide?.();
      return;
    }

    maybePollTabStreams();
    cleanupOtherAdapters(siteKey);

    const adapter = Adapters[siteKey];
    let nativeHandled = false;

    if (adapter && cfg.mode !== "edge") {
      try {
        nativeHandled = Boolean(adapter.update(cfg));
      } catch {
        nativeHandled = false;
      }
    } else if (adapter) {
      adapter.cleanup?.();
    }

    // On optimized sites (YouTube, Facebook, Instagram, X, TikTok, etc.), keep the
    // video canvas clean unless the user explicitly selected "Edge Dock".
    if (nativeHandled || (cfg.hasNative && cfg.mode !== "edge")) {
      EdgeDock?.hide?.();
    } else {
      EdgeDock?.update?.({ pointerX, pointerY, siteKey });
    }
  }

  function scheduleUpdate(x = null, y = null) {
    if (x !== null && y !== null) {
      lastPointer = { x, y };
    }
    if (rafPending) return;
    rafPending = true;
    requestAnimationFrame(() => {
      rafPending = false;
      runCoordinator(lastPointer.x, lastPointer.y);
    });
  }

  async function syncSettings() {
    try {
      const settings = await chrome.runtime.sendMessage({ type: "GET_SETTINGS" });
      if (settings) {
        C.updateSettings(settings);
        scheduleUpdate();
      }
    } catch {
      // Ignore
    }
  }

  chrome.storage.onChanged.addListener((changes, areaName) => {
    if (areaName !== "local") return;
    const patch = {};
    if (changes.showFloatingButton) patch.showFloatingButton = changes.showFloatingButton.newValue;
    if (changes.defaultPreset) patch.defaultPreset = changes.defaultPreset.newValue;
    if (changes.autoStart) patch.autoStart = changes.autoStart.newValue;
    if (changes.syncCookies) patch.syncCookies = changes.syncCookies.newValue;
    if (changes.siteOverrides) patch.siteOverrides = changes.siteOverrides.newValue;
    C.updateSettings(patch);
    scheduleUpdate();
  });

  window.addEventListener("izzvideo-settings-updated", () => scheduleUpdate());
  window.addEventListener("mousemove", (e) => scheduleUpdate(e.clientX, e.clientY), { passive: true });
  window.addEventListener("scroll", () => scheduleUpdate(), { passive: true, capture: true });
  window.addEventListener("resize", () => scheduleUpdate(), { passive: true });
  window.addEventListener("popstate", () => scheduleUpdate());
  document.addEventListener("fullscreenchange", () => scheduleUpdate());
  document.addEventListener("yt-navigate-finish", () => {
    setTimeout(() => scheduleUpdate(), 120);
    setTimeout(() => scheduleUpdate(), 500);
  });
  document.addEventListener("yt-page-data-updated", () => {
    setTimeout(() => scheduleUpdate(), 150);
  });

  const observer = new MutationObserver(() => scheduleUpdate());
  if (document.body) {
    observer.observe(document.body, { childList: true, subtree: true });
  }

  setInterval(() => scheduleUpdate(), 850);
  syncSettings();
  scheduleUpdate();
})();