const urlInput = document.getElementById("url-input");
const tabTitleEl = document.getElementById("tab-title");
const platformPill = document.getElementById("platform-pill");
const statusDot = document.getElementById("status-dot");
const statusText = document.getElementById("status-text");
const siteCard = document.getElementById("site-card");
const siteHeading = document.getElementById("site-heading");
const siteModeBadge = document.getElementById("site-mode-badge");
const siteDesc = document.getElementById("site-desc");
const siteModesWrap = document.getElementById("site-modes");
const streamsCard = document.getElementById("streams-card");
const streamsHeading = document.getElementById("streams-heading");
const streamsList = document.getElementById("streams-list");
const progressCard = document.getElementById("active-progress-card");
const stageLabelEl = document.getElementById("active-stage-label");
const percentEl = document.getElementById("active-percent");
const progressFill = document.getElementById("active-progress-fill");
const presetButtons = Array.from(document.querySelectorAll(".preset-btn"));
const toggleAutostart = document.getElementById("toggle-autostart");
const toggleFloating = document.getElementById("toggle-floating");
const toggleCookies = document.getElementById("toggle-cookies");
const btnDownload = document.getElementById("btn-download");
const btnPreview = document.getElementById("btn-preview");
const feedbackEl = document.getElementById("feedback");

const SITE_PROFILES = {
  youtube: {
    label: "YouTube",
    hasNative: true,
    supportsPlayerBar: true,
    desc: "Watch: sits inside Like / Share pill row. Shorts: sits in vertical rail without covering video."
  },
  facebook: {
    label: "Facebook",
    hasNative: true,
    supportsPlayerBar: false,
    desc: "Reels: sits cleanly above Like on right rail. Feed / Watch: sits in Like / Comment / Share bar."
  },
  instagram: {
    label: "Instagram",
    hasNative: true,
    supportsPlayerBar: false,
    desc: "Reels: matches clean outline icon in right rail. Feed / Posts: sits beside Save / Share."
  },
  x: {
    label: "X",
    hasNative: true,
    supportsPlayerBar: false,
    desc: "Placed seamlessly inside each video tweet's action group beside Bookmark & Share."
  },
  tiktok: {
    label: "TikTok",
    hasNative: true,
    supportsPlayerBar: false,
    desc: "Placed natively at the top of TikTok's right-side circular action stack."
  },
  threads: {
    label: "Threads",
    hasNative: true,
    supportsPlayerBar: false,
    desc: "Placed cleanly inside Threads post action bar beside Share."
  },
  reddit: {
    label: "Reddit",
    hasNative: true,
    supportsPlayerBar: false,
    desc: "Placed inline in video post action bar beside Comments & Share."
  },
  linkedin: {
    label: "LinkedIn",
    hasNative: true,
    supportsPlayerBar: false,
    desc: "Placed inline in post social bar beside Like, Comment & Send."
  },
  vimeo: {
    label: "Vimeo",
    hasNative: true,
    supportsPlayerBar: false,
    desc: "Placed natively in Vimeo's below-player action bar."
  },
  twitch: {
    label: "Twitch",
    hasNative: true,
    supportsPlayerBar: false,
    desc: "Placed cleanly beside Channel Share / Clip bar below video."
  },
  generic: {
    label: "Website",
    hasNative: false,
    supportsPlayerBar: false,
    desc: "Docks cleanly above top-right video edge to avoid blocking video content."
  }
};

let selectedPreset = "bestMP4";
let currentTab = null;
let sniffedStreams = [];
let siteOverrides = {};

function siteKeyForURL(url) {
  const lower = (url || "").toLowerCase();
  if (lower.includes("youtube.com") || lower.includes("youtu.be")) return "youtube";
  if (lower.includes("facebook.com") || lower.includes("fb.watch")) return "facebook";
  if (lower.includes("instagram.com")) return "instagram";
  if (lower.includes("://x.com") || lower.includes(".x.com") || lower.includes("twitter.com")) return "x";
  if (lower.includes("tiktok.com")) return "tiktok";
  if (lower.includes("threads.net") || lower.includes("threads.com")) return "threads";
  if (lower.includes("reddit.com")) return "reddit";
  if (lower.includes("linkedin.com")) return "linkedin";
  if (lower.includes("vimeo.com")) return "vimeo";
  if (lower.includes("twitch.tv")) return "twitch";
  return "generic";
}

function detectPlatform(url) {
  const lower = (url || "").toLowerCase();
  if (lower.includes(".m3u8")) return "HLS Stream";
  if (lower.includes(".mpd")) return "DASH Stream";
  if (/\.(mp4|webm|mov|m4v)(\?|$)/.test(lower)) return "Direct Video";
  const key = siteKeyForURL(url);
  if (key !== "generic") return SITE_PROFILES[key].label;
  try {
    return new URL(url).hostname.replace(/^www\./, "");
  } catch {
    return "Website";
  }
}

function formatSize(bytes) {
  if (!bytes || bytes <= 0) return "";
  const mb = bytes / (1024 * 1024);
  if (mb >= 1) return ` • ${mb.toFixed(1)} MB`;
  return ` • ${Math.round(bytes / 1024)} KB`;
}

function updateSelectedPresetUI(preset) {
  selectedPreset = preset;
  for (const btn of presetButtons) {
    btn.classList.toggle("selected", btn.dataset.preset === preset);
  }
}

function showFeedback(text, isError = false) {
  feedbackEl.textContent = text;
  feedbackEl.classList.toggle("error", isError);
  feedbackEl.hidden = false;
}

function renderSiteCustomization() {
  const activeUrl = urlInput.value.trim() || currentTab?.url || "";
  const siteKey = siteKeyForURL(activeUrl);
  const profile = SITE_PROFILES[siteKey] || SITE_PROFILES.generic;
  const override = siteOverrides[siteKey] || {};
  const defaultMode = profile.hasNative ? "native" : "edge";
  const currentMode = override.mode || defaultMode;

  siteHeading.textContent = `SITE: ${profile.label.toUpperCase()}`;
  siteDesc.textContent = profile.desc;

  const badgeMap = {
    native: "NATIVE BAR",
    playerBar: "PLAYER BAR",
    edge: "EDGE DOCK",
    hidden: "HIDDEN"
  };
  siteModeBadge.textContent = badgeMap[currentMode] || "NATIVE BAR";

  while (siteModesWrap.firstChild) siteModesWrap.removeChild(siteModesWrap.firstChild);

  const options = profile.hasNative
    ? [
        { id: "native", label: "Native UI" },
        ...(profile.supportsPlayerBar ? [{ id: "playerBar", label: "Player Bar" }] : []),
        { id: "edge", label: "Edge Dock" },
        { id: "hidden", label: "Off", danger: true }
      ]
    : [
        { id: "edge", label: "Edge Dock" },
        { id: "hidden", label: "Off on Web", danger: true }
      ];

  for (const opt of options) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className =
      "site-mode-btn" +
      (currentMode === opt.id ? " selected" : "") +
      (opt.danger ? " danger" : "");
    btn.textContent = opt.label;
    btn.addEventListener("click", async () => {
      siteOverrides = {
        ...siteOverrides,
        [siteKey]: { ...(siteOverrides[siteKey] || {}), mode: opt.id }
      };
      await saveSettingPatch({ siteOverrides });
      renderSiteCustomization();
    });
    siteModesWrap.appendChild(btn);
  }
}

function renderStreamsList() {
  if (!sniffedStreams.length) {
    streamsCard.hidden = true;
    while (streamsList.firstChild) streamsList.removeChild(streamsList.firstChild);
    return;
  }

  streamsCard.hidden = false;
  streamsHeading.textContent = `SNIFFED MEDIA STREAMS (${sniffedStreams.length})`;
  while (streamsList.firstChild) streamsList.removeChild(streamsList.firstChild);

  const currentVal = urlInput.value.trim();

  if (currentTab?.url) {
    const autoBtn = document.createElement("button");
    autoBtn.className = "stream-chip" + (currentVal === currentTab.url ? " selected" : "");
    const nSpan = document.createElement("span");
    nSpan.className = "stream-chip-name";
    nSpan.textContent = "Auto: Page URL + Stream Fallback";
    const kSpan = document.createElement("span");
    kSpan.className = "stream-chip-kind";
    kSpan.textContent = "AUTO";
    autoBtn.appendChild(nSpan);
    autoBtn.appendChild(kSpan);
    autoBtn.addEventListener("click", () => {
      urlInput.value = currentTab.url;
      platformPill.textContent = detectPlatform(currentTab.url);
      renderSiteCustomization();
      renderStreamsList();
    });
    streamsList.appendChild(autoBtn);
  }

  for (const s of sniffedStreams.slice(0, 8)) {
    const chip = document.createElement("button");
    chip.className = "stream-chip" + (currentVal === s.url ? " selected" : "");
    chip.title = s.url;

    const nameSpan = document.createElement("span");
    nameSpan.className = "stream-chip-name";
    nameSpan.textContent = `${s.filenameHint || s.url}${formatSize(s.sizeBytes)}`;

    const kindSpan = document.createElement("span");
    kindSpan.className = "stream-chip-kind";
    kindSpan.textContent = s.kind || "MEDIA";

    chip.appendChild(nameSpan);
    chip.appendChild(kindSpan);
    chip.addEventListener("click", () => {
      urlInput.value = s.url;
      platformPill.textContent = detectPlatform(s.url);
      renderStreamsList();
    });
    streamsList.appendChild(chip);
  }
}

async function refreshHealth() {
  const health = await chrome.runtime.sendMessage({ type: "CHECK_HEALTH" });
  if (health?.online) {
    statusDot.classList.add("online");
    statusText.textContent = health.queueCount > 0 ? `Connected • Q:${health.queueCount}` : "App Connected";

    if (health.stage === "downloading") {
      progressCard.hidden = false;
      const pct = Math.max(0, Math.min(100, Math.round(health.percent || 0)));
      const speed = health.speedText ? ` • ${health.speedText}` : "";
      stageLabelEl.textContent = `IZZ VIDEO MENU BAR${speed}`;
      percentEl.textContent = `${pct}%`;
      progressFill.style.width = `${pct}%`;
    } else {
      progressCard.hidden = true;
    }
  } else {
    statusDot.classList.remove("online");
    statusText.textContent = "App Closed (Auto-Launch)";
    progressCard.hidden = true;
  }
}

async function saveSettingPatch(patch) {
  return chrome.runtime.sendMessage({ type: "SAVE_SETTINGS", patch });
}

async function init() {
  const [settings, tabs] = await Promise.all([
    chrome.runtime.sendMessage({ type: "GET_SETTINGS" }),
    chrome.tabs.query({ active: true, currentWindow: true })
  ]);

  if (settings) {
    siteOverrides = settings.siteOverrides || {};
    updateSelectedPresetUI(settings.defaultPreset || "bestMP4");
    toggleAutostart.checked = settings.autoStart !== false;
    toggleFloating.checked = settings.showFloatingButton !== false;
    toggleCookies.checked = settings.syncCookies !== false;
  }

  currentTab = tabs?.[0] || null;
  if (currentTab?.url && /^https?:\/\//i.test(currentTab.url)) {
    urlInput.value = currentTab.url;
    platformPill.textContent = detectPlatform(currentTab.url);
    tabTitleEl.textContent = currentTab.title || currentTab.url;

    const streamResp = await chrome.runtime.sendMessage({
      type: "GET_TAB_STREAMS",
      tabId: currentTab.id
    });
    sniffedStreams = Array.isArray(streamResp?.streams) ? streamResp.streams : [];
  } else {
    platformPill.textContent = "Paste URL";
    tabTitleEl.textContent = "Open any website with video or paste a link";
  }

  renderSiteCustomization();
  renderStreamsList();
  await refreshHealth();
  setInterval(refreshHealth, 1000);
}

urlInput.addEventListener("input", () => {
  platformPill.textContent = detectPlatform(urlInput.value);
  renderSiteCustomization();
  renderStreamsList();
});

for (const btn of presetButtons) {
  btn.addEventListener("click", async () => {
    const preset = btn.dataset.preset;
    updateSelectedPresetUI(preset);
    await saveSettingPatch({ defaultPreset: preset });
  });
}

toggleAutostart.addEventListener("change", () => {
  saveSettingPatch({ autoStart: toggleAutostart.checked });
});

toggleFloating.addEventListener("change", () => {
  saveSettingPatch({ showFloatingButton: toggleFloating.checked });
});

toggleCookies.addEventListener("change", () => {
  saveSettingPatch({ syncCookies: toggleCookies.checked });
});

async function submitGrab(autoStart) {
  const targetURL = urlInput.value.trim();
  if (!/^https?:\/\/.+\..+/i.test(targetURL)) {
    showFeedback("Enter a valid HTTP/HTTPS website or video URL first.", true);
    return;
  }

  btnDownload.disabled = true;
  btnPreview.disabled = true;

  try {
    const res = await chrome.runtime.sendMessage({
      type: "GRAB_MEDIA",
      url: targetURL,
      preset: selectedPreset,
      autoStart,
      source: "toolbar-popup",
      referer: currentTab?.url || targetURL,
      userAgent: navigator.userAgent,
      pageTitle: currentTab?.title || null,
      fallbackStreams: sniffedStreams.map((s) => s.url),
      tabId: currentTab?.id
    });

    if (res?.ok) {
      const cookieNote = res.cookiesSynced > 0 ? ` • ${res.cookiesSynced} cookies synced` : "";
      showFeedback(`${res.message}${cookieNote}`, false);
      await refreshHealth();
    } else {
      showFeedback(res?.message || "Could not reach IZZ Video.", true);
    }
  } catch (err) {
    showFeedback(err?.message || "Extension error occurred.", true);
  } finally {
    btnDownload.disabled = false;
    btnPreview.disabled = false;
  }
}

btnDownload.addEventListener("click", () => submitGrab(toggleAutostart.checked));
btnPreview.addEventListener("click", () => submitGrab(false));

init();