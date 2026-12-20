const BRIDGE_BASE_URL = "http://127.0.0.1:47921";
const MAX_STREAMS_PER_TAB = 24;
const MAX_COOKIES_TO_SYNC = 120;

const DEFAULT_SETTINGS = {
  defaultPreset: "bestMP4",
  autoStart: true,
  syncCookies: true,
  showFloatingButton: true,
  siteOverrides: {}
};

const PRESET_MENU_ITEMS = [
  { preset: "bestMP4", title: "Best MP4 (H.264 Ready)" },
  { preset: "hd1080", title: "1080p Full HD" },
  { preset: "maxQuality", title: "4K / Max Ultra HD" },
  { preset: "proResMOV", title: "Apple ProRes 422 (.mov)" },
  { preset: "audioWAV", title: "Audio WAV (Lossless)" },
  { preset: "audioFLAC", title: "Audio FLAC (Lossless)" },
  { preset: "audioMP3", title: "Audio MP3 (320k V0)" },
  { preset: "audioM4A", title: "Audio M4A (AAC)" }
];

const SECOND_LEVEL_TLDS = new Set([
  "co.uk", "org.uk", "ac.uk", "gov.uk",
  "com.au", "net.au", "org.au",
  "co.jp", "ne.jp", "or.jp",
  "com.bd", "co.in", "com.br", "com.mx", "co.kr"
]);

const tabStreams = new Map();
const tabPageInfo = new Map();

async function getSettings() {
  const stored = await chrome.storage.local.get(DEFAULT_SETTINGS);
  return { ...DEFAULT_SETTINGS, ...stored };
}

function detectBrowserName() {
  const ua = navigator.userAgent || "";
  if (ua.includes("Edg/")) return "Microsoft Edge";
  if (ua.includes("OPR/") || ua.includes("Opera")) return "Opera";
  if (navigator.brave || ua.includes("Brave")) return "Brave";
  return "Chrome Extension";
}

function extractRegistrableDomain(hostname) {
  const parts = hostname.toLowerCase().split(".").filter(Boolean);
  if (parts.length <= 2) return parts.join(".");
  const lastTwo = parts.slice(-2).join(".");
  if (SECOND_LEVEL_TLDS.has(lastTwo) && parts.length >= 3) {
    return parts.slice(-3).join(".");
  }
  return lastTwo;
}

function cookieDomainsForURL(targetURL, extraURL = null) {
  const domains = new Set();

  for (const rawURL of [targetURL, extraURL]) {
    if (!rawURL) continue;
    try {
      const host = new URL(rawURL).hostname.toLowerCase();
      if (!host || host === "127.0.0.1" || host === "localhost") continue;

      domains.add(host);
      const base = extractRegistrableDomain(host);
      if (base) domains.add(base);

      if (host.includes("instagram.com")) domains.add("facebook.com");
      if (host.includes("facebook.com") || host.includes("fb.watch")) {
        domains.add("facebook.com");
        domains.add("fbcdn.net");
      }
      if (host.includes("youtube.com") || host.includes("youtu.be")) {
        domains.add("youtube.com");
        domains.add("google.com");
      }
      if (host === "x.com" || host.endsWith(".x.com") || host.includes("twitter.com")) {
        domains.add("x.com");
        domains.add("twitter.com");
      }
    } catch {
      // Ignore invalid URL
    }
  }

  return Array.from(domains);
}

async function collectRelevantCookies(targetURL, refererURL = null) {
  if (!chrome.cookies?.getAll) return [];
  const domains = cookieDomainsForURL(targetURL, refererURL);
  const seen = new Set();
  const collected = [];

  for (const domain of domains) {
    if (collected.length >= MAX_COOKIES_TO_SYNC) break;
    try {
      const items = await chrome.cookies.getAll({ domain });
      for (const c of items) {
        if (!c.name || !c.domain) continue;
        const key = `${c.domain}|${c.path || "/"}|${c.name}`;
        if (seen.has(key)) continue;
        seen.add(key);
        collected.push({
          domain: c.domain,
          path: c.path || "/",
          secure: Boolean(c.secure),
          expirationDate: typeof c.expirationDate === "number" ? c.expirationDate : null,
          name: c.name,
          value: c.value || "",
          httpOnly: Boolean(c.httpOnly)
        });
        if (collected.length >= MAX_COOKIES_TO_SYNC) break;
      }
    } catch {
      // Ignore unreachable domains
    }
  }

  return collected;
}

function getHeaderValue(headers, name) {
  if (!Array.isArray(headers)) return "";
  const lower = name.toLowerCase();
  const found = headers.find((h) => h.name?.toLowerCase() === lower);
  return found?.value || "";
}

function isNoiseChunkOrTracker(urlString) {
  const lower = urlString.toLowerCase();
  if (lower.startsWith("http://127.0.0.1") || lower.startsWith("http://localhost")) return true;
  if (lower.includes("googlevideo.com/videoplayback") && lower.includes("range=")) return true;
  if (lower.includes("bytestart=") || lower.includes("byteend=")) return true;
  if (lower.includes("doubleclick.net") || lower.includes("googlesyndication.com") || lower.includes("google-analytics.com")) return true;

  try {
    const pathname = new URL(urlString).pathname.toLowerCase();
    if (pathname.endsWith(".ts") || pathname.endsWith(".m4s") || pathname.endsWith(".cmfv") || pathname.endsWith(".cmfa")) {
      return true;
    }
    if (pathname.endsWith(".vtt") || pathname.endsWith(".srt") || pathname.endsWith(".jpg") || pathname.endsWith(".png") || pathname.endsWith(".webp")) {
      return true;
    }
  } catch {
    return true;
  }

  return false;
}

function classifyMediaStream(details) {
  const urlString = details.url;
  if (!urlString || (!urlString.startsWith("http://") && !urlString.startsWith("https://"))) {
    return null;
  }
  if (isNoiseChunkOrTracker(urlString)) {
    return null;
  }

  const contentType = getHeaderValue(details.responseHeaders, "content-type").toLowerCase().split(";")[0].trim();
  const lenHeader = getHeaderValue(details.responseHeaders, "content-length");
  const sizeBytes = lenHeader ? Number.parseInt(lenHeader, 10) : null;

  let pathname = "";
  let filename = "stream";
  try {
    const parsed = new URL(urlString);
    pathname = parsed.pathname.toLowerCase();
    const tail = parsed.pathname.split("/").filter(Boolean).pop();
    if (tail) filename = decodeURIComponent(tail).slice(0, 64);
  } catch {
    return null;
  }

  let kind = null;
  let priority = 0;

  if (pathname.endsWith(".m3u8") || contentType === "application/vnd.apple.mpegurl" || contentType === "application/x-mpegurl" || contentType === "audio/mpegurl") {
    kind = "HLS";
    priority = pathname.includes("master") || pathname.includes("playlist") ? 100 : 90;
  } else if (pathname.endsWith(".mpd") || contentType === "application/dash+xml") {
    kind = "DASH";
    priority = 85;
  } else if (contentType.startsWith("video/") || /\.(mp4|m4v|mov|webm|mkv)$/i.test(pathname)) {
    if (Number.isFinite(sizeBytes) && sizeBytes > 0 && sizeBytes < 50000) {
      return null;
    }
    kind = pathname.endsWith(".webm") || contentType === "video/webm"
      ? "WebM"
      : (pathname.endsWith(".mov") || contentType === "video/quicktime" ? "MOV" : "MP4");
    priority = 80;
  } else if (contentType.startsWith("audio/") || /\.(mp3|m4a|wav|aac|flac|ogg)$/i.test(pathname)) {
    if (Number.isFinite(sizeBytes) && sizeBytes > 0 && sizeBytes < 40000) {
      return null;
    }
    kind = "Audio";
    priority = 60;
  }

  if (!kind) return null;

  return {
    url: urlString,
    kind,
    priority,
    contentType: contentType || null,
    sizeBytes: Number.isFinite(sizeBytes) && sizeBytes > 0 ? sizeBytes : null,
    filenameHint: filename,
    detectedAt: Date.now()
  };
}

async function persistTabStreamsToSession(tabId, list) {
  if (!chrome.storage?.session) return;
  try {
    await chrome.storage.session.set({ [`streams_${tabId}`]: list });
  } catch {
    // Ignore session storage errors
  }
}

async function getStreamsForTab(tabId) {
  if (typeof tabId !== "number" || tabId < 0) return [];
  const cached = tabStreams.get(tabId);
  if (cached) return cached;

  if (chrome.storage?.session) {
    try {
      const data = await chrome.storage.session.get(`streams_${tabId}`);
      const restored = data?.[`streams_${tabId}`];
      if (Array.isArray(restored)) {
        tabStreams.set(tabId, restored);
        return restored;
      }
    } catch {
      // Ignore
    }
  }
  return [];
}

function updateActionBadge(tabId, count) {
  if (typeof tabId !== "number" || tabId < 0) return;
  const text = count > 0 ? String(Math.min(count, 99)) : "";
  chrome.action.setBadgeText({ tabId, text }).catch(() => {});
  if (count > 0) {
    chrome.action.setBadgeBackgroundColor({ tabId, color: "#FD4607" }).catch(() => {});
  }
}

async function recordDetectedStream(tabId, entry) {
  if (typeof tabId !== "number" || tabId < 0) return;
  const current = await getStreamsForTab(tabId);
  const filtered = current.filter((item) => item.url !== entry.url);
  filtered.unshift(entry);
  filtered.sort((a, b) => (b.priority || 0) - (a.priority || 0) || (b.sizeBytes || 0) - (a.sizeBytes || 0) || b.detectedAt - a.detectedAt);
  const trimmed = filtered.slice(0, MAX_STREAMS_PER_TAB);
  tabStreams.set(tabId, trimmed);
  updateActionBadge(tabId, trimmed.length);
  await persistTabStreamsToSession(tabId, trimmed);
}

chrome.webRequest.onHeadersReceived.addListener(
  (details) => {
    if (details.tabId < 0) return;
    if (details.statusCode && details.statusCode >= 400) return;
    const classified = classifyMediaStream(details);
    if (!classified) return;
    recordDetectedStream(details.tabId, classified);
  },
  { urls: ["http://*/*", "https://*/*"] },
  ["responseHeaders"]
);

chrome.tabs.onUpdated.addListener((tabId, changeInfo, tab) => {
  if (changeInfo.url) {
    const prev = tabPageInfo.get(tabId)?.url;
    if (prev && prev !== changeInfo.url) {
      tabStreams.delete(tabId);
      updateActionBadge(tabId, 0);
      chrome.storage?.session?.remove(`streams_${tabId}`).catch(() => {});
    }
    tabPageInfo.set(tabId, { url: changeInfo.url, title: tab.title || "" });
  } else if (tab?.url) {
    tabPageInfo.set(tabId, { url: tab.url, title: tab.title || "" });
  }
});

chrome.tabs.onRemoved.addListener((tabId) => {
  tabStreams.delete(tabId);
  tabPageInfo.delete(tabId);
  chrome.storage?.session?.remove(`streams_${tabId}`).catch(() => {});
});

function buildDeepLinkURL({ url, preset, autoStart, source, referer, pageTitle }) {
  const params = new URLSearchParams();
  params.set("url", url);
  if (preset) params.set("preset", preset);
  params.set("autostart", autoStart ? "1" : "0");
  if (source) params.set("source", source);
  if (referer && referer !== url) params.set("referer", referer);
  if (pageTitle) params.set("title", pageTitle);
  return `izzvideo://grab?${params.toString()}`;
}

async function checkBridgeHealth() {
  try {
    const response = await fetch(`${BRIDGE_BASE_URL}/health`, {
      method: "GET",
      signal: AbortSignal.timeout(1200)
    });
    if (!response.ok) {
      return { online: false, error: `HTTP ${response.status}` };
    }
    const data = await response.json();
    return { online: Boolean(data.ok), ...data };
  } catch (err) {
    return { online: false, error: err?.message || "Bridge unreachable" };
  }
}

async function grabMedia({
  url,
  preset,
  autoStart,
  source,
  referer,
  userAgent,
  pageTitle,
  fallbackStreams,
  tabId
}) {
  const settings = await getSettings();
  const resolvedPreset = preset || settings.defaultPreset;
  const resolvedAutoStart = typeof autoStart === "boolean" ? autoStart : settings.autoStart;
  const browserName = detectBrowserName();

  let streamURLs = Array.isArray(fallbackStreams) ? [...fallbackStreams] : [];
  if (typeof tabId === "number" && tabId >= 0) {
    const sniffed = await getStreamsForTab(tabId);
    for (const s of sniffed) {
      if (s?.url && !streamURLs.includes(s.url)) {
        streamURLs.push(s.url);
      }
    }
  }
  streamURLs = streamURLs.filter((u) => typeof u === "string" && u !== url).slice(0, 8);

  let cookies = [];
  if (settings.syncCookies) {
    cookies = await collectRelevantCookies(url, referer || null);
  }

  try {
    const response = await fetch(`${BRIDGE_BASE_URL}/grab`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        url,
        preset: resolvedPreset,
        autoStart: resolvedAutoStart,
        source: source || "browser-extension",
        browserName,
        cookies,
        referer: referer || url,
        userAgent: userAgent || navigator.userAgent,
        pageTitle: pageTitle || null,
        fallbackStreams: streamURLs
      }),
      signal: AbortSignal.timeout(2500)
    });

    const data = await response.json().catch(() => ({}));
    if (!response.ok || !data.ok) {
      return {
        ok: false,
        message: data.error || data.message || `IZZ Video returned HTTP ${response.status}`
      };
    }

    return {
      ok: true,
      viaBridge: true,
      ...data
    };
  } catch {
    const deepLink = buildDeepLinkURL({
      url,
      preset: resolvedPreset,
      autoStart: resolvedAutoStart,
      source: source || "extension-deeplink",
      referer,
      pageTitle
    });
    await chrome.tabs.create({ url: deepLink, active: true });
    return {
      ok: true,
      viaBridge: false,
      launchedViaDeepLink: true,
      url,
      preset: resolvedPreset,
      cookiesSynced: 0,
      message: "Launching IZZ Video via izzvideo://…"
    };
  }
}

function registerContextMenus() {
  chrome.contextMenus.removeAll(() => {
    chrome.contextMenus.create({
      id: "izzvideo-root",
      title: "Connect Video with IZZ Video",
      contexts: ["page", "video", "audio"],
      documentUrlPatterns: ["http://*/*", "https://*/*"]
    });

    chrome.contextMenus.create({
      id: "izzvideo-root-link",
      title: "Connect Link with IZZ Video",
      contexts: ["link"],
      targetUrlPatterns: ["http://*/*", "https://*/*"]
    });

    for (const parentId of ["izzvideo-root", "izzvideo-root-link"]) {
      for (const item of PRESET_MENU_ITEMS) {
        chrome.contextMenus.create({
          id: `${parentId}::${item.preset}`,
          parentId,
          title: item.title,
          contexts: parentId === "izzvideo-root-link" ? ["link"] : ["page", "video", "audio"]
        });
      }
    }
  });
}

chrome.runtime.onInstalled.addListener(() => {
  registerContextMenus();
});

chrome.runtime.onStartup.addListener(() => {
  registerContextMenus();
});

chrome.contextMenus.onClicked.addListener(async (info, tab) => {
  const parts = String(info.menuItemId || "").split("::");
  const preset = parts.length === 2 ? parts[1] : undefined;
  const targetUrl = info.linkUrl || (info.srcUrl && !info.srcUrl.startsWith("blob:") ? info.srcUrl : null) || info.pageUrl || tab?.url;
  if (!targetUrl) return;

  await grabMedia({
    url: targetUrl,
    preset,
    source: "context-menu",
    referer: info.pageUrl || tab?.url || targetUrl,
    pageTitle: tab?.title || null,
    tabId: tab?.id
  });
});

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (!message || typeof message !== "object") {
    return false;
  }

  if (message.type === "CHECK_HEALTH") {
    checkBridgeHealth().then(sendResponse);
    return true;
  }

  if (message.type === "GET_TAB_STREAMS") {
    const targetTabId = typeof message.tabId === "number" ? message.tabId : sender?.tab?.id;
    getStreamsForTab(targetTabId).then((streams) => sendResponse({ streams }));
    return true;
  }

  if (message.type === "GRAB_MEDIA") {
    const targetTabId = typeof message.tabId === "number" ? message.tabId : sender?.tab?.id;
    grabMedia({
      url: message.url,
      preset: message.preset,
      autoStart: message.autoStart,
      source: message.source,
      referer: message.referer,
      userAgent: message.userAgent,
      pageTitle: message.pageTitle,
      fallbackStreams: message.fallbackStreams,
      tabId: targetTabId
    }).then(sendResponse);
    return true;
  }

  if (message.type === "GET_SETTINGS") {
    getSettings().then(sendResponse);
    return true;
  }

  if (message.type === "SAVE_SETTINGS") {
    chrome.storage.local.set(message.patch || {}).then(() => getSettings()).then(sendResponse);
    return true;
  }

  return false;
});
