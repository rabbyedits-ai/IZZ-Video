(() => {
  const C = window.__IZZVideoCommon;
  if (!C) return;

  const MARKER_ATTR = "data-izzvideo-social";

  function cleanupSocial(keepSet = new Set(), targetKey = null) {
    const sel = targetKey ? `[${MARKER_ATTR}="${targetKey}"]` : `[${MARKER_ATTR}]`;
    for (const el of document.querySelectorAll(sel)) {
      if (!keepSet.has(el)) el.remove();
    }
    // Also clean inside shreddit-post shadow roots on Reddit if present
    if (!targetKey || targetKey === "reddit") {
      for (const post of document.querySelectorAll("shreddit-post")) {
        if (!post.shadowRoot) continue;
        for (const el of post.shadowRoot.querySelectorAll(sel)) {
          if (!keepSet.has(el)) el.remove();
        }
      }
    }
  }

  /* ==================== X / TWITTER ==================== */
  function resolveTweetURL(tweet) {
    if (/\/status\/\d+/.test(window.location.pathname)) {
      return window.location.href;
    }
    const statusLink = tweet?.querySelector("a[href*='/status/']");
    if (statusLink?.getAttribute("href")) {
      return C.toAbsoluteURL(statusLink.getAttribute("href"));
    }
    return window.location.href;
  }

  function updateX(keep) {
    const tweets = document.querySelectorAll("article[data-testid='tweet'], article[role='article']");
    for (const tweet of tweets) {
      const hasMedia = tweet.querySelector("video, [data-testid='videoPlayer'], [data-testid='videoComponent']");
      if (!hasMedia) continue;

      const actionGroup = tweet.querySelector("div[role='group']");
      if (!actionGroup || !C.isElementVisible(actionGroup, 100, 20)) continue;

      const existing = actionGroup.querySelector(`[${MARKER_ATTR}="x"]`);
      if (existing) {
        existing.setAttribute("data-izz-theme", C.isDarkSurface(actionGroup) ? "dark" : "light");
        keep.add(existing);
        continue;
      }

      const dark = C.isDarkSurface(actionGroup);
      const wrap = document.createElement("div");
      wrap.className = "izz-x-wrap";
      wrap.setAttribute(MARKER_ATTR, "x");
      wrap.setAttribute("data-izz-theme", dark ? "dark" : "light");

      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "izz-x-btn";
      btn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets)";

      const halo = document.createElement("span");
      halo.className = "izz-x-halo";
      halo.appendChild(C.createIcon("x-connect", { size: 18, strokeWidth: 1.9 }));

      const statusText = document.createElement("span");
      statusText.className = "izz-x-status";

      btn.appendChild(halo);
      btn.appendChild(statusText);
      wrap.appendChild(btn);

      const controller = {
        idleLabel: "",
        isAlive: () => wrap.isConnected,
        setState(kind, text) {
          wrap.setAttribute("data-izz-state", kind);
          statusText.textContent =
            kind === "active" || kind === "sending" ? text : kind === "success" ? "✓" : "";
          while (halo.firstChild) halo.removeChild(halo.firstChild);
          halo.appendChild(
            C.createIcon(kind === "success" ? "check" : "x-connect", {
              size: 18,
              strokeWidth: kind === "success" ? 2.4 : 1.9
            })
          );
        }
      };

      C.bindInteractiveHandlers({
        primaryEl: btn,
        siteKey: "x",
        videoElResolver: () => tweet.querySelector("video"),
        urlResolver: () => resolveTweetURL(tweet),
        controller
      });

      actionGroup.appendChild(wrap);
      keep.add(wrap);
    }
    return keep.size > 0;
  }

  /* ==================== TIKTOK ==================== */
  function resolveTikTokURL(scope) {
    if (/\/video\/\d+/.test(window.location.pathname)) {
      return window.location.href;
    }
    const link = scope?.querySelector("a[href*='/video/']");
    if (link?.getAttribute("href")) {
      return C.toAbsoluteURL(link.getAttribute("href"));
    }
    return window.location.href;
  }

  function updateTikTok(keep) {
    const videos = Array.from(document.querySelectorAll("video")).filter((v) =>
      C.isElementVisible(v, 160, 180)
    );
    for (const video of videos) {
      const container =
        video.closest("[data-e2e='recommend-list-item-container']") ||
        video.closest("[class*='DivItemContainer']") ||
        video.closest("[class*='DivVideoCardContainer']") ||
        video.parentElement?.parentElement?.parentElement;
      if (!container) continue;

      const likeIcon = container.querySelector(
        "[data-e2e='like-icon'], [data-e2e='browse-like-icon'], span[data-e2e*='like']"
      );
      const likeBtn = likeIcon?.closest("button") || container.querySelector("button[aria-label*='like' i]");
      const actionBar =
        likeBtn?.parentElement ||
        container.querySelector("[class*='DivActionItemContainer'], [class*='ActionBar']");
      if (!actionBar || !C.isElementVisible(actionBar, 30, 60)) continue;

      const existing = actionBar.querySelector(`[${MARKER_ATTR}="tiktok"]`);
      if (existing) {
        keep.add(existing);
        continue;
      }

      const dark = C.isDarkSurface(actionBar);
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "izz-tt-btn";
      btn.setAttribute(MARKER_ATTR, "tiktok");
      btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
      btn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets)";

      const circle = document.createElement("span");
      circle.className = "izz-tt-circle";
      circle.appendChild(C.createIcon("download-arrow", { size: 21, strokeWidth: 2.1 }));

      const countEl = document.createElement("strong");
      countEl.className = "izz-tt-label";
      countEl.textContent = "Connect";

      btn.appendChild(circle);
      btn.appendChild(countEl);

      const controller = {
        idleLabel: "Connect",
        isAlive: () => btn.isConnected,
        setState(kind, text) {
          btn.setAttribute("data-izz-state", kind);
          countEl.textContent = text || "Connect";
          while (circle.firstChild) circle.removeChild(circle.firstChild);
          circle.appendChild(
            C.createIcon(kind === "success" ? "check" : "download-arrow", {
              size: 21,
              strokeWidth: kind === "success" ? 2.5 : 2.1
            })
          );
        }
      };

      C.bindInteractiveHandlers({
        primaryEl: btn,
        siteKey: "tiktok",
        videoElResolver: () => video,
        urlResolver: () => resolveTikTokURL(container),
        controller
      });

      actionBar.insertBefore(btn, actionBar.firstChild);
      keep.add(btn);
    }
    return keep.size > 0;
  }

  /* ==================== THREADS ==================== */
  function resolveThreadsURL(scope) {
    if (/\/post\//.test(window.location.pathname)) {
      return window.location.href;
    }
    const link = scope?.querySelector("a[href*='/post/']");
    if (link?.getAttribute("href")) {
      return C.toAbsoluteURL(link.getAttribute("href"));
    }
    return window.location.href;
  }

  function updateThreads(keep) {
    const videos = Array.from(document.querySelectorAll("video")).filter((v) =>
      C.isElementVisible(v, 150, 120)
    );
    for (const video of videos) {
      let scope = video.parentElement;
      for (let i = 0; i < 8 && scope; i++) {
        if (scope.querySelector("a[href*='/post/']")) break;
        scope = scope.parentElement;
      }
      scope = scope || video.closest("[role='region'], article") || video.parentElement?.parentElement;
      if (!scope) continue;

      const vRect = video.getBoundingClientRect();
      const rowBtns = [];
      for (const el of scope.querySelectorAll("button, [role='button']")) {
        if (el.closest(`[${MARKER_ATTR}]`)) continue;
        const label = (
          (el.getAttribute("aria-label") || "") +
          " " +
          (el.querySelector("svg")?.getAttribute("aria-label") || "")
        ).toLowerCase();
        if (!/(like|unlike|comment|reply|repost|share)/.test(label)) continue;
        const r = el.getBoundingClientRect();
        if (r.top >= vRect.bottom - 16 && r.top <= vRect.bottom + 140) {
          rowBtns.push({ el, rect: r });
        }
      }
      if (rowBtns.length < 2) continue;

      let bar = rowBtns[0].el.parentElement;
      for (let d = 0; d < 4 && bar; d++) {
        if (bar.contains(rowBtns[1].el) && bar.getBoundingClientRect().height <= 64) break;
        bar = bar.parentElement;
      }
      if (!bar) continue;

      const existing = bar.querySelector(`[${MARKER_ATTR}="threads"]`);
      if (existing) {
        keep.add(existing);
        continue;
      }

      const dark = C.isDarkSurface(bar);
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "izz-threads-btn";
      btn.setAttribute(MARKER_ATTR, "threads");
      btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
      btn.title = "Connect Video to IZZ Menu Bar (Right-click for presets)";

      const icon = C.createIcon("hairline-connect", { size: 19, strokeWidth: 1.85 });
      const status = document.createElement("span");
      status.className = "izz-threads-status";
      btn.appendChild(icon);
      btn.appendChild(status);

      const controller = {
        idleLabel: "",
        isAlive: () => btn.isConnected,
        setState(kind, text) {
          btn.setAttribute("data-izz-state", kind);
          status.textContent =
            kind === "active" || kind === "sending" ? text : kind === "success" ? "✓" : "";
        }
      };

      C.bindInteractiveHandlers({
        primaryEl: btn,
        siteKey: "threads",
        videoElResolver: () => video,
        urlResolver: () => resolveThreadsURL(scope),
        controller
      });

      bar.appendChild(btn);
      keep.add(btn);
    }
    return keep.size > 0;
  }

  /* ==================== REDDIT ==================== */
  function resolveRedditURL(post) {
    const perma = post?.getAttribute("permalink") || post?.getAttribute("content-href");
    if (perma) return C.toAbsoluteURL(perma);
    const link = post?.querySelector("a[href*='/comments/']");
    if (link?.getAttribute("href")) return C.toAbsoluteURL(link.getAttribute("href"));
    return window.location.href;
  }

  function updateReddit(keep) {
    const posts = Array.from(document.querySelectorAll("shreddit-post, [data-testid='post-container']"));
    for (const post of posts) {
      const video =
        post.querySelector("video") ||
        post.querySelector("shreddit-player")?.shadowRoot?.querySelector("video");
      const hasPlayer = video || post.querySelector("shreddit-player, shreddit-embed, [data-testid='video-player']");
      if (!hasPlayer) continue;

      let bar = post.querySelector("[data-testid='action-row'], [data-testid='post-bottom-bar']");
      let insideShadow = false;
      if (!bar && post.shadowRoot) {
        bar =
          post.shadowRoot.querySelector("[data-testid='action-row']") ||
          post.shadowRoot.querySelector(".shreddit-post-action-bar") ||
          post.shadowRoot.querySelector("div.flex.flex-row.items-center.flex-nowrap");
        insideShadow = Boolean(bar);
      }
      if (!bar) continue;

      if (insideShadow && !post.shadowRoot.getElementById("izz-reddit-shadow-style")) {
        const st = document.createElement("style");
        st.id = "izz-reddit-shadow-style";
        st.textContent = `
          .izz-reddit-btn {
            all: unset; box-sizing: border-box; cursor: pointer;
            display: inline-flex; align-items: center; gap: 6px;
            height: 32px; padding: 0 12px; border-radius: 999px;
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
            font-size: 12px; font-weight: 600;
            background: rgba(128, 128, 128, 0.14); color: inherit;
            transition: background-color 0.14s ease, color 0.14s ease;
          }
          .izz-reddit-btn:hover { background: rgba(253, 70, 7, 0.22); color: #FD4607; }
          .izz-reddit-btn[data-izz-state="success"] { color: #34D399; }
          .izz-reddit-btn[data-izz-state="active"] { color: #FD4607; }
        `;
        post.shadowRoot.appendChild(st);
      }

      const existing = bar.querySelector(`[${MARKER_ATTR}="reddit"]`);
      if (existing) {
        keep.add(existing);
        continue;
      }

      const dark = C.isDarkSurface(post);
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "izz-reddit-btn";
      btn.setAttribute(MARKER_ATTR, "reddit");
      btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
      btn.title = "Connect Video to IZZ Menu Bar (Right-click for quality presets)";

      const icon = C.createIcon("download-arrow", { size: 16, strokeWidth: 2 });
      const label = document.createElement("span");
      label.textContent = "Connect";
      btn.appendChild(icon);
      btn.appendChild(label);

      const controller = {
        idleLabel: "Connect",
        isAlive: () => btn.isConnected,
        setState(kind, text) {
          btn.setAttribute("data-izz-state", kind);
          label.textContent = text || "Connect";
        }
      };

      C.bindInteractiveHandlers({
        primaryEl: btn,
        siteKey: "reddit",
        videoElResolver: () => video || null,
        urlResolver: () => resolveRedditURL(post),
        controller
      });

      bar.appendChild(btn);
      keep.add(btn);
    }
    return keep.size > 0;
  }

  /* ==================== LINKEDIN ==================== */
  function updateLinkedIn(keep) {
    const videos = Array.from(document.querySelectorAll("video")).filter((v) =>
      C.isElementVisible(v, 180, 120)
    );
    for (const video of videos) {
      const post =
        video.closest(".feed-shared-update-v2") ||
        video.closest("[data-urn]") ||
        video.closest("[role='article']");
      if (!post) continue;

      const bar = post.querySelector(
        ".feed-shared-social-action-bar, .social-details-social-actions"
      );
      if (!bar || !C.isElementVisible(bar, 120, 24)) continue;

      const existing = bar.querySelector(`[${MARKER_ATTR}="linkedin"]`);
      if (existing) {
        keep.add(existing);
        continue;
      }

      const dark = C.isDarkSurface(bar);
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "izz-li-btn";
      btn.setAttribute(MARKER_ATTR, "linkedin");
      btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
      btn.title = "Connect Video to IZZ Menu Bar";

      btn.appendChild(C.createIcon("download-arrow", { size: 17, strokeWidth: 2 }));
      const label = document.createElement("span");
      label.textContent = "Connect";
      btn.appendChild(label);

      const urn = post.getAttribute("data-urn");
      const postURL = () => {
        const permalink = post.querySelector("a[href*='/feed/update/'], a[href*='/posts/']");
        if (permalink?.getAttribute("href")) return C.toAbsoluteURL(permalink.getAttribute("href"));
        if (urn) return `https://www.linkedin.com/feed/update/${urn}/`;
        return window.location.href;
      };

      const controller = {
        idleLabel: "Connect",
        isAlive: () => btn.isConnected,
        setState(kind, text) {
          btn.setAttribute("data-izz-state", kind);
          label.textContent = text || "Connect";
        }
      };

      C.bindInteractiveHandlers({
        primaryEl: btn,
        siteKey: "linkedin",
        videoElResolver: () => video,
        urlResolver: postURL,
        controller
      });

      bar.appendChild(btn);
      keep.add(btn);
    }
    return keep.size > 0;
  }

  /* ==================== VIMEO & TWITCH ==================== */
  function updateVimeoOrTwitch(siteKey, keep) {
    const selector =
      siteKey === "vimeo"
        ? ".clip_info-actions, [data-testid='action-bar'], .iris_social-actions"
        : "[data-target='channel-header-right'], .channel-info-content [data-a-target='share-button']";

    const target = document.querySelector(selector);
    if (!target || !C.isElementVisible(target, 24, 20)) return false;

    const mountContainer = siteKey === "twitch" && target.matches("button, [data-a-target]")
      ? target.parentElement
      : target;
    if (!mountContainer) return false;

    const marker = siteKey;
    const existing = mountContainer.querySelector(`[${MARKER_ATTR}="${marker}"]`);
    if (existing) {
      keep.add(existing);
      return true;
    }

    const dark = C.isDarkSurface(mountContainer);
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "izz-pill-btn";
    btn.setAttribute(MARKER_ATTR, marker);
    btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
    btn.title = "Connect Video to IZZ Menu Bar";

    btn.appendChild(C.createIcon("download-arrow", { size: 16, strokeWidth: 2 }));
    const label = document.createElement("span");
    label.textContent = "Connect";
    btn.appendChild(label);

    const controller = {
      idleLabel: "Connect",
      isAlive: () => btn.isConnected,
      setState(kind, text) {
        btn.setAttribute("data-izz-state", kind);
        label.textContent = text || "Connect";
      }
    };

    C.bindInteractiveHandlers({
      primaryEl: btn,
      siteKey,
      videoElResolver: () => document.querySelector("video"),
      urlResolver: () => window.location.href,
      controller
    });

    mountContainer.appendChild(btn);
    keep.add(btn);
    return true;
  }

  function updateForSite(siteKey, cfg) {
    if (cfg.mode === "hidden" || cfg.mode === "edge") {
      cleanupSocial(new Set(), siteKey);
      return false;
    }

    const keep = new Set();
    let handled = false;
    if (siteKey === "x") handled = updateX(keep);
    else if (siteKey === "tiktok") handled = updateTikTok(keep);
    else if (siteKey === "threads") handled = updateThreads(keep);
    else if (siteKey === "reddit") handled = updateReddit(keep);
    else if (siteKey === "linkedin") handled = updateLinkedIn(keep);
    else if (siteKey === "vimeo" || siteKey === "twitch") handled = updateVimeoOrTwitch(siteKey, keep);

    cleanupSocial(keep, siteKey);
    return handled;
  }

  window.__IZZVideoAdapters = window.__IZZVideoAdapters || {};
  for (const key of ["x", "tiktok", "threads", "reddit", "linkedin", "vimeo", "twitch"]) {
    window.__IZZVideoAdapters[key] = {
      update: (cfg) => updateForSite(key, cfg),
      cleanup: () => cleanupSocial(new Set(), key)
    };
  }
})();