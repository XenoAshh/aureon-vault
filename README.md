# Aureon Vault

**Unified Steam & Epic Games Launcher · 35+ Store Deep Discounts · 24/7 Background Free-Game Auto-Claimer (`Android APK` + `Windows .EXE`)**

Download the latest compiled Android APKs and Windows PC executable from **[Releases (`v1.2.0`)](https://github.com/XenoAshh/aureon-vault/releases/tag/v1.2.0)**:
- **`AureonVault-arm64.apk`** — Recommended for modern Android phones
- **`AureonVault-universal.apk`** — All Android CPU architectures
- **`AureonVault-Windows-x64.zip`** — Compiled Windows PC **`aureon_vault.exe`**

---

## How Each Section Works

### 1. Library (Unified Steam + Epic Launcher Grid)
- **Account Sign-In**: Tap the top-left menu (`≡`) to sign into **Steam** (supports password, Steam Guard, and QR login) and **Epic Games** inside a secure in-app browser, or link Steam manually via SteamID64 / Vanity URL.
- **Persistent Logins & In-Place Updates**: From `v1.2.0+`, all APK builds are signed with a consistent release keystore and automatically flush/restore WebView & portal cookies, so future APK updates install cleanly over older versions without losing your accounts or cookies. You can also copy/restore a portable **Session Backup** key under `≡ Accounts & Sentinel`.
- **Mixed Cover-Art Grid**: Displays your Steam and Epic Games together in a clean portrait box-art launcher layout with automatic fallback artwork resolution so missing covers populate cleanly.
- **Windows PC Local Sync (`.exe`)**: On Windows, Aureon Vault automatically scans your Steam Registry & `libraryfolders.vdf` (`appmanifest_*.acf` across all drives) plus `C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests\*.item` to import every game installed on your PC with 1-click **`▶ Play`** launch.
- **Extra Tools**: Sort by Installed & Playtime / A→Z / Store, or tap the **dice icon** for Random Game Roulette.

### 2. Deals (35+ Online Storefront Scanner & Watchlist)
- **Multi-Store Search**: Queries **35+ PC game stores** simultaneously (Steam, Epic Games Store, GOG, Fanatical, GreenManGaming, GamersGate, GameBillet, Humble, etc.) via CheapShark, GOG Catalog, and Steam Specials.
- **Deep Discount Filters**: Switch between `75%+ Off`, `90%+ Off`, `100% Free`, `All Sales`, individual store chips, or sort by `% Off`, `Lowest Price`, `Deal Rating`, or `Metacritic`.
- **Star Watchlist & Copy Link**: Tap the star on any deal to pin it to your **Watchlist**, or copy the direct store link from the game detail view.

### 3. Auto-Claim Vault (Free Games Sentinel & Claim Portals)
- **Live Full-Game Scanning**: Automatically refreshes when opened or resumed, polling Epic Official Free Promotions, Steam 100%-Off full games (`category1=998`), and GamerPower giveaways—and automatically drops expired promos when they are no longer free.
- **Strict No-Packs & No-AI Filters**: Rejects starter packs, DLCs, soundtracks, mobile-only promos, Steam AI-disclosure titles, and comic/visual-novel slop (toggleable in Settings, plus `✕` to dismiss any drop).
- **Steam Auto-Claim & Multi-Website Portals**: Automatically claims eligible Steam free licenses using your authenticated session, and includes **Claim Website Logins** (`Steam`, `Epic Games`, `GOG.com`, `Humble Bundle`, `Itch.io`, `Fanatical`, `Prime Gaming`) with green **`✓`** checkmarks in front of every signed-in site and persistent cookie saving.
- **24/7 Background Sentinel (Android)**: Runs as a `START_STICKY` foreground service (`BootReceiver` auto-restart on reboot) with **zero notification spam** (alerts default off or at most 1 coalesced summary notification).

---

## Building From Source
- **Android APK**:
  ```bash
  flutter pub get
  flutter build apk --release --split-per-abi
  ```
- **Windows PC `.exe`**:
  See [BUILD_WINDOWS_EXE.md](BUILD_WINDOWS_EXE.md) or GitHub Actions ([.github/workflows/build.yml](.github/workflows/build.yml)).
