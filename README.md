# Aureon Vault

**Unified Steam & Epic Games Library · Multi-Store Deep Discounts · 24/7 Background Auto-Claim Sentinel**

Aureon Vault is a cross-platform Flutter mobile & desktop app (`Android APK` + `Windows .exe`-ready source) designed with a dark obsidian & champagne-gold glossy UI.

## Key Features
- **Unified Steam & Epic Games Library**: Sign in via in-app WebView (including QR / Steam Guard / 2FA) or SteamID64 / Steam Web API key to merge your Steam and Epic Games libraries with sort options and a Random Game Roulette picker.
- **35+ Store Deep Discounts Scanner**: Live deal search across Steam, Epic Games Store, GOG, Fanatical, GreenManGaming, GamersGate, GameBillet, Humble Store, and more with Star Watchlist and 1-tap Copy Link.
- **Background Auto-Claim Sentinel**: Native Android `ForegroundService` + `BootReceiver` polling Epic Official Promotions, Steam 100%-Off Specials, and GamerPower giveaways with Sleep Quiet Mode and automatic Steam free-license claiming.

## Building From Source
- **Android APK**:
  ```bash
  flutter pub get
  flutter build apk --release --split-per-abi
  ```
- **Windows PC `.exe`**:
  See [BUILD_WINDOWS_EXE.md](BUILD_WINDOWS_EXE.md) or trigger the included [GitHub Actions workflow](.github/workflows/build.yml).
