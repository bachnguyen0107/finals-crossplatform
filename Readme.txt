NOTES — 503107 Cross-Platform Mobile App Development, Final Project
Links
- Flutter Web (deployed):  https://final-2e9fd.web.app
- GitHub repository:       https://github.com/bachnguyen0107/finals-crossplatform
- Native platform:         Android (release APK: release/app-release.apk)
- Youtube :                https://youtu.be/-NhmHD7kY9g
Grading accounts (already activated)
- Account A: tranbachnguyen0805+act2@gmail.com / 123456
- Account B:tranbachnguyen0805+act1@gmail.com / 123456
A note is shared between A and B so sharing and real-time editing can be tested
by signing in to each account in a different browser (or one normal and one
incognito window).

QUICK START (from a fresh clone)
The backend (Supabase database, storage, edge functions) and the web app are
already deployed and running. To run or rebuild the app you only need Flutter,
Git and the .env file below; you do NOT need to create a Supabase project.

1. Install Flutter 3.47.7 (stable) and Git, then check:
       flutter --version
       flutter doctor

2. Clone the repository and open the project folder:
       git clone https://github.com/bachnguyen0107/finals-crossplatform.git
       cd finals-crossplatform

3. Create the .env file in the project folder (same folder as pubspec.yaml):
       Windows:        copy .env.example .env
       macOS / Linux:  cp .env.example .env
   Open .env in a text editor and make it contain exactly:

       SUPABASE_URL=https://nxiajtfwoizbpqsljpwu.supabase.co
       SUPABASE_ANON_KEY=sb_publishable_PoIh3ufOh-gY4VB5y_Sixw_FUG0XAi0

   This key is the public "publishable" key. It is safe to share; every table
   is protected by Row Level Security. Secret keys are never in the app.
   Without this file the app starts but cannot connect to the backend.

4. Install the dependencies:
       flutter pub get

5. Run the app:
       Web (Chrome):  flutter run -d chrome --dart-define-from-file=.env
       Android:       flutter devices
                      flutter run -d <device-id> --dart-define-from-file=.env
   Sign in with one of the grading accounts above.

6. Run the checks and tests:
       flutter analyze
       flutter test
       flutter test integration_test/notes_flow_test.dart -d <android-device-id>

7. Build the releases (details in section 6):
       flutter build web --release --dart-define-from-file=.env
       flutter build apk --release --dart-define-from-file=.env
   Without android/key.properties the APK is signed with the debug key, which
   is fine for installing and testing.

Installing the submitted APK (release/app-release.apk): copy it to an Android
phone, open it, and allow "Install unknown apps" when Android asks. If an
older version of the app is installed, uninstall it first.


1. Requirements
- Flutter 3.47.7 (stable channel), Dart 3.13.5
- Android SDK with build-tools (for the APK) and an Android device or emulator
- Chrome (for running the web version locally)
- Node.js + Firebase CLI (only needed to redeploy the web version)
- Supabase CLI (optional, only needed to redeploy Edge Functions)

Check the version with:
    flutter --version


2. Configuration
The app reads two values at build time from a file named .env in the project
root. A template is provided in .env.example:

    SUPABASE_URL=https://<project-ref>.supabase.co
    SUPABASE_ANON_KEY=<Supabase publishable key>

The publishable key is designed to be public; all data access is protected by
Row Level Security. No secret key is stored in the app or in this repository.

Secrets used by the backend are stored as Supabase Edge Function secrets, not in
the code:
    GEMINI_API_KEY           Google Gemini API key
    GEMINI_MODEL             main Gemini model
    GEMINI_FALLBACK_MODEL    model used when the main one is busy

The Android release signing key is NOT committed. To sign a release build,
create android/key.properties (ignored by Git):

    storePassword=<password>
    keyPassword=<password>
    keyAlias=upload
    storeFile=<absolute path to the .jks file, using forward slashes>

Without key.properties the release build falls back to the debug key, so it
can still be built and installed for testing.


3. Backend setup (Supabase)
This section is only needed to recreate the backend in a NEW Supabase
project. The submitted app already uses the team's deployed backend.
Database: run every file in supabase/migrations in filename order
(SQL Editor, or `supabase db push` with the Supabase CLI):

    20261108000001_notes_labels.sql
    20261108000002_shares_attachments_rls.sql
    20261121000003_attachments_storage.sql
    20261121000004_avatars_storage.sql
    20261123000005_note_locks.sql
    20261123000006_sharing.sql
    20261123000007_fix_share_ownership.sql
    20261127000008_fix_note_insert_select.sql
    20261128000009_protect_locked_notes.sql
    20261130000010_share_recipient_email.sql
    20261130000011_account_activations.sql

Edge Functions (supabase/functions):
    supabase functions deploy note-lock
    supabase functions deploy ai-summary
    supabase functions deploy ai-ask
    supabase functions deploy activate-account --no-verify-jwt

Authentication settings:
- Email provider: "Confirm email" OFF (users are signed in right after
  registering; activation is handled by our own flow, see section 7).
- Site URL: https://final-2e9fd.web.app
- Email template "Magic link or OTP" is used as the activation email; it
  contains {{ .Token }} (activation code) and
  {{ .SiteURL }}/#/activate?token_hash={{ .TokenHash }} (activation link).
- Custom SMTP (Brevo) is configured so emails reach any address.


4. Run the app
    flutter pub get

Web (Chrome):
    flutter run -d chrome --dart-define-from-file=.env

Android (device with USB debugging, or emulator):
    flutter devices
    flutter run -d <device-id> --dart-define-from-file=.env


5. Run the tests
Static analysis:
    flutter analyze

Unit and widget tests (test/):
    flutter test

Integration test (integration_test/, needs a connected Android device or
emulator; it uses an in-memory repository, so no network is needed):
    flutter test integration_test/notes_flow_test.dart -d <device-id>

The integration test opens the real app, creates a note, checks that it
appears on Home, opens it again, pins it and checks the pinned indicator.


6. Build the releases
Flutter Web release:
    flutter build web --release --dart-define-from-file=.env
Output: build/web
Deploy to Firebase Hosting (project final-2e9fd, configured in firebase.json
and .firebaserc):
    firebase login
    firebase deploy --only hosting

Android release APK:
    flutter build apk --release --dart-define-from-file=.env
Output: build/app/outputs/flutter-apk/app-release.apk

Verify the signature (replace 37.0.0 with an installed build-tools version):
    "%LOCALAPPDATA%\Android\Sdk\build-tools\37.0.0\apksigner.bat" verify --print-certs build\app\outputs\flutter-apk\app-release.apk

Note (Windows): if the project and the Flutter pub cache are on different
drives (for example D: and C:), Kotlin incremental compilation fails. This is
already handled by kotlin.incremental=false in android/gradle.properties.


7. Architecture
One Flutter project builds both the web and the Android app from the same Dart
code. The code is organised by feature, and each feature is split into layers:

    lib/
      app/            app widget, router (go_router), adaptive navigation shell
      core/           shared code (environment config, local database setup)
      features/
        auth/         register, login, logout, activation, password reset/change
        notes/        notes list, editor, auto-save, pinning, search, offline sync
        labels/       label management and filtering
        attachments/  file and image attachments (Supabase Storage)
        note_lock/    password-protected notes
        sharing/      sharing by email, permissions, "Shared" tab
        ai/           AI summary
        ai_qa/        AI question answering with source notes
        settings/     profile, avatar, preferences (theme, view mode, font size)

    Inside a feature:
      presentation/   screens and widgets (UI only)
      application/    Riverpod providers and controllers (state and logic)
      data/           repositories that talk to Supabase or the local database
      domain/         plain data models

State management: Riverpod 3 (Provider, FutureProvider, StreamProvider,
Notifier/AsyncNotifier) is used everywhere. Screens only read providers;
repositories are injected through providers, which makes them easy to replace
with fakes in tests.

Backend: Supabase.
- PostgreSQL with Row Level Security on every table. Permissions (owner, shared
  read-only, shared edit) are enforced in the database with policies, helper
  functions and triggers, not only in the UI.
- Storage for attachments and avatars, with access tied to note permissions.
- Realtime: the editor subscribes to changes of the open note, so people
  editing a shared note see each other's changes without refreshing.
- Edge Functions for work that needs secrets or trusted checks:
    note-lock         lock/unlock/change password/save/delete locked notes;
                      passwords are hashed with PBKDF2 and the locked content
                      is only readable through this function
    ai-summary        summarises one note with Google Gemini
    ai-ask            answers questions using only notes the user can read and
                      returns the source notes
    activate-account  verifies the code or link from the activation email and
                      marks the account as activated

Offline: notes are cached per account in a local database (sembast; IndexedDB
on web, a file on Android). Edits made offline are queued and synced when the
connection returns. If the note was changed elsewhere in the meantime, the
server version is kept and the offline version is saved as a
"(conflict copy)" note.


8. Notes for testing
- Activation and password-reset emails are sent through Brevo and may land in
  the Spam folder.
- Activation: after registering, a banner is shown until the account is
  activated. Use "Enter code" (works on web and Android) or open the link in
  the email (opens the web version).
- Locked notes are never sent to the AI features and never stored on the
  device.
- AI features depend on Google Gemini; if the model is busy the app shows
  "The AI is busy right now" — please try again after a moment.

9. Important third-party packages
- flutter_riverpod     state management
- go_router            navigation and route guards
- supabase_flutter     auth, database, storage, realtime, edge functions
- sembast, sembast_web local database for offline notes (file on Android,
                       IndexedDB on web)
- path_provider        location of the local database file on Android
- shared_preferences   user preferences (theme, view mode, font size)
- uuid                 ids for notes created while offline
- integration_test     end-to-end test on a real device


10. Known platform-specific limitations
- The activation link in the email opens the web version. On Android, use
  "Enter code" in the app, or open the link in the phone's browser and then
  return to the app (it checks the activation status again on resume).
- On the web, the offline cache is stored in the browser (IndexedDB); clearing
  site data removes it. Private/incognito windows lose it when closed.
- Emails may arrive in Spam because they are sent through Brevo's shared
  sending domain.
- AI features need an internet connection and depend on Gemini availability.

11. Keeping the backend online
Free Supabase projects pause after 7 days without activity. The GitHub Actions
workflow .github/workflows/keep-alive.yml runs every 3 days (it can also be run
manually from the Actions tab) and sends a small request to:
    SUPABASE_URL/rest/v1/labels?select=id&limit=1
It needs two repository secrets (Settings -> Secrets and variables -> Actions):
    SUPABASE_URL
    SUPABASE_ANON_KEY

12. GitHub contribution evidence
Repository: https://github.com/bachnguyen0107/finals-crossplatform
Required period: four consecutive weeks, Nov 2 - Nov 29, 2026 (GMT+7).

GitHub's Pulse page counts 5 authors because some commits were made with a
different Git name or email. All of them belong to the three team members:

  Nguyen (bachnguyen0107)
    - bachnguyen0107 <tranbachnguyen0805@gmail.com>
  Minh (leminh)
    - leminh <holeminh05@gmail.com>
    - holeminh05 <holeminh05@gmail.com>
  Huy (VuongGiaHuy-lab)
    - VuongGiaHuy-lab <huycter2019@gmail.com>
    - VuongGiaHuy-lab <523k0009@student.tdtu.edu.vn>   (student email)
    - VuongGiaHuy_2 <huycter2019@gmail.com>
    - VuongGiaHuy-lab <EMAIL_CHINH_CUA_TAI_KHOAN_VuongGiaHuy-lab>
      (a placeholder email that was not replaced in the local Git config;
       these 2 commits in the week of Nov 16-22 cannot be linked to the
       GitHub account, so they may not appear on the Contributors chart)

Commits per member per week on main, counted with git log:

  Week            Nguyen   Minh   Huy
  Nov 02 - 08        4       2      2
  Nov 09 - 15        4       5      3
  Nov 16 - 22        3       2      2
  Nov 23 - 29       10       9     11
