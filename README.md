<p align="center">
  <img src="assets/AppIcon.png" width="118" alt="IZZ Video App Icon" />
</p>

<h1 align="center">IZZ Video</h1>

<p align="center">
  <strong>Next-level native macOS &amp; Windows video, audio &amp; thumbnail downloader for creators and editors.</strong><br/>
  Apple Liquid Glass UI &amp; Signal Orange (<code>#FD4607</code>) theme. Bundled standalone <code>yt-dlp</code>, <code>FFmpeg</code>, <code>ffprobe</code> &amp; <code>Deno</code>.
</p>

<p align="center">
  <a href="https://github.com/rabbyedits-ai/IZZ-Video/releases/latest">
    <img src="https://img.shields.io/badge/Download-IZZ--Video--macOS.dmg-FD4607?style=for-the-badge&logo=apple&logoColor=000000" alt="Download macOS DMG" />
  </a>
  <a href="https://github.com/rabbyedits-ai/IZZ-Video/releases/latest">
    <img src="https://img.shields.io/badge/Download-IZZVideo--Windows--Setup.exe-FD4607?style=for-the-badge&logo=windows&logoColor=000000" alt="Download Windows Installer" />
  </a>
  <a href="https://github.com/rabbyedits-ai/IZZ-Video/releases/latest">
    <img src="https://img.shields.io/badge/Portable-IZZVideo--Windows--Portable.zip-000000?style=for-the-badge&logo=windows&logoColor=FEFEFD" alt="Download Windows Portable Zip" />
  </a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20(arm64%20%2B%20x86__64)-000000?style=for-the-badge&logo=macos&logoColor=FEFEFD" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011%20(x64)-000000?style=for-the-badge&logo=windows&logoColor=FEFEFD" alt="Windows 10/11 x64" />
  <a href="https://www.instagram.com/izzedits.ai/">
    <img src="https://img.shields.io/badge/Instagram-%40izzedits.ai-FD4607?style=for-the-badge&logo=instagram&logoColor=000000" alt="@izzedits.ai" />
  </a>
</p>

---

## Features (`v2.0.0`)

- **Instant Preview on Paste:** Copy &amp; paste any link from **YouTube**, **Instagram**, **X**, **TikTok**, **Vimeo**, or streaming pages — **IZZ Video** immediately fetches thumbnail, title, duration, max resolution (`8K`/`4K`/`1080p`), FPS, codec, file size estimate, chapters, and target folder **before you even click Download** (plus optional background **Clipboard Watch**).
- **Menu Bar Mode &amp; Silent Extension Downloads:**
  - Switch in one click between **Full App + Menu Bar** or **Menu Bar Only** (`no Dock icon` on macOS, **Tray Only** on Windows).
  - Click the top **IZZ** Menu Bar icon to open the Apple Liquid Glass Floating Controller anywhere.
  - Clicking **Connect Video** inside YouTube / any browser downloads **100% silently without popping open the main window**, showing live `%` progress and download speed directly in the top **Menu Bar** / Windows **System Tray**.
- **Per-Quality Smart Folder Routing:** Configure dedicated folders for:
  - **4K / Ultra HD** • **1080p Full HD** • **General Video** • **Audio (WAV / FLAC / MP3 / M4A)** • **Thumbnails** — or auto-create them in 1 click under `~/Downloads/IZZ Video/`.
- **1-Click Thumbnail JPG Downloader:** Save full-resolution clean `.jpg` thumbnails directly from any preview card, or enable **Auto-Save Thumb JPG** with every video.
- **Creator &amp; NLE Pro Tools:**
  - **8 Export Presets:** `Best MP4 (H.264 Ready)`, `1080p Full HD`, `4K / Max Ultra HD`, `Apple ProRes 422 (.mov Master)`, `Audio WAV`, `Audio FLAC`, `Audio MP3 (320k/V0)`, `Audio M4A`.
  - **Clip Trimmer (`--download-sections`):** Cut exact `Start → End` clips with optional **Frame-Accurate Keyframe Cut** (`--force-keyframes-at-cuts`).
  - **SponsorBlock Integration:** Mark sponsor segments as chapters, skip sponsors, or strip sponsors/intros/outros automatically.
  - **Subtitles, Chapters &amp; Engine:** Embed or save `.srt` subtitles, embed chapters/metadata, multi-stream acceleration (`-N 1..16`), custom filename templates, download history drawer, and in-app `yt-dlp` updater.
- **Built-In Theme Switcher:**
  - **IZZ Signal Glass** *(Apple Frosted Liquid Glass + `#FD4607` Signal Orange + `#000000` Black + `#FEFEFD` Studio White)*
  - **Apple Liquid Glass** *(Clean macOS translucent glass)*
  - **IZZ Pure OLED** *(High-contrast pitch black studio)*
- **Browser Companion Extension (`Connect Video`):** Injects a floating **Connect Video** bar on web videos with real-time `.m3u8` / `.mp4` sniffing, right-click **Connect Video with IZZ Video**, live cookie sync for Instagram/X/YouTube, and universal `izzvideo://` bookmarklet.

---

## Install

### macOS (`14.0+`)
1. Download **`IZZ-Video-macOS.dmg`** from [**Releases**](https://github.com/rabbyedits-ai/IZZ-Video/releases/latest).
2. Drag **`IZZ Video.app`** into **`Applications`**.
3. First launch (Gatekeeper): Open **System Settings → Privacy &amp; Security → Open Anyway**, or run:
   ```zsh
   xattr -cr "/Applications/IZZ Video.app"
   ```

### Windows (`10 / 11 x64`)
1. Download **`IZZVideo-Windows-Setup.exe`** *(recommended)* or **`IZZVideo-Windows-Portable.zip`** from [**Releases**](https://github.com/rabbyedits-ai/IZZ-Video/releases/latest).
2. First launch (SmartScreen): Click **More info → Run anyway**.

---

## Browser Extension (`Connect Video`)

1. Open **IZZ Video** → click **`Connect`** (`⌘⇧B` on macOS, `Ctrl+Shift+B` on Windows) → **Reveal Extension Folder**.
2. Open `chrome://extensions` *(or `brave://extensions` / `arc://extensions` / `edge://extensions`)*, enable **Developer mode**, click **Load unpacked**, and select **`IZZVideo-BrowserExtension`**.
3. Visit YouTube, Instagram, TikTok, Vimeo, X, or any non-DRM video site — click **Connect Video** and monitor `%` live from your Menu Bar!

---

## Build from Source

### macOS
```zsh
git clone https://github.com/rabbyedits-ai/IZZ-Video.git
cd IZZ-Video
chmod +x scripts/fetch-vendor-binaries.sh build-app.sh
./scripts/fetch-vendor-binaries.sh
./build-app.sh
swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```

### Windows (`10 / 11 x64`)
```powershell
git clone https://github.com/rabbyedits-ai/IZZ-Video.git
cd IZZ-Video
pwsh -ExecutionPolicy Bypass -File windows\scripts\fetch-vendor-binaries.ps1
pwsh -ExecutionPolicy Bypass -File windows\scripts\build-windows.ps1
```

---

## Creator &amp; License

Built by **@izzedits.ai** — [**Instagram**](https://www.instagram.com/izzedits.ai/).

Released under the [MIT License](LICENSE).
