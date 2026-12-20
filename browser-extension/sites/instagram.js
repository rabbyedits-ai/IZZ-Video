(() => {
  const C = window.__IZZVideoCommon;
  if (!C) return;

  const MARKER_ATTR = "data-izzvideo-ig";
  const RAIL_LABELS = ["like", "unlike", "comment", "share", "repost", "save", "remove", "পছন্দ", "মন্তব্য", "শেয়ার"];

  function cleanupAllInstagramNodes(keepSet = new Set()) {
    for (const el of document.querySelectorAll(`[${MARKER_ATTR}]`)) {
      if (!keepSet.has(el)) el.remove();
    }
  }

  function resolveInstagramVideoURL(video) {
    const pageURL = window.location.href;
    if (/\/(reel|reels|p|tv)\//.test(window.location.pathname)) {
      return pageURL;
    }
    const scope =
      video?.closest("article") ||
      video?.closest("[role='dialog']") ||
      video?.closest("[role='presentation']") ||
      video?.parentElement?.parentElement?.parentElement;
    const link = scope?.querySelector("a[href*='/reel/'], a[href*='/reels/'], a[href*='/p/']");
    if (link?.getAttribute("href")) {
      return C.toAbsoluteURL(link.getAttribute("href"));
    }
    return pageURL;
  }

  function getSvgActionLabel(btnEl) {
    const aria = btnEl.getAttribute("aria-label") || "";
    const svgAria = btnEl.querySelector("svg")?.getAttribute("aria-label") || "";
    return `${aria} ${svgAria}`.trim().toLowerCase();
  }

  function isIgIconButton(el) {
    if (el.closest(`[${MARKER_ATTR}]`)) return false;
    const label = getSvgActionLabel(el);
    if (!label) return false;
    return RAIL_LABELS.some((word) => label.includes(word));
  }

  /**
   * Matches Instagram Reels vertical right-hand stack (Heart, Comment, Repost, Share, Bookmark, ...)
   * right outside the vertical video container.
   */
  function findInstagramReelsRail(video) {
    const vRect = video.getBoundingClientRect();
    if (vRect.width < 160 || vRect.height < 240) return null;

    let scope = video.parentElement;
    for (let i = 0; i < 8 && scope; i++) {
      const r = scope.getBoundingClientRect();
      if (r.width >= vRect.width + 38) break;
      scope = scope.parentElement;
    }
    const root = scope || document.body;
    if (!root) return null;

    const candidates = [];
    for (const btn of root.querySelectorAll("button, [role='button']")) {
      if (!C.isElementVisible(btn, 18, 18)) continue;
      if (!isIgIconButton(btn)) continue;
      const bRect = btn.getBoundingClientRect();
      // Right-hand rail beside or just inside right column of Reels layout
      const onRightColumn = bRect.left >= vRect.right - 48 && bRect.left <= vRect.right + 140;
      const verticallyAligned = bRect.top >= vRect.top - 40 && bRect.bottom <= vRect.bottom + 80;
      if (onRightColumn && verticallyAligned) {
        candidates.push({ el: btn, rect: bRect });
      }
    }

    if (candidates.length < 2) return null;
    candidates.sort((a, b) => a.rect.top - b.rect.top);

    const first = candidates[0];
    const stacked = candidates.filter(
      (c) => Math.abs((c.rect.left + c.rect.width / 2) - (first.rect.left + first.rect.width / 2)) < 38
    );
    if (stacked.length < 2) return null;

    let stackParent = stacked[0].el.parentElement;
    for (let d = 0; d < 6 && stackParent; d++) {
      if (stackParent.contains(stacked[1].el)) {
        const firstChild = Array.from(stackParent.children).find((ch) => ch.contains(stacked[0].el));
        const secondChild = Array.from(stackParent.children).find((ch) => ch.contains(stacked[1].el));
        if (firstChild && secondChild && firstChild !== secondChild) {
          return {
            rail: stackParent,
            beforeChild: firstChild,
            onDark: C.isDarkSurface(stackParent)
          };
        }
      }
      stackParent = stackParent.parentElement;
    }
    return null;
  }

  /**
   * Matches horizontal post action bar (<section> under media inside <article> or modal [role='dialog']).
   */
  function findInstagramPostBar(video) {
    const scope =
      video.closest("article") ||
      video.closest("div[role='dialog']") ||
      video.closest("[role='presentation']")?.parentElement;
    if (!scope) return null;

    const vRect = video.getBoundingClientRect();
    const btns = [];
    for (const btn of scope.querySelectorAll("button, [role='button']")) {
      if (!C.isElementVisible(btn, 18, 18)) continue;
      if (!isIgIconButton(btn)) continue;
      const r = btn.getBoundingClientRect();
      if (r.top >= vRect.bottom - 20 && r.top <= vRect.bottom + 140) {
        btns.push({ el: btn, rect: r });
      }
    }

    if (btns.length < 2) return null;
    for (let i = 0; i < btns.length; i++) {
      for (let j = i + 1; j < btns.length; j++) {
        if (Math.abs(btns[i].rect.top - btns[j].rect.top) < 16) {
          const section = btns[i].el.closest("section");
          if (section && section.contains(btns[j].el)) {
            return { bar: section, onDark: C.isDarkSurface(section) };
          }
          let parent = btns[i].el.parentElement;
          for (let d = 0; d < 4 && parent; d++) {
            if (parent.contains(btns[j].el) && parent.getBoundingClientRect().height <= 64) {
              return { bar: parent, onDark: C.isDarkSurface(parent) };
            }
            parent = parent.parentElement;
          }
        }
      }
    }
    return null;
  }

  function buildInstagramRailButton(railInfo, video) {
    const wrap = document.createElement("div");
    wrap.className = "izz-ig-rail-wrap";
    wrap.setAttribute(MARKER_ATTR, "reel-rail");
    wrap.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");

    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "izz-ig-rail-btn";
    btn.title = "Connect Reel to IZZ Menu Bar (Right-click for quality presets)";

    const iconSlot = document.createElement("span");
    iconSlot.className = "izz-ig-rail-icon";
    iconSlot.appendChild(C.createIcon("hairline-connect", { size: 24, strokeWidth: 1.9 }));

    const label = document.createElement("span");
    label.className = "izz-ig-rail-label";
    label.textContent = "Connect";

    btn.appendChild(iconSlot);
    btn.appendChild(label);
    wrap.appendChild(btn);

    const controller = {
      idleLabel: "Connect",
      isAlive: () => wrap.isConnected,
      setState(kind, text) {
        wrap.setAttribute("data-izz-state", kind);
        label.textContent = text || "Connect";
        while (iconSlot.firstChild) iconSlot.removeChild(iconSlot.firstChild);
        iconSlot.appendChild(
          C.createIcon(kind === "success" ? "check" : "hairline-connect", {
            size: 24,
            strokeWidth: kind === "success" ? 2.4 : 1.9
          })
        );
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: btn,
      siteKey: "instagram",
      videoElResolver: () => video,
      urlResolver: () => resolveInstagramVideoURL(video),
      controller
    });

    return wrap;
  }

  function buildInstagramPostButton(barInfo, video) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "izz-ig-feed-btn";
    btn.setAttribute(MARKER_ATTR, "post-bar");
    btn.setAttribute("data-izz-theme", barInfo.onDark ? "dark" : "light");
    btn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets)";

    const iconSlot = document.createElement("span");
    iconSlot.className = "izz-ig-feed-icon";
    iconSlot.appendChild(C.createIcon("hairline-connect", { size: 23, strokeWidth: 1.85 }));

    const statusTag = document.createElement("span");
    statusTag.className = "izz-ig-feed-status";

    btn.appendChild(iconSlot);
    btn.appendChild(statusTag);

    const controller = {
      idleLabel: "",
      isAlive: () => btn.isConnected,
      setState(kind, text) {
        btn.setAttribute("data-izz-state", kind);
        statusTag.textContent =
          kind === "active" || kind === "sending" ? text : kind === "success" ? "✓" : "";
        while (iconSlot.firstChild) iconSlot.removeChild(iconSlot.firstChild);
        iconSlot.appendChild(
          C.createIcon(kind === "success" ? "check" : "hairline-connect", {
            size: 23,
            strokeWidth: kind === "success" ? 2.3 : 1.85
          })
        );
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: btn,
      siteKey: "instagram",
      videoElResolver: () => video,
      urlResolver: () => resolveInstagramVideoURL(video),
      controller
    });

    return btn;
  }

  function update(cfg) {
    if (cfg.mode === "hidden" || cfg.mode === "edge") {
      cleanupAllInstagramNodes();
      return false;
    }

    const keep = new Set();
    const videos = Array.from(document.querySelectorAll("video")).filter((v) =>
      C.isElementVisible(v, 160, 140)
    );

    for (const video of videos) {
      const railInfo = findInstagramReelsRail(video);
      if (railInfo) {
        const existing = railInfo.rail.querySelector(`[${MARKER_ATTR}="reel-rail"]`);
        if (existing) {
          existing.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");
          keep.add(existing);
        } else {
          const btn = buildInstagramRailButton(railInfo, video);
          railInfo.rail.insertBefore(btn, railInfo.beforeChild);
          keep.add(btn);
        }
        continue;
      }

      const postBar = findInstagramPostBar(video);
      if (postBar) {
        const existing = postBar.bar.querySelector(`[${MARKER_ATTR}="post-bar"]`);
        if (existing) {
          existing.setAttribute("data-izz-theme", postBar.onDark ? "dark" : "light");
          keep.add(existing);
        } else {
          const btn = buildInstagramPostButton(postBar, video);
          // Insert neatly alongside left/right post icons
          postBar.bar.appendChild(btn);
          keep.add(btn);
        }
      }
    }

    cleanupAllInstagramNodes(keep);
    return keep.size > 0;
  }

  window.__IZZVideoAdapters = window.__IZZVideoAdapters || {};
  window.__IZZVideoAdapters.instagram = {
    update,
    cleanup: () => cleanupAllInstagramNodes()
  };
})();