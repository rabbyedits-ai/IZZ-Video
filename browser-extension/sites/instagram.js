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

  function findInstagramReelsRail(video) {
    const vRect = video.getBoundingClientRect();
    if (vRect.width < 160 || vRect.height < 240) return null;

    const seenTargets = new Set();
    const candidates = [];

    for (const node of document.querySelectorAll("svg, [role='button'][aria-label], button[aria-label]")) {
      if (node.closest(`[${MARKER_ATTR}]`)) continue;
      const label = labelForNode(node);
      if (!label || !matchesIgLabel(label)) continue;

      const interactive = node.closest("[role='button'], button") || node.parentElement;
      if (!interactive || seenTargets.has(interactive)) continue;
      if (!C.isElementVisible(interactive, 14, 14)) continue;

      const r = interactive.getBoundingClientRect();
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
        for (let d = 0; d < 14 && stackParent; d++) {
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

        const topRect = stacked[0].rect;
        return {
          mode: "gutter",
          left: Math.round(Math.max(vRect.right + 14, topRect.left + topRect.width / 2 - 15)),
          top: Math.round(Math.max(18, topRect.top - 128)),
          onDark: C.isDarkSurface(document.body)
        };
      }
    }

    if (/\/(reel|reels)\//.test(window.location.pathname) && vRect.height > vRect.width * 1.15 && window.innerWidth - vRect.right >= 54) {
      return {
        mode: "gutter",
        left: Math.round(vRect.right + 16),
        top: Math.round(Math.min(Math.max(vRect.top + vRect.height * 0.22, 64), window.innerHeight - 160)),
        onDark: C.isDarkSurface(document.body)
      };
    }

    return null;
  }

  function findInstagramPostBar(video) {
    const scope =
      video.closest("article") ||
      video.closest("div[role='dialog']") ||
      video.closest("[role='presentation']")?.parentElement;
    if (!scope) return null;

    const vRect = video.getBoundingClientRect();
    const btns = [];
    for (const node of scope.querySelectorAll("button, [role='button'], svg")) {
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

    const { shell } = C.createConnectPill({
      orientation: "vertical",
      dark: railInfo.onDark,
      siteKey: "instagram",
      videoElResolver: () => video,
      urlResolver: () => resolveInstagramVideoURL(video)
    });

    wrap.appendChild(shell);

    if (railInfo.mode === "gutter") {
      wrap.style.left = `${railInfo.left}px`;
      wrap.style.top = `${railInfo.top}px`;
    }

    return wrap;
  }

  function buildInstagramPostButton(barInfo, video) {
    const { shell } = C.createConnectPill({
      orientation: "landscape",
      compact: true,
      dark: barInfo.onDark,
      siteKey: "instagram",
      videoElResolver: () => video,
      urlResolver: () => resolveInstagramVideoURL(video)
    });
    shell.setAttribute(MARKER_ATTR, "post-bar");
    shell.style.marginLeft = "auto";
    return shell;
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
          existing.querySelector(".izz-pill-shell")?.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");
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
          existingGutter.querySelector(".izz-pill-shell")?.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");
          keep.add(existingGutter);
        } else {
          const wrap = buildInstagramVerticalButton(railInfo, activeVideo, "reel-gutter");
          (document.fullscreenElement || document.documentElement).appendChild(wrap);
          keep.add(wrap);
        }
      }
    }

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