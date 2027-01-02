# VTIndex CRM — Build & Google Play Console Rollout Guide

## 1. Distribution Flavors

| Flavor | Target | Output Path | `REQUEST_INSTALL_PACKAGES` | Use Case |
|---|---|---|---|---|
| `play` | `appbundle` (`.aab`) | `build\app\outputs\bundle\playRelease\app-play-release.aab` | **Removed** (Play Store compliant) | Google Play Console internal/closed/production tracks |
| `sideload` | `apk` (`.apk`) | `build\app\outputs\flutter-apk\app-sideload-release.apk` | **Included** | Direct website / CRM APK download & in-app self-update |

Both flavors automatically enable:
- Dart symbol obfuscation (`--obfuscate`) & split debug symbols (`build\app\outputs\symbols`)
- R8/ProGuard shrinking & release log stripping (`android\app\proguard-rules.pro`)
- `AppIntegrityGuard` runtime anti-tamper, anti-debugger, anti-hook, and signing-certificate checks
- `VT_APP_SIGNING_SECRET` & `VT_RELEASE_CERT_SHA256` loaded from `android\key.properties`

---

## 2. Build Commands

### A. Google Play Console App Bundle (`.aab`)
Run from `C:\crm_app`:
```powershell
.\build_apk.ps1 -Target appbundle
```
*(Automatically selects `-Flavor play`, prompts for `Version` and `VersionCode` if omitted, and outputs `build\app\outputs\bundle\playRelease\app-play-release.aab`.)*

Or non-interactively:
```powershell
.\build_apk.ps1 -Version "2.1.2.2.9.76.27.01.02" -VersionCode "76" -Target appbundle -Flavor play
```

### B. Direct Sideload APK (`.apk`)
Run from `C:\crm_app`:
```powershell
.\build_apk.ps1
```
*(Defaults to `-Target apk -Flavor sideload` and outputs `build\app\outputs\flutter-apk\app-sideload-release.apk`.)*

> **Important:** Keep `C:\crm_app\build\app\outputs\symbols` private on your build machine for crash de-obfuscation. Do **not** distribute it publicly.

---

## 3. Google Play App Signing Certificate Setup (Required Before Production Rollout)

Google Play re-signs `.aab` uploads with Google's **App Signing Key** before delivering APKs to users. If `AppIntegrityGuard` only has your upload keystore SHA-256, Play-installed APKs will fail the signature check.

1. Upload your first `app-play-release.aab` to an **Internal Testing** track in Google Play Console.
2. In Play Console, open **Test and release → Setup → App integrity → App signing**.
3. Copy the **App signing key certificate → SHA-256 certificate fingerprint** (remove colons `:` if any, or leave as-is — `AppIntegrityGuard` normalizes colons and case).
4. Open `C:\crm_app\android\key.properties` and append Google's SHA-256 to `vtReleaseCertSha256` (comma-separated):
   ```properties
   vtReleaseCertSha256=c4874092ff4a5807dd8f17e9dcd8481c97e7f657c30c17aa710c51a37fa8b3c7,<GOOGLE_PLAY_APP_SIGNING_SHA256>
   ```
   *(Ensure `android\key.properties` has **no UTF-8 BOM**.)*
5. Increment `Version` / `VersionCode`, rebuild with `.\build_apk.ps1 -Target appbundle`, upload the new `.aab` to Play Console, and verify on a test device installed via Play Store's Internal Testing link.

---

## 4. Backend Production Checklist (`C:\VT-Index_CRM`)

Before releasing a new app build:
1. Ensure `FLUTTER_APP_SIGNING_SECRET` in the server `.env` matches `vtAppSigningSecret` in `C:\crm_app\android\key.properties`.
2. Ensure `DJANGO_SECRET_KEY`, `DB_PASSWORD`, `COMMISSION_WEBHOOK_TOKEN`, and `CSRF_COOKIE_DOMAIN` are set to production values (`DEBUG=False`).
3. Run database migrations:
   ```powershell
   python manage.py migrate
   ```
4. Build Admin & Client static bundles if updated (`npm run build` in `Admin/` and `Client/`).
5. Restart the backend/ASGI service.

---

## 5. Google Play Console Declarations Checklist

- **App Content → Privacy Policy:** Public HTTPS privacy policy URL.
- **App Content → Data Safety:** Declare collected data (email, phone, KYC documents, device ID, FCM token, in-app account deletion option).
- **App Content → Account Deletion:** Provide the public web account-deletion request URL (in-app deletion is already available under *Security Center → Account Management → Delete account*).
- **App Content → Foreground Service Permissions:**
  - Declare `dataSync` and `specialUse` (`TradeLiveUpdateService` — user-requested live open-position P/L notification) with a short screen-recording demo.
- **App Content → Financial Features:** Complete the financial/trading app declaration.
- **Release → Verify Before Promoting to Production:**
  - Install from Play Console **Internal Testing** on a physical Android device.
  - Confirm app launches cleanly (`AppIntegrityGuard` passes), login/biometrics work, live WebSocket quotes/chart load, and trading/positions/info tabs work.
