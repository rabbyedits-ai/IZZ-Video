(() => {
  const C = window.__IZZVideoCommon;
  if (!C) return;

  const MARKER_ATTR = "data-izzvideo-fb";
  const ACTION_WORDS = ["like", "comment", "share", "react", "send", "লাইক", "মন্তব্য", "শেয়ার", "শেয়ার"];

  function cleanupAllFacebookNodes(keepSet = new Set()) {
    for (const el of document.querySelectorAll(`[${MARKER_ATTR}]`)) {
      if (!keepSet.has(el)) el.remove();
    }
  }

  function resolveFacebookVideoURL(video) {
    const pageURL = window.location.href;
    if (
      /\/(reel|reels|watch|videos)\b/.test(window.location.pathname) ||
      new URLSearchParams(window.location.search).has("v")
    ) {
      return pageURL;
    }

    const scope =
      video?.closest("[role='article']") ||
      video?.closest("[data-pagelet]") ||
      video?.closest("div[aria-posinset]") ||
      video?.parentElement?.parentElement;

    const link = scope?.querySelector(
      "a[href*='/reel/'], a[href*='/reels/'], a[href*='/videos/'], a[href*='/watch']"
    );
    if (link?.getAttribute("href")) {
      return C.toAbsoluteURL(link.getAttribute("href"));
    }
    return pageURL;
  }

  function isActionButton(el) {
    const role = el.getAttribute("role");
    const tag = el.tagName;
    if (role !== "button" && tag !== "BUTTON" && role !== "link") return false;
    const label = (el.getAttribute("aria-label") || el.textContent || "").trim().toLowerCase();
    if (!label) return false;
    return ACTION_WORDS.some((w) => label.includes(w));
  }

  function findFacebookReelsRail(video) {
    const vRect = video.getBoundingClientRect();
    if (vRect.width < 160 || vRect.height < 240) return null;

    const candidates = [];
    for (const el of document.querySelectorAll("[role='button'], button")) {
      if (el.closest(`[${MARKER_ATTR}]`)) continue;
      if (!C.isElementVisible(el, 18, 18)) continue;
      if (!isActionButton(el)) continue;

      const bRect = el.getBoundingClientRect();
      const nearRightSide = bRect.left >= vRect.right - 36 && bRect.left <= vRect.right + 210;
      const withinVerticalSpan = bRect.top >= vRect.top - 40 && bRect.bottom <= vRect.bottom + 80;
      if (nearRightSide && withinVerticalSpan) {
        candidates.push({ el, rect: bRect });
      }
    }

    if (candidates.length < 2) return null;

    candidates.sort((a, b) => a.rect.top - b.rect.top);
    const first = candidates[0];
    const aligned = candidates.filter(
      (c) => Math.abs((c.rect.left + c.rect.width / 2) - (first.rect.left + first.rect.width / 2)) < 48
    );
    if (aligned.length < 2) return null;

    let railParent = aligned[0].el.parentElement;
    for (let depth = 0; depth < 10 && railParent; depth++) {
      if (railParent.contains(aligned[1].el)) {
        const directRowChild = Array.from(railParent.children).find((ch) =>
          ch.contains(aligned[0].el)
        );
        const secondRowChild = Array.from(railParent.children).find((ch) =>
          ch.contains(aligned[1].el)
        );
        if (directRowChild && secondRowChild && directRowChild !== secondRowChild) {
          return { rail: railParent, beforeChild: directRowChild, onDark: C.isDarkSurface(railParent) };
        }
      }
      railParent = railParent.parentElement;
    }
    return null;
  }

  function findFacebookFeedBar(video) {
    const scope =
      video.closest("[role='article']") ||
      video.closest("[role='dialog']") ||
      video.closest("[data-pagelet*='Feed']") ||
      video.closest("div[aria-posinset]") ||
      video.closest("[role='main']");
    if (!scope) return null;

    const vRect = video.getBoundingClientRect();
    const rowBtns = [];
    for (const el of scope.querySelectorAll("[role='button'], button")) {
      if (el.closest(`[${MARKER_ATTR}]`)) continue;
      if (!C.isElementVisible(el, 32, 20)) continue;
      const label = (el.getAttribute("aria-label") || el.textContent || "").trim().toLowerCase();
      if (!ACTION_WORDS.some((w) => label === w || label.includes(w))) continue;
      const r = el.getBoundingClientRect();
      const belowVideo = r.top >= vRect.bottom - 16 && r.top <= vRect.bottom + 280;
      const inWatchPanel = r.left >= vRect.right - 20 && r.top >= vRect.top && r.top <= vRect.bottom;
      if (belowVideo || inWatchPanel) {
        rowBtns.push({ el, rect: r });
      }
    }

    if (rowBtns.length < 2) return null;
    for (let i = 0; i < rowBtns.length; i++) {
      for (let j = i + 1; j < rowBtns.length; j++) {
        if (Math.abs(rowBtns[i].rect.top - rowBtns[j].rect.top) < 16) {
          let rowParent = rowBtns[i].el.parentElement;
          for (let d = 0; d < 5 && rowParent; d++) {
            if (rowParent.contains(rowBtns[j].el)) {
              const rRect = rowParent.getBoundingClientRect();
              if (rRect.width >= 200 && rRect.height <= 68) {
                return { row: rowParent, onDark: C.isDarkSurface(rowParent) };
              }
            }
            rowParent = rowParent.parentElement;
          }
        }
      }
    }
    return null;
  }

  function buildFacebookReelButton(railInfo, video) {
    const wrap = document.createElement("div");
    wrap.className = "izz-vertical-wrap";
    wrap.setAttribute(MARKER_ATTR, "reel-btn");

    const pillBtn = document.createElement("button");
    pillBtn.type = "button";
    pillBtn.className = "izz-glass-pill izz-vertical-pill";
    pillBtn.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");
    pillBtn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets)";
    pillBtn.textContent = "Connect";

    wrap.appendChild(pillBtn);

    const controller = {
      idleLabel: "Connect",
      isAlive: () => wrap.isConnected,
      setState(kind, text) {
        pillBtn.setAttribute("data-izz-state", kind);
        pillBtn.textContent = text || "Connect";
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: pillBtn,
      siteKey: "facebook",
      videoElResolver: () => video,
      urlResolver: () => resolveFacebookVideoURL(video),
      controller
    });

    return wrap;
  }

  function buildFacebookFeedButton(barInfo, video) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "izz-glass-pill izz-inline-pill";
    btn.setAttribute(MARKER_ATTR, "feed-btn");
    btn.setAttribute("data-izz-theme", barInfo.onDark ? "dark" : "light");
    btn.style.marginLeft = "6px";
    btn.title = "Connect Video to IZZ Menu Bar (Right-click for presets)";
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
      siteKey: "facebook",
      videoElResolver: () => video,
      urlResolver: () => resolveFacebookVideoURL(video),
      controller
    });

    return btn;
  }

  function update(cfg) {
    if (cfg.mode === "hidden" || cfg.mode === "edge") {
      cleanupAllFacebookNodes();
      return false;
    }

    const keep = new Set();
    const videos = Array.from(document.querySelectorAll("video")).filter((v) =>
      C.isElementVisible(v, 180, 140)
    );

    for (const video of videos) {
      const reelInfo = findFacebookReelsRail(video);
      if (reelInfo) {
        const existing = reelInfo.rail.querySelector(`[${MARKER_ATTR}="reel-btn"]`);
        if (existing) {
          existing.querySelector("button")?.setAttribute("data-izz-theme", reelInfo.onDark ? "dark" : "light");
          keep.add(existing);
        } else {
          const reelBtn = buildFacebookReelButton(reelInfo, video);
          reelInfo.rail.insertBefore(reelBtn, reelInfo.beforeChild);
          keep.add(reelBtn);
        }
        continue;
      }

      const feedInfo = findFacebookFeedBar(video);
      if (feedInfo) {
        const existing = feedInfo.row.querySelector(`[${MARKER_ATTR}="feed-btn"]`);
        if (existing) {
          existing.setAttribute("data-izz-theme", feedInfo.onDark ? "dark" : "light");
          keep.add(existing);
        } else {
          const feedBtn = buildFacebookFeedButton(feedInfo, video);
          feedInfo.row.appendChild(feedBtn);
          keep.add(feedBtn);
        }
      }
    }

    cleanupAllFacebookNodes(keep);
    return keep.size > 0;
  }

  window.__IZZVideoAdapters = window.__IZZVideoAdapters || {};
  window.__IZZVideoAdapters.facebook = {
    update,
    cleanup: () => cleanupAllFacebookNodes()
  };
})();