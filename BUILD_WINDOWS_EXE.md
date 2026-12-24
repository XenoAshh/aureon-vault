# Aureon Vault — Source Code & PC (.exe) Build Guide

This repository contains the complete cross-platform Flutter source code for **Aureon Vault** (Android `.apk` + Windows `.exe` ready).

## Features Included
- **Luxury Glossy Obsidian & Champagne UI**: Stadium-capsule game cards, brushed-metal circular CTAs, floating glass callout nodes, and slide-to-claim vault controls.
- **Unified Steam & Epic Games Library**: In-app WebView authentication (with HttpOnly cookie extraction & live library sync) plus SteamID64 / Vanity / Steam Web API support.
- **Multi-Store Deep Discounts Scanner**: Searches 35+ online storefronts simultaneously (Steam, Epic Games Store, GOG, Fanatical, GreenManGaming, GamersGate, GameBillet, Humble, etc.) via CheapShark, GOG Catalog, and Steam Specials.
- **Background Auto-Claim Sentinel**: Native Android Foreground Service (`AureonSentinelService`) + BootReceiver that watches Epic Games Official Promotions, Steam 100%-Off Specials, and GamerPower giveaways 24/7 while your device sleeps.

## Building the Windows `.exe` on PC
1. Install **Flutter SDK (3.24+)** and **Visual Studio 2022** with the **Desktop development with C++** workload on Windows.
2. Copy the `aureon_vault` directory to your Windows machine.
3. Run:
   ```powershell
   flutter pub get
   flutter build windows --release
   ```
4. Your compiled Windows executable and runtime DLLs will be located at:
   `build\windows\x64\runner\Release\aureon_vault.exe`
   (Distribute the entire `Release\` folder or wrap it with Inno Setup / MSIX.)

## Building via GitHub Actions (No Windows PC Required)
Push this directory to GitHub — the included `.github/workflows/build.yml` workflow automatically compiles both:
- `aureon_vault-android-release.apk`
- `aureon_vault-windows-x64.zip` (containing `aureon_vault.exe`)
