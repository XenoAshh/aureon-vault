# Aureon Vault

**Unified Steam & Epic Games Launcher · 35+ Store Deep Discounts · 24/7 Background Free-Game Auto-Claimer (`Android APK` + `Windows .EXE`)**

Download the latest compiled Android APKs and Windows PC executable from **[Releases (`v1.7.0`)](https://github.com/XenoAshh/aureon-vault/releases/tag/v1.7.0)**:
- **`AureonVault-arm64.apk`** — Recommended for modern Android phones
- **`AureonVault-universal.apk`** — All Android CPU architectures
- **`AureonVault-Windows-x64.zip`** — Compiled Windows PC **`aureon_vault.exe`**

---

## How Each Section Works

### 1. Library (Unified Steam + Epic Launcher Grid & Net Worth `₹`)
- **Account Sign-In**: Tap the top-left menu (`≡`) to sign into **Steam** (supports password, Steam Guard, and QR login) and **Epic Games** inside a secure in-app browser, or link Steam manually via SteamID64 / Vanity URL.
- **Persistent Logins & In-Place Updates**: Signed with a consistent release keystore (`v1.2.0+`) plus auto-flushed WebView & portal cookies, so APK updates install cleanly without losing accounts or cookies.
- **Mixed Cover-Art Grid + Clean Vault Net Worth (`₹`)**: Clean portrait box-art launcher layout with fallback artwork resolution and a compact **Vault Worth `₹`** popup tracking combined Steam + Epic retail value.
- **Windows PC Local Sync & Desktop Extras (`.exe`)**: On Windows, scans installed Steam & Epic manifests across all PC drives/folders for 1-click **`▶ Play`**, adds a wide desktop sidebar with combined **Steam + Epic Portfolio Value (`₹`)**, and unlocks an interactive **Price History Trading Chart** (showing all-time lowest price `₹` and date).

### 2. Deals (35+ Online Storefront Scanner in Indian Rupees `₹`)
- **Live `₹` Pricing**: Displays Indian Steam (`cc=IN`) and multi-store discounts converted to **`₹`** using live FX rates.
- **Deep Discount & Budget Filters**: Switch between `75%+ Off`, `90%+ Off`, `Under ₹199`, `100% Free`, `Watchlist`, and `All Sales`.

### 3. Auto-Claim Vault (Hands-Free Queue Runner & Claim Portals)
- **Sequential Auto-Claim Queue Runner**: Tap **`Auto-Claim All`** or slide **`Claim All Free Now`** to automatically claim every listed free game one by one (`Epic`, `Steam`, `GOG`, `Itch.io`, `IndieGala`, `Humble`, `Fanatical`, `Prime Gaming`)—auto-clicking `Get`, traversing checkout frames, verifying ₹0 total, clicking `Add to library` / license forms, and recording claimed titles straight into your library.
- **Customizable Schedule & Stealth Mode**: Choose check intervals from **15 min to 24 hrs** and run quietly via Android `JobScheduler` with zero circling 24/7 status-bar icon clutter.
- **Strict No-Packs & No-AI Filters**: Rejects starter packs, DLCs, soundtracks, mobile-only promos, Steam AI-disclosure titles, and comic/visual-novel slop across both Vault drops and Deals.
- **Persistent Portal Logins**: Shows green **`✓`** checkmarks in front of logged-in claim websites (`Steam`, `Epic Games`, `GOG.com`, `Humble Bundle`, `Itch.io`, `Fanatical`, `Prime Gaming`, `IndieGala`).

---

## Building From Source
- **Android APK**:
  ```bash
  flutter pub get
  flutter build apk --release --split-per-abi
  ```
- **Windows PC `.exe`**:
  See [BUILD_WINDOWS_EXE.md](BUILD_WINDOWS_EXE.md) or GitHub Actions ([.github/workflows/build.yml](.github/workflows/build.yml)).
