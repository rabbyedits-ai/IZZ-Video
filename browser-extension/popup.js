const urlInput = document.getElementById("url-input");
const tabTitleEl = document.getElementById("tab-title");
const platformPill = document.getElementById("platform-pill");
const statusDot = document.getElementById("status-dot");
const statusText = document.getElementById("status-text");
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

let selectedPreset = "bestMP4";
let currentTab = null;
let sniffedStreams = [];

function detectPlatform(url) {
  const lower = (url || "").toLowerCase();
  if (lower.includes(".m3u8")) return "HLS Stream";
  if (lower.includes(".mpd")) return "DASH Stream";
  if (/\.(mp4|webm|mov|m4v)(\?|$)/.test(lower)) return "Direct Video";
  if (lower.includes("youtube.com") || lower.includes("youtu.be")) return "YouTube";
  if (lower.includes("instagram.com")) return "Instagram";
  if (lower.includes("facebook.com") || lower.includes("fb.watch")) return "Facebook";
  if (lower.includes("x.com") || lower.includes("twitter.com")) return "X";
  if (lower.includes("tiktok.com")) return "TikTok";
  if (lower.includes("vimeo.com")) return "Vimeo";
  if (lower.includes("reddit.com")) return "Reddit";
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

function renderStreamsList() {
  if (!sniffedStreams.length) {
    streamsCard.hidden = true;
    streamsList.innerHTML = "";
    return;
  }

  streamsCard.hidden = false;
  streamsHeading.textContent = `SNIFFED MEDIA STREAMS (${sniffedStreams.length})`;
  streamsList.innerHTML = "";

  const currentVal = urlInput.value.trim();

  if (currentTab?.url) {
    const autoBtn = document.createElement("button");
    autoBtn.className = "stream-chip" + (currentVal === currentTab.url ? " selected" : "");
    autoBtn.innerHTML = `
      <span class="stream-chip-name">Auto: Page URL + Stream Fallback</span>
      <span class="stream-chip-kind">AUTO</span>
    `;
    autoBtn.addEventListener("click", () => {
      urlInput.value = currentTab.url;
      platformPill.textContent = detectPlatform(currentTab.url);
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
    statusText.textContent = health.queueCount > 0
      ? `Connected • Q:${health.queueCount}`
      : "App Connected";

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
    renderStreamsList();
  } else {
    platformPill.textContent = "Paste URL";
    tabTitleEl.textContent = "Open any website with video or paste a link";
  }

  await refreshHealth();
  setInterval(refreshHealth, 1000);
}

urlInput.addEventListener("input", () => {
  platformPill.textContent = detectPlatform(urlInput.value);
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
