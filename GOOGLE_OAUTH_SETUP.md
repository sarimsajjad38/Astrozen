# Google OAuth & Supabase Setup Guide for AstroZen

This guide documents how to configure Google OAuth with Supabase Auth for **AstroZen** (Android package name: `com.astrozen.astrozen`), clearly distinguishing **development** and **production** environments.

---

## 1. Create a Google Cloud Project
1. Open the [Google Cloud Console](https://console.cloud.google.com/).
2. Click the project selector → **New Project** (or select your existing AstroZen project).
3. Enable **Google People API** / Google Identity services if prompted under **APIs & Services**.

---

## 2. Configure the OAuth Consent Screen
1. Go to **APIs & Services → OAuth consent screen**.
2. Choose **External** user type and click **Create**.
3. Fill in:
   - **App name**: `AstroZen`
   - **User support email**: Your developer support email
   - **Developer contact information**: Your email
4. Under **Scopes**, ensure `openid`, `email`, and `profile` are included.
5. **Development vs. Production**:
   - **Development (Testing)**: Keep status as **Testing** and add test Google accounts under **Test users**.
   - **Production**: Submit for **Google OAuth verification** and publish to **In production** so any Google user can sign in.

---

## 3. Obtain Android SHA-1 Fingerprints

### Debug SHA-1 (Development)
Run in PowerShell / Terminal:
```bash
keytool -list -v -keystore "%USERPROFILE%\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android
```
Copy the **SHA1** fingerprint.

### Release / Play App Signing SHA-1 (Production)
- **Local Release Keystore**:
  ```bash
  keytool -list -v -keystore path/to/your-release-key.jks -alias your-key-alias
  ```
- **Google Play Console**: Go to **Release → Setup → App integrity → App signing** and copy the **App signing key certificate SHA-1**.

---

## 4. Create the Android OAuth Client
1. In Google Cloud Console, go to **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
2. Select **Application type: Android**.
3. Set:
   - **Package name**: `com.astrozen.astrozen` (must match `applicationId` in `android/app/build.gradle.kts`)
   - **SHA-1 certificate fingerprint**: Your **Debug SHA-1** (for development)
4. For production, create a **second Android OAuth client** with the same package name (`com.astrozen.astrozen`) and your **Production / Play App Signing SHA-1**.

---

## 5. Create the Web OAuth Client
1. Go to **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
2. Select **Application type: Web application**.
3. Under **Authorized redirect URIs**, add your Supabase callback URL:
   ```
   https://<YOUR_SUPABASE_PROJECT_REF>.supabase.co/auth/v1/callback
   ```
4. Click **Create** and copy the **Client ID** and **Client Secret**.

---

## 6. Configure Google Provider in Supabase
1. Open your **Supabase Dashboard** → **Authentication → Providers → Google**.
2. Toggle **Enable Sign in with Google** ON.
3. Paste the **Web OAuth Client ID** and **Web OAuth Client Secret** from Step 5:
   - **Client IDs**: `<YOUR_WEB_CLIENT_ID>` (you may also include the Android Client ID if needed by your Supabase settings, with the Web Client ID listed first).
   - **Client Secret (for OAuth)**: `<YOUR_WEB_CLIENT_SECRET>` *(never put this in Flutter)*.
4. Click **Save**.

---

## 7. Configure Flutter
1. Copy `env.example.json` to `env.json` (gitignored):
   ```json
   {
     "SUPABASE_URL": "https://<YOUR_PROJECT_REF>.supabase.co",
     "SUPABASE_ANON_KEY": "<YOUR_SUPABASE_PUBLISHABLE_OR_ANON_KEY>",
     "GOOGLE_WEB_CLIENT_ID": "<YOUR_GOOGLE_WEB_CLIENT_ID>.apps.googleusercontent.com"
   }
   ```
2. **Important**: `GOOGLE_WEB_CLIENT_ID` must be the **Web** OAuth Client ID (used as `serverClientId` in `google_sign_in`), **not** the Android Client ID and **never** the Client Secret.

---

## 8. Configure Backend Environment
In `backend/.env` (development) and your Render Environment Variables (production), configure:
- `DATABASE_URL` — PostgreSQL connection string
- `SUPABASE_URL` — `https://<YOUR_PROJECT_REF>.supabase.co` (backend derives `${SUPABASE_URL}/auth/v1/.well-known/jwks.json`)
- `SUPABASE_JWKS_URL` — *(optional override)*
- `SUPABASE_SERVICE_ROLE_KEY` — *(optional, backend-only if admin operations are added; never expose in Flutter)*

Push Prisma schema changes safely without resetting data:
```bash
cd backend
npx prisma db push
npx prisma generate
```

---

## 9. Test Google Sign-In on a Real Android Device
1. Connect a physical Android device with **Google Play Services** and **USB Debugging** enabled.
2. Build and install the APK using `env.json`:
   ```powershell
   flutter build apk --debug --dart-define-from-file=env.json
   adb install -r build\app\outputs\flutter-apk\app-debug.apk
   ```
3. Launch AstroZen, tap **Continue with Google**, select a Google account, and verify:
   - Google account picker opens and completes without `ApiException: 10` (SHA-1/package mismatch) or `12500`.
   - App navigates to Horoscope Registration (first-time) or Home (returning).
   - Restarting the app restores the authenticated session automatically.
   - Logging out clears the session and allows switching Google accounts on next login.
