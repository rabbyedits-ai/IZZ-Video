(() => {
  const C = window.__IZZVideoCommon;
  if (!C) return;

  const MARKER_ATTR = "data-izzvideo-social";

  function cleanupSocial(keepSet = new Set(), targetKey = null) {
    const sel = targetKey ? `[${MARKER_ATTR}="${targetKey}"]` : `[${MARKER_ATTR}]`;
    for (const el of document.querySelectorAll(sel)) {
      if (!keepSet.has(el)) el.remove();
    }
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
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "izz-glass-pill izz-inline-pill izz-compact";
      btn.setAttribute(MARKER_ATTR, "x");
      btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
      btn.style.marginLeft = "4px";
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
        siteKey: "x",
        videoElResolver: () => tweet.querySelector("video"),
        urlResolver: () => resolveTweetURL(tweet),
        controller
      });

      actionGroup.appendChild(btn);
      keep.add(btn);
    }
    return keep.size > 0;
  }

  /* ==================== TIKTOK (VERTICAL RIGHT RAIL) ==================== */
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

  function findTikTokActionRail(video, scope) {
    const likeIcon = scope?.querySelector(
      "[data-e2e='like-icon'], [data-e2e='browse-like-icon'], span[data-e2e*='like']"
    );
    const likeBtn =
      likeIcon?.closest("button") || scope?.querySelector("button[aria-label*='like' i]");
    if (likeBtn?.parentElement && C.isElementVisible(likeBtn.parentElement, 30, 60)) {
      return { mode: "dom", rail: likeBtn.parentElement, onDark: C.isDarkSurface(likeBtn.parentElement) };
    }

    const vRect = video.getBoundingClientRect();
    const candidates = [];
    for (const b of document.querySelectorAll("button, [role='button']")) {
      if (b.closest(`[${MARKER_ATTR}]`)) continue;
      if (!C.isElementVisible(b, 24, 24)) continue;
      const r = b.getBoundingClientRect();
      if (r.left >= vRect.right - 28 && r.left <= vRect.right + 200 && r.top >= vRect.top - 40 && r.bottom <= vRect.bottom + 80) {
        candidates.push({ el: b, rect: r });
      }
    }

    if (candidates.length >= 2) {
      candidates.sort((a, b) => a.rect.top - b.rect.top);
      let railParent = candidates[0].el.parentElement;
      for (let d = 0; d < 8 && railParent; d++) {
        if (railParent.contains(candidates[1].el)) {
          const directFirst = Array.from(railParent.children).find((ch) => ch.contains(candidates[0].el));
          if (directFirst) {
            return { mode: "dom", rail: railParent, beforeChild: directFirst, onDark: C.isDarkSurface(railParent) };
          }
        }
        railParent = railParent.parentElement;
      }

      return {
        mode: "gutter",
        left: Math.round(Math.max(vRect.right + 14, candidates[0].rect.left + 8)),
        top: Math.round(Math.max(24, candidates[0].rect.top - 94)),
        onDark: C.isDarkSurface(document.body)
      };
    }

    if (vRect.height > vRect.width && window.innerWidth - vRect.right >= 52) {
      return {
        mode: "gutter",
        left: Math.round(vRect.right + 14),
        top: Math.round(Math.min(Math.max(vRect.top + vRect.height * 0.25, 72), window.innerHeight - 140)),
        onDark: C.isDarkSurface(document.body)
      };
    }
    return null;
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

      const railInfo = findTikTokActionRail(video, container);
      if (!railInfo) continue;

      if (railInfo.mode === "dom") {
        const existing = railInfo.rail.querySelector(`[${MARKER_ATTR}="tiktok"]`);
        if (existing) {
          keep.add(existing);
          continue;
        }

        const wrap = document.createElement("div");
        wrap.className = "izz-vertical-wrap";
        wrap.setAttribute(MARKER_ATTR, "tiktok");

        const pillBtn = document.createElement("button");
        pillBtn.type = "button";
        pillBtn.className = "izz-glass-pill izz-vertical-pill";
        pillBtn.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");
        pillBtn.title = "Connect TikTok to IZZ Menu Bar (Right-click for quality presets)";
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
          siteKey: "tiktok",
          videoElResolver: () => video,
          urlResolver: () => resolveTikTokURL(container),
          controller
        });

        railInfo.rail.insertBefore(wrap, railInfo.beforeChild || railInfo.rail.firstChild);
        keep.add(wrap);
      } else {
        let gutter = document.querySelector(`.izz-right-gutter-host[${MARKER_ATTR}="tiktok"]`);
        if (gutter) {
          gutter.style.left = `${railInfo.left}px`;
          gutter.style.top = `${railInfo.top}px`;
          keep.add(gutter);
        } else {
          gutter = document.createElement("div");
          gutter.className = "izz-right-gutter-host";
          gutter.setAttribute(MARKER_ATTR, "tiktok");
          gutter.style.left = `${railInfo.left}px`;
          gutter.style.top = `${railInfo.top}px`;

          const pillBtn = document.createElement("button");
          pillBtn.type = "button";
          pillBtn.className = "izz-glass-pill izz-vertical-pill";
          pillBtn.setAttribute("data-izz-theme", railInfo.onDark ? "dark" : "light");
          pillBtn.title = "Connect TikTok to IZZ Menu Bar (Right-click for quality presets)";
          pillBtn.textContent = "Connect";
          gutter.appendChild(pillBtn);

          const controller = {
            idleLabel: "Connect",
            isAlive: () => gutter.isConnected,
            setState(kind, text) {
              pillBtn.setAttribute("data-izz-state", kind);
              pillBtn.textContent = text || "Connect";
            }
          };

          C.bindInteractiveHandlers({
            primaryEl: pillBtn,
            siteKey: "tiktok",
            videoElResolver: () => video,
            urlResolver: () => resolveTikTokURL(container),
            controller
          });

          (document.fullscreenElement || document.documentElement).appendChild(gutter);
          keep.add(gutter);
        }
      }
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
      btn.className = "izz-glass-pill izz-inline-pill izz-compact";
      btn.setAttribute(MARKER_ATTR, "threads");
      btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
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
          .izz-glass-pill {
            all: unset; box-sizing: border-box; cursor: pointer;
            display: inline-flex; align-items: center; justify-content: center;
            height: 30px; padding: 0 13px; border-radius: 999px;
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
            font-size: 12.5px; font-weight: 600;
            background: rgba(255, 255, 255, 0.08);
            border: 1px solid rgba(255, 255, 255, 0.09);
            backdrop-filter: blur(18px) saturate(165%);
            -webkit-backdrop-filter: blur(18px) saturate(165%);
            box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.16);
            color: inherit;
            transition: background-color 0.14s ease, border-color 0.14s ease, color 0.14s ease;
          }
          .izz-glass-pill:hover { background: rgba(253, 70, 7, 0.20); border-color: rgba(253, 70, 7, 0.40); }
          .izz-glass-pill[data-izz-state="success"] { color: #34D399; border-color: rgba(52, 211, 153, 0.40); }
          .izz-glass-pill[data-izz-state="active"] { color: #FF875E; border-color: rgba(253, 70, 7, 0.55); }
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
      btn.className = "izz-glass-pill izz-inline-pill";
      btn.setAttribute(MARKER_ATTR, "reddit");
      btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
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
      btn.className = "izz-glass-pill izz-inline-pill";
      btn.setAttribute(MARKER_ATTR, "linkedin");
      btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
      btn.title = "Connect Video to IZZ Menu Bar";
      btn.textContent = "Connect";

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
          btn.textContent = text || "Connect";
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

    const existing = mountContainer.querySelector(`[${MARKER_ATTR}="${siteKey}"]`);
    if (existing) {
      keep.add(existing);
      return true;
    }

    const dark = C.isDarkSurface(mountContainer);
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "izz-glass-pill izz-inline-pill";
    btn.setAttribute(MARKER_ATTR, siteKey);
    btn.setAttribute("data-izz-theme", dark ? "dark" : "light");
    btn.title = "Connect Video to IZZ Menu Bar";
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