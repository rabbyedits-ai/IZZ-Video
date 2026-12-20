(() => {
  const C = window.__IZZVideoCommon;
  if (!C) return;

  const MARKER_ATTR = "data-izzvideo-ig";
  const RAIL_LABELS = [
    "like", "unlike", "comment", "share", "repost", "remix", "save", "remove", "more", "audio",
    "পছন্দ", "মন্তব্য", "শেয়ার", "শেয়ার", "সেভ"
  ];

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

  function labelForNode(el) {
    const a1 = el.getAttribute("aria-label") || "";
    const a2 = el.querySelector("svg[aria-label]")?.getAttribute("aria-label") || "";
    const title = el.getAttribute("title") || el.querySelector("title")?.textContent || "";
    return `${a1} ${a2} ${title}`.trim().toLowerCase();
  }

  function matchesIgLabel(label) {
    return RAIL_LABELS.some((w) => label.includes(w));
  }

  function pickMostCenteredVideo(videos) {
    let best = null;
    let bestScore = -Infinity;
    const midY = window.innerHeight / 2;

    for (const v of videos) {
      const r = v.getBoundingClientRect();
      if (r.bottom < 40 || r.top > window.innerHeight - 40) continue;
      const visibleH = Math.min(r.bottom, window.innerHeight) - Math.max(r.top, 0);
      const distPenalty = Math.abs(r.top + r.height / 2 - midY);
      const playingBoost = !v.paused && !v.ended ? 400 : 0;
      const score = visibleH + playingBoost - distPenalty;
      if (score > bestScore) {
        bestScore = score;
        best = v;
      }
    }
    return best;
  }

  /**
   * Document-wide semantic + geometric lookup for Instagram Reels vertical right-hand stack.
   * Immune to deep React wrappers / portal splits.
   */
  function findInstagramReelsRail(video) {
    const vRect = video.getBoundingClientRect();
    if (vRect.width < 160 || vRect.height < 240) return null;

    const seenTargets = new Set();
    const candidates = [];

    for (const node of document.querySelectorAll("svg[aria-label], [role='button'][aria-label], button[aria-label]")) {
      if (node.closest(`[${MARKER_ATTR}]`)) continue;
      const label = labelForNode(node);
      if (!label || !matchesIgLabel(label)) continue;

      const interactive = node.closest("[role='button'], button") || node.parentElement;
      if (!interactive || seenTargets.has(interactive)) continue;
      if (!C.isElementVisible(interactive, 14, 14)) continue;

      const r = interactive.getBoundingClientRect();
      // Right-hand rail beside vertical Reel player (strictly outside or right column)
      const onRightColumn = r.left >= vRect.right - 28 && r.left <= vRect.right + 220;
      const inVerticalRange = r.top >= vRect.top - 50 && r.bottom <= vRect.bottom + 90;
      if (onRightColumn && inVerticalRange) {
        seenTargets.add(interactive);
        candidates.push({ el: interactive, rect: r });
      }
    }

    if (candidates.length >= 2) {
      candidates.sort((a, b) => a.rect.top - b.rect.top);
      const first = candidates[0];
      const stacked = candidates.filter(
        (c) => Math.abs((c.rect.left + c.rect.width / 2) - (first.rect.left + first.rect.width / 2)) < 48
      );

      if (stacked.length >= 2) {
        let stackParent = stacked[0].el.parentElement;
        for (let d = 0; d < 12 && stackParent; d++) {
          if (stackParent.contains(stacked[1].el)) {
            const firstChild = Array.from(stackParent.children).find((ch) => ch.contains(stacked[0].el));
            const secondChild = Array.from(stackParent.children).find((ch) => ch.contains(stacked[1].el));
            if (firstChild && secondChild && firstChild !== secondChild) {
              return {
                mode: "dom",
                rail: stackParent,
                beforeChild: firstChild,
                onDark: C.isDarkSurface(stackParent)
              };
            }
          }
          stackParent = stackParent.parentElement;
        }

        // Detached column fallback still anchors flush above Heart button cleanly outside video
        const topRect = stacked[0].rect;
        return {
          mode: "gutter",
          left: Math.round(Math.max(vRect.right + 14, topRect.left + topRect.width / 2 - 15)),
          top: Math.round(Math.max(18, topRect.top - 92)),
          onDark: C.isDarkSurface(document.body)
        };
      }
    }

    // Dedicated portrait Reels page fallback: right-side vertical capsule outside Reel edge
    if (/\/(reel|reels)\//.test(window.location.pathname) && vRect.height > vRect.width * 1.15 && window.innerWidth - vRect.right >= 54) {
      return {
        mode: "gutter",
        left: Math.round(vRect.right + 16),
        top: Math.round(Math.min(Math.max(vRect.top + vRect.height * 0.24, 72), window.innerHeight - 140)),
        onDark: C.isDarkSurface(document.body)
      };
    }

    return null;
  }

  /**
   * Horizontal post action bar (<section> under media inside <article> or modal [role='dialog']).
   */
  function findInstagramPostBar(video) {
    const scope =
      video.closest("article") ||
      video.closest("div[role='dialog']") ||
      video.closest("[role='presentation']")?.parentElement;
    if (!scope) return null;

    const vRect = video.getBoundingClientRect();
    const btns = [];
    for (const node of scope.querySelectorAll("button, [role='button'], svg[aria-label]")) {
      if (node.closest(`[${MARKER_ATTR}]`)) continue;
      const interactive = node.closest("button, [role='button']") || node;
      if (!C.isElementVisible(interactive, 14, 14)) continue;
      const label = labelForNode(interactive);
      if (!label || !matchesIgLabel(label)) continue;
      const r = interactive.getBoundingClientRect();
      if (r.top >= vRect.bottom - 24 && r.top <= vRect.bottom + 140) {
        btns.push({ el: interactive, rect: r });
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
          for (let d = 0; d < 6 && parent; d++) {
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

  function buildInstagramVerticalButton(railInfo, video, markerValue) {
    const wrap = document.createElement("div");
    wrap.className = railInfo.mode === "gutter" ? "izz-right-gutter-host" : "izz-vertical-wrap";
    wrap.setAttribute(MARKER_ATTR, markerValue);

    const pillBtn = document.createElement("button");
    pillBtn.type = "button";
    pillBtn.className = "izz-glass-pill izz-vertical-pill";
    pillBtn.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");
    pillBtn.title = "Connect Reel to IZZ Menu Bar (Right-click for quality presets)";
    pillBtn.textContent = "Connect";

    wrap.appendChild(pillBtn);

    if (railInfo.mode === "gutter") {
      wrap.style.left = `${railInfo.left}px`;
      wrap.style.top = `${railInfo.top}px`;
    }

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
    btn.className = "izz-glass-pill izz-inline-pill izz-compact";
    btn.setAttribute(MARKER_ATTR, "post-bar");
    btn.setAttribute("data-izz-theme", barInfo.onDark ? "dark" : "light");
    btn.style.marginLeft = "auto";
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
    const visibleVideos = Array.from(document.querySelectorAll("video")).filter((v) =>
      C.isElementVisible(v, 160, 140)
    );

    const activeVideo = pickMostCenteredVideo(visibleVideos);
    if (activeVideo) {
      const railInfo = findInstagramReelsRail(activeVideo);
      if (railInfo?.mode === "dom") {
        const existing = railInfo.rail.querySelector(`[${MARKER_ATTR}="reel-rail"]`);
        if (existing) {
          existing.querySelector("button")?.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");
          keep.add(existing);
        } else {
          const wrap = buildInstagramVerticalButton(railInfo, activeVideo, "reel-rail");
          railInfo.rail.insertBefore(wrap, railInfo.beforeChild);
          keep.add(wrap);
        }
      } else if (railInfo?.mode === "gutter") {
        let existingGutter = document.querySelector(`[${MARKER_ATTR}="reel-gutter"]`);
        if (existingGutter) {
          existingGutter.style.left = `${railInfo.left}px`;
          existingGutter.style.top = `${railInfo.top}px`;
          existingGutter.querySelector("button")?.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");
          keep.add(existingGutter);
        } else {
          const wrap = buildInstagramVerticalButton(railInfo, activeVideo, "reel-gutter");
          (document.fullscreenElement || document.documentElement).appendChild(wrap);
          keep.add(wrap);
        }
      }
    }

    // Also attach inline horizontal pill on Feed / Profile post cards
    for (const video of visibleVideos) {
      if (findInstagramReelsRail(video)) continue;
      const postBar = findInstagramPostBar(video);
      if (postBar) {
        const existing = postBar.bar.querySelector(`[${MARKER_ATTR}="post-bar"]`);
        if (existing) {
          existing.setAttribute("data-izz-theme", postBar.onDark ? "dark" : "light");
          keep.add(existing);
        } else {
          const btn = buildInstagramPostButton(postBar, video);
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