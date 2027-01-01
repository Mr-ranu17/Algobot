# PHASE 5B — UNIFIED MOBILE & DESKTOP CONTROL APP GUIDE

**Zero-Cost (`₹0`), 100% Private On-Device Demo Package**

---

## 1. Privacy & Zero-Cost Architecture

- **100% Private on Your Device:** Everything (`.ex5` bots, MT5 Demo account, Control App UI, and logs) runs strictly on the user's own Windows PC or VPS. Zero cloud servers, zero developer visibility into user trades or balances.
- **Standalone App Window (`₹0`):** Double-clicking `Start_XAUUSD_Bot_App.bat` launches Edge/Chrome in clean `--app` mode (looks like a native desktop app without browser clutter) and exposes a Mobile Wi-Fi URL for phone control (`Add to Home Screen`).
- **24/5 Anywhere Mobile Option:** Use **Tailscale** (`₹0` personal plan on PC + phone) for 4G/5G remote access, or run the package on a low-cost Windows VPS (`~$6–$15/mo`) if no home PC stays powered on.

---

## 2. Clean 4-Card App Controls (Non-Technical UI)

1. **Bot ON / OFF Switches (Independent or Combined):**
   - Separate **Toggle Switches** for **EMA50 Bot** and **VWAP + 9 EMA Bot** + 1-tap **Independent** vs **Combined (Both ON)** mode bar.
2. **4 Strategy Mode Cards:**
   - **1. London Off Normal:** EMA50 `TradingProfile = 2` (skips choppy `10:00–14:59 EET` London open).
   - **2. London Liquidity Only:** EMA50 `TradingProfile = 5` (trades stop-sweeps strictly inside `10:00–14:59 EET`).
   - **3. Hybrid:** EMA50 `TradingProfile = 3` (Normal outside London + London Liquidity Switch `10:00–14:59 EET`).
   - **4. Overlap Mode (VWAP):** VWAP + 9 EMA `StrategyPreset = 1` (`15:00–19:00 EET`, `ATR >= $5`, `1:2` RR).
3. **Flexible Lot Size & R:R Adjusters:**
   - Pure `-` / `+` steppers and direct numeric inputs (no rigid preset buttons) bounded safely (`Lot: 0.01–0.10`, `R:R: 0.25–5.00` by default).
   - Changes apply cleanly to upcoming signals while keeping open positions protected.

---

## 3. Building & Distributing the User Demo `.zip`

Run on the developer machine:
```powershell
powershell -ExecutionPolicy Bypass -File d:\algobot\Phase5\Scripts\BuildUserDemoPackage.ps1
```
Output generated: `d:\algobot\Phase5\Dist\XAUUSD_Phase5_UserDemoApp.zip` containing **only compiled `.ex5` binaries** (zero `.mq5`/`.mqh` source code), `.set` configs, `Setup_Demo_Bot.bat`, and `Start_XAUUSD_Bot_App.bat`.
