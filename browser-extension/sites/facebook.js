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

  /**
   * Locates Facebook Reels right-hand vertical stack ([Like], [Comment], [Share], [...])
   * strictly outside or along the right flank of the active vertical video.
   */
  function findFacebookReelsRail(video) {
    const vRect = video.getBoundingClientRect();
    if (vRect.width < 160 || vRect.height < 240) return null;

    // Candidate buttons aligned to the right edge / column outside the video
    const candidates = [];
    let containerScope = video.parentElement;
    for (let i = 0; i < 8 && containerScope; i++) {
      const scopeRect = containerScope.getBoundingClientRect();
      if (scopeRect.width >= vRect.width + 44) break;
      containerScope = containerScope.parentElement;
    }
    const root = containerScope || document.body;
    if (!root) return null;

    for (const el of root.querySelectorAll("[role='button'], button")) {
      if (el.closest(`[${MARKER_ATTR}]`)) continue;
      if (!C.isElementVisible(el, 18, 18)) continue;
      if (!isActionButton(el)) continue;

      const bRect = el.getBoundingClientRect();
      // Right-rail buttons live near or just right of video's right boundary & stacked vertically
      const nearRightSide = bRect.left >= vRect.right - 64 && bRect.left <= vRect.right + 170;
      const withinVerticalSpan = bRect.top >= vRect.top - 40 && bRect.bottom <= vRect.bottom + 80;
      if (nearRightSide && withinVerticalSpan) {
        candidates.push({ el, rect: bRect });
      }
    }

    if (candidates.length < 2) return null;

    // Sort top to bottom and verify vertical stacking (X centers aligned)
    candidates.sort((a, b) => a.rect.top - b.rect.top);
    const first = candidates[0];
    const aligned = candidates.filter(
      (c) => Math.abs((c.rect.left + c.rect.width / 2) - (first.rect.left + first.rect.width / 2)) < 44
    );
    if (aligned.length < 2) return null;

    // Find lowest common parent whose direct children align vertically for Like / Comment / Share
    let railParent = aligned[0].el.parentElement;
    for (let depth = 0; depth < 6 && railParent; depth++) {
      const containsSecond = railParent.contains(aligned[1].el);
      if (containsSecond) {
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

  /**
   * Locates horizontal Like / Comment / Share bar below a Facebook Feed / Watch post video.
   */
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
      // Horizontal action bar either sits below the video OR inside Watch right-hand metadata header
      const belowVideo = r.top >= vRect.bottom - 16 && r.top <= vRect.bottom + 280;
      const inWatchPanel = r.left >= vRect.right - 20 && r.top >= vRect.top && r.top <= vRect.bottom;
      if (belowVideo || inWatchPanel) {
        rowBtns.push({ el, rect: r });
      }
    }

    if (rowBtns.length < 2) return null;
    // Match two items on the same horizontal row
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
    const btnWrap = document.createElement("div");
    btnWrap.className = "izz-fb-reel-wrap";
    btnWrap.setAttribute(MARKER_ATTR, "reel-btn");
    btnWrap.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");

    const circleBtn = document.createElement("button");
    circleBtn.type = "button";
    circleBtn.className = "izz-fb-reel-circle";
    circleBtn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets)";

    const iconSlot = document.createElement("span");
    iconSlot.className = "izz-fb-reel-icon";
    iconSlot.appendChild(C.createIcon("download-arrow", { size: 22, strokeWidth: 2.1 }));
    circleBtn.appendChild(iconSlot);

    const label = document.createElement("span");
    label.className = "izz-fb-reel-label";
    label.textContent = "Connect";

    btnWrap.appendChild(circleBtn);
    btnWrap.appendChild(label);

    const controller = {
      idleLabel: "Connect",
      isAlive: () => btnWrap.isConnected,
      setState(kind, text) {
        btnWrap.setAttribute("data-izz-state", kind);
        label.textContent = text || "Connect";
        while (iconSlot.firstChild) iconSlot.removeChild(iconSlot.firstChild);
        iconSlot.appendChild(
          C.createIcon(kind === "success" ? "check" : "download-arrow", {
            size: 22,
            strokeWidth: kind === "success" ? 2.5 : 2.1
          })
        );
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: circleBtn,
      siteKey: "facebook",
      videoElResolver: () => video,
      urlResolver: () => resolveFacebookVideoURL(video),
      controller
    });

    return btnWrap;
  }

  function buildFacebookFeedButton(barInfo, video) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "izz-fb-feed-btn";
    btn.setAttribute(MARKER_ATTR, "feed-btn");
    btn.setAttribute("data-izz-theme", barInfo.onDark ? "dark" : "light");
    btn.title = "Connect Video to IZZ Menu Bar (Right-click for presets)";

    const iconSlot = document.createElement("span");
    iconSlot.className = "izz-fb-feed-icon";
    iconSlot.appendChild(C.createIcon("download-arrow", { size: 17, strokeWidth: 2 }));

    const label = document.createElement("span");
    label.className = "izz-fb-feed-label";
    label.textContent = "Connect";

    btn.appendChild(iconSlot);
    btn.appendChild(label);

    const controller = {
      idleLabel: "Connect",
      isAlive: () => btn.isConnected,
      setState(kind, text) {
        btn.setAttribute("data-izz-state", kind);
        label.textContent = text || "Connect";
        while (iconSlot.firstChild) iconSlot.removeChild(iconSlot.firstChild);
        iconSlot.appendChild(
          C.createIcon(kind === "success" ? "check" : "download-arrow", {
            size: 17,
            strokeWidth: kind === "success" ? 2.4 : 2
          })
        );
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
      // 1. Check Reels right-hand rail first
      const reelInfo = findFacebookReelsRail(video);
      if (reelInfo) {
        const existing = reelInfo.rail.querySelector(`[${MARKER_ATTR}="reel-btn"]`);
        if (existing) {
          existing.setAttribute("data-izz-theme", reelInfo.onDark ? "dark" : "light");
          keep.add(existing);
        } else {
          const reelBtn = buildFacebookReelButton(reelInfo, video);
          reelInfo.rail.insertBefore(reelBtn, reelInfo.beforeChild);
          keep.add(reelBtn);
        }
        continue;
      }

      // 2. Feed / Watch post Like-Comment-Share bar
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