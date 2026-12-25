# RightProperty365 mobile

The Flutter app (Android and iOS) for RightProperty365, a multi-country property marketplace launching in Zimbabwe. It mirrors what the web app offers customers: browse and search listings, explore the directories, send enquiries, and sign in.

Related repositories: the Next.js web app and design system (`rightproperty365`) and the Go API (`RightProperty365-Backend`).

## Requirements

- Flutter 3.50 (stable), Dart 3.14. On the original development machine the SDK is at `C:\Users\User\Flutter`. Add `C:\Users\User\Flutter\bin` to `PATH`, and in Android Studio set **Settings > Languages & Frameworks > Flutter > Flutter SDK path** to `C:\Users\User\Flutter`.
- Android SDK with command-line tools and accepted licences (`flutter doctor --android-licenses`).
- iOS builds need a Mac with Xcode. They cannot be built on Windows.

Material widgets come from the `material_ui` package in this Flutter version. Import `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`, which is deprecated.

## Run

```bash
flutter pub get
```

```bash
flutter run
```

Enquiries and sign-in call the Go API. Start the backend (`go run ./cmd/api` in the backend repository) first. Its README lists the development accounts.

### API base URL

Set at build time with `--dart-define`. The default is `http://10.0.2.2:8080`, which reaches a server on your computer from the Android emulator.

| Target | Value |
| --- | --- |
| Android emulator | `http://10.0.2.2:8080` (default) |
| iOS simulator | `http://localhost:8080` |
| Physical device | `http://<your computer's LAN address>:8080` |
| Staging or production | The HTTPS API URL |

```bash
flutter run --dart-define=API_BASE_URL=http://localhost:8080
```

On staging the signing screen can show the demo signing code as a hint:

```bash
flutter run --dart-define=API_BASE_URL=https://staging-api.rightproperty365.com --dart-define=DEMO_SIGNING_CODE=1234
```

Leave `DEMO_SIGNING_CODE` out of production builds.

Plain HTTP is allowed in Android **debug** builds only (`android/app/src/debug/AndroidManifest.xml`). Release builds require HTTPS. iOS has no cleartext exception configured yet: if the simulator blocks `http://localhost`, add a debug-only App Transport Security exception rather than a global one. This has not been tested, because iOS cannot be built on Windows.

### Map tiles

Map search and the listing map need a tile source. Debug builds use OpenStreetMap's public tiles (as the website does outside production; their usage policy does not allow them in a published app). Other builds need it set with `--dart-define`; without it the map is off and search stays a list:

```bash
flutter run --dart-define=MAP_TILE_URL=https://tiles.example.com/{z}/{x}/{y}.png --dart-define="MAP_ATTRIBUTION=© Example contributors"
```

Use the same source and attribution as the website. A provider key, if any, goes in the URL at build time and is never committed.

### Push notifications

Push runs through Firebase Cloud Messaging, configured by `android/app/google-services.json` (read by the Google services Gradle plugin) and `ios/Runner/GoogleService-Info.plist` (in the Runner target). These are client identifiers, not secrets. If Firebase cannot start, push is off and everything else is unchanged: every notification is also in the in-app centre.

- **When the phone asks.** Never at first launch. The notification centre and Notification settings offer "Turn on push"; only then does the phone show its permission prompt.
- **Registration.** With permission, the FCM registration token goes to `POST /v1/me/devices` with `push_consent: true`, and again when Firebase rotates it. "Turn off on this phone" removes it (`DELETE /v1/me/devices?token=`).
- **Sign-out and deletion (FR-045).** The logout call carries the token (`device_token`), so the API drops this phone with the session. The token is then deleted on the phone and the opt-in forgotten. Account deletion removes devices server-side.
- **Handling.** A push tapped from the background or from closed opens the same screen as the in-app item, and marks it read. A push that arrives on screen updates the count and pops up in the app, because the phone shows nothing for it: an administrator's announcement (`ANNOUNCEMENT`, API 0.65.0) as a dialog with Open and Not now, anything else (a new listing, `NEW_LISTING`; an enquiry) as a short banner with Open. The text is exactly what the server sends (for enquiries and the like a reference and an area, never names or messages; for an announcement, what the administrator wrote).
- **Where a push leads.** Its `data.link` is a website path, mapped to the app's screen in `lib/features/notifications/notification_links.dart`: `/listings/<slug>`, `/listings` (with `?deal=sale|rent`), `/`, `/directory`, the account and work pages. An account or work page the app has not got opens on the website; any other path with no screen in the app (`/pricing`, for one) opens the notifications list. A `SUMMARY` push opens the notifications list.

What only the owner of the Firebase project can do:
- upload an APNs authentication key to the Firebase iOS app (done), and enable Push Notifications on the App ID in the Apple developer account so the provisioning profile carries it. The Runner target already has the capability: `ios/Runner/Runner.entitlements` holds `aps-environment` (`development` in the file; Xcode signs distribution builds as `production`);
- give the API a service account (`FCM_PROJECT_ID` and the service-account JSON). Until then the API sends no push at all, and the app works from the in-app centre.

### Permissions

| Permission | When it is asked | Why |
| --- | --- | --- |
| Notifications (Android 13+, iOS) | When the person chooses Turn on push, signed in | Enquiry, appointment and application updates |
| Location (while in use) | When "Near me" is tapped on map search, after the reason is shown | Properties near you; the app works fully if refused |
| Camera, photos | When a receipt, document or maintenance photo is added | Upload; nothing is kept on the phone |

## Checks

```bash
flutter analyze
```

```bash
flutter test
```

```bash
flutter build apk --debug
```

`test/live_api_test.dart` runs the app's own repositories against a running API and is skipped unless `RP_LIVE_API` is set. Use it with the backend in development mode (in-memory stores, sample accounts, log mailer; see the backend's `docs/sample-accounts.md`). It changes data: it sends a request, accepts an appointment, moves a lead, signs a lease with a landlord stamp and deletes `sales.agent@example.test`. Restart the API before running it again. Never point it at production.

```bash
RP_LIVE_API=http://localhost:8080 RP_LIVE_PASSWORD=<DEV_SEED_PASSWORD> RP_LIVE_CODE=1234 flutter test test/live_api_test.dart
```

### Releasing

See [docs/release/README.md](docs/release/README.md). Release builds are signed with the upload key from `android/key.properties` or the `RP365_UPLOAD_*` environment variables (never committed); without one they fall back to the debug key, with a Gradle warning, and cannot be uploaded.

### iOS (GitHub Actions)

There is no Mac here, so iOS is checked on GitHub's macOS runners: `.github/workflows/ios.yml` runs on every push to `dev` and `main`, on pull requests and by hand (Actions, iOS build, Run workflow). With Flutter 3.50.0 it runs `flutter analyze`, `flutter test` and `flutter build ios --release --no-codesign`, and keeps the unsigned `Runner.app` for 7 days. The build runs even when tests fail (the job still fails), so every run says whether the app compiles for iPhone; failing tests are listed as annotations on the run page, readable without signing in. The runner is on UTC and the development machine on UTC+2, which catches code that leans on the phone's own time zone; to run the tests as UTC on Windows, set `TZ=UTC0` (`TZ=UTC0 flutter test`). The deployment target is iOS 15.0 (Firebase's minimum).

A green run shows the iOS project, its packages and the Dart code compile for iPhone. It does **not** show:
- that the app installs and runs on an iPhone or simulator (the job builds for devices, unsigned, and runs no UI);
- signing, provisioning or upload to App Store Connect (needs the Apple team, a distribution certificate and a profile);
- push: the `aps-environment` entitlement is in the project and the APNs key is in Firebase, but only a signed build with an App ID that has Push Notifications gets a device token;
- Universal Links: the Associated Domains entitlement is in the project, but only a signed build with an App ID that has the capability, plus the website's `apple-app-site-association`, can use it;
- the iPhone calendar falls back to Google Calendar's page (no native EventKit sheet yet).

## Keeping in step with the web

Listings, directory profiles and the public figures on Home come from the API (`GET /v1/listings`, `/v1/listings/{slug}`, `/v1/listings/suggest`, `/v1/directory`, `/v1/directory/{kind}`, `/v1/directory/{kind}/{slug}`, `/v1/trust/summary`). Nothing is bundled: offline, the API client answers with this phone's last copy of each page. `assets/images` holds the city photos on Home and the photos of the sample listings the API serves from `/assets/images/`.

The sample listings and profiles the widget tests use are in `test/fixtures` and `test/sample_data.dart`. They are test data only.

Colours mirror the web's `design/tokens/tokens.json`. `lib/app/theme/tokens.dart` is a straight copy of the palette (same names and values) and `app_colors.dart` holds the semantic light and dark colours. When the web tokens change, update both to match.

Launcher icons and the splash screen are generated from `assets/brand` (official logo kit v4.1):

```bash
dart run flutter_launcher_icons
```

```bash
dart run flutter_native_splash:create
```

## Email links (confirm email, reset password)

The API emails links of the form `{WEB_BASE_URL}/verify-email?token=...` and `{WEB_BASE_URL}/reset-password?token=...`. The app has routes with the same paths, so a link opened on the phone lands on the right screen. There are three ways in:

| Way in | Works today | Needs |
| --- | --- | --- |
| Paste the link | Yes | Nothing. The confirm and reset screens accept the whole link from the email. |
| App scheme `rightproperty365://app/verify-email?token=...` | Yes, once installed | Nothing on the website. The backend would have to send this form of link. |
| Website link opens the app (Android App Links, iOS Universal Links) | Not until set up | See below. |

To make the website links open the app without asking:

- **Android:** the manifest declares `https://rightproperty365.com` and `https://www.rightproperty365.com` (auto-verified) for `/verify-email`, `/reset-password`, `/confirm-email-change` and the prefixes `/listings/`, `/directory/`, `/apply/`, `/sign/`, `/invitations/`, `/account/` and `/agent/`. The website must serve `/.well-known/assetlinks.json` naming package `com.rightproperty365.rightproperty365` and the SHA-256 fingerprint of the release signing key (from the owner of the key). If the production `WEB_BASE_URL` uses a different host, change the hosts in `android/app/src/main/AndroidManifest.xml`.
- **iOS:** `ios/Runner/Runner.entitlements` declares `applinks:rightproperty365.com` and `applinks:www.rightproperty365.com` (Associated Domains), and every Runner configuration signs with it. The App ID must have Associated Domains enabled in the Apple developer account, and the website must serve `/.well-known/apple-app-site-association` with `TEAMID.com.rightproperty365.rightproperty365` and the same paths. Not tried: it needs a Mac, the Apple team and the website file.

Inside the app, a website path is opened like this: paths the app has as such (`/listings/{slug}`, `/apply/{slug}`, `/sign/{token}`, `/invitations/{token}`, `/verify-email`, `/reset-password`) open directly; `/directory/{kind}/{slug}` becomes the profile and `/listings` the search; `/account/...` and `/agent/...` go through a short "Opening the link" screen that asks a guest to sign in first, finds the organisation that holds the item when the link does not say, and opens the app's screen (applications, bookings, appointments, notifications, maintenance, inspections, tenancies, leases, reviews and more). A page the app has not got opens on the website in a browser tab inside the app, never in an external browser that would hand it straight back to the app.

Try a link on an Android emulator or device:

```bash
adb shell am start -a android.intent.action.VIEW -d "rightproperty365://app/verify-email?token=PASTE_TOKEN"
```

In development the API writes the links to its log instead of sending email.

## Structure

```
lib/
  main.dart
  app/
    app.dart                 MaterialApp
    bootstrap.dart           Builds the services: API repositories, auth
    app_scope.dart           AppServices and the InheritedWidget that provides them
    router.dart              go_router routes and the Routes helpers
    theme/                   tokens.dart, app_colors.dart, app_theme.dart
  core/
    config.dart              API base URL, privacy notice version
    api/                     ApiClient (JSON, bearer token, error envelope), idempotency keys
    format.dart              Money and area formatting
    location.dart            Near me (geolocator) and the map tile source
    market_time.dart         Times in the market's IANA time zone (package:timezone), named
    widgets/                 Brand outline, card, section heading, logo; badges; Reveal; AsyncView;
                             SearchableSelectField
  features/
    listings/                Listing model and repository; home, search, detail, cards
    directory/               Profile model, directory, business-enquiry and reviews repositories; hub, lists, profile, reviews
    enquiries/               Shared contact model, receipt and the enquiry form
    property_requests/       Listing request model, repository and screen
    auth/                    User model, auth repository, token store, controller; sign-in, register,
                             account, Account Management and Delete Account, confirm email, forgot and reset password
    applications/            Applying (form, files, autosave), My Applications, the organisation inbox
    venues/                  Hourly venue bookings: availability, estimate, requests, customer and host screens
    notifications/           The notification centre, preferences, push registration, link mapping and push handling
    properties/              Property management: properties and units, tenancies, rent (schedule, receipts, statement, arrears), maintenance, inspections, the tenant's My Tenancy, repairs and reports
    ledger/                  The books: per-currency cashbook, entries, recording, receipts, notes, reversing
    contacts/                The agent CRM: books, contacts, notes, stages, reminders, from a request
    analytics/               Listing statistics: the event tracker, impressions, the reports and the statistics screen
    saved/                   Saved properties: repository, the hearts (SavedListings) and the Saved tab
    activity/                ActivityStore (on-device), the account's own requests (my_requests_repository.dart)
                             and the Activity screen: My Enquiries, My Viewings, Saved Properties
    appointments/            Viewings and consultations: the customer's and the received side, one detail screen
    inbox/                   Enquiries received by professionals, assigning, and working a lead (stage, notes)
    workspace/               Dashboard (organisations, capabilities, counters) and the account's "Your work" section
    team/                    Team members, roles, invitations, accepting an invitation, the assign sheet
    leases/                  Lease models and repository; list, detail (send, cancel, delete, PDF) and the draft form
    signing/                 Documents to sign, the guided signing screen, Adopt your signature, Adopt your stamp
                             (stamp.dart, adopt_stamp.dart), My signature,
                             PDF pages (pdf_pages.dart)
    markets/                 Market configuration
    shell/                   Bottom navigation
assets/
  data/                      listings.json, directory.json (mirrored from the web)
  images/                    Sample photos and CREDITS.md (Unsplash licence)
  brand/                     Logo and app icon sources
  fonts/signature/           Great Vibes, Kaushan Script, Allura and their OFL licences (copied from the web)

test/                        Data, repository, auth and screen tests; live_api_test.dart (opt-in, see Checks)
```

## Real-estate terminology

Every role name shown in the app comes from `lib/core/terminology.dart`, so the wording is the same on every screen. Role names are written as titles.

| API code | Shown as | Category |
| --- | --- | --- |
| `CONSUMER` | Prospective Buyer | Property Seekers |
| `TENANT` | Prospective Tenant | Property Seekers |
| `AGENT` | Independent Agent | Real Estate Professionals |
| `SALES_AGENT` | Sales Agent | Real Estate Professionals |
| `LETTINGS_AGENT` | Lettings Agent | Real Estate Professionals |
| `PROPERTY_MANAGER` | Property Manager | Real Estate Professionals |
| `SOLICITOR` | Solicitor | Real Estate Professionals |
| `AGENCY_OWNER` | Agency Principal | Real Estate Businesses |
| `AGENCY_ADMIN` | Agency Administrator | Real Estate Businesses |
| `AGENCY_STAFF` | Agency Staff | Real Estate Businesses |
| `LANDLORD` | Landlord | Property Owners |
| `PRIVATE_SELLER` | Property Seller (Vendor) | Property Owners |
| `DEVELOPER`, `HOST`, `SERVICE_PROVIDER` | Property Developer, Host, Property Service Provider | Other property businesses |

- On a listing, the agent is a **Sales Agent** (for sale) or **Lettings Agent** (to rent), and an owner listing directly is a **Property Seller** or **Landlord**.
- In an organisation, `OWNER` is the Agency Principal, `MANAGER` the Agency Administrator (Property Manager outside an agency), `AGENT` an Independent Agent. An agency is a **Real Estate Agency**.
- Verification statuses: Pending Verification, Under Review, Changes Requested, Approved, Rejected, Suspended.
- Enquiry statuses: New Enquiry, Assigned, Contacted, Viewing Requested, Viewing Scheduled, Follow-up Required, Converted, Closed. The API's current statuses are mapped onto these.
- **The API's wording wins.** Sign-up shows the roles, labels and group headings from `GET /v1/reference/account_roles`, and a membership shows the API's `role_label` when it sends one. The table above is what the app falls back to (offline, or on screens where the API sends only a code), and the source of the one-line description under each role. A role added or switched off on the server follows without an app update.
- A **Landlord** is an individual owner. A **Property Manager** belongs to a property-management organisation, and a **Solicitor** to a Law Firm.
- The **Solicitors** directory (`solicitors` kind) is always shown. It is empty in this app until the bundled directory data is replaced by the API's (see "Not built yet").

## Teams, leases and signing

These mirror the website's `/agent/team`, `/agent/leases`, `/account/signing` and `/sign/[token]`, on API 0.26.0 (and 0.26.1's `can_edit` on listings when the API sends it).

Sending documents for signature (`/agent/agreements`) is under Agreements: upload a PDF, add the people who sign, approve or get a copy, tap the page to place each field (drag it, or move and resize it with the buttons), send, then remind, send to someone else or cancel. An organisation's own lease templates (`/agent/lease-templates`) are under Lease templates: its owner and managers write, copy from a sample, publish and retire them with the same editor the administrators use for samples; its agents read them.

Application forms (`/agent/forms`) are under Application forms: an organisation's owner and managers write a form (sections, questions of seven kinds, choices, limits, "show only when"), save it as a draft, publish and retire it; editing a published form starts its next version; agents read them. A property developer's projects (`/agent/developments`) are under Development projects: start one, fill in the details, phases, unit types and photos, submit it for review, withdraw or delete it. The map pin, amenities, investment highlights, linked listings and a project's enquiries stay on the website, with a link from the project.

On the Team screen an owner or manager opens Branches (add, rename, archive, pin a member to one), Join requests (approve, or decline with a reason) and the Activity log from the menu. In Contacts they import a CSV (a preview of every row first, then only the new rows are created) and export the book as a CSV; anyone who can change contacts merges a duplicate into a contact after a warning that it cannot be undone. Tying a listing to a branch stays on the website.

### Questions and answers, and checking a document

Account has two entries that need no sign-in: "Questions and answers" (the website's /faq) and "Check a signed document" (the website's /verify: a reference, or a PDF compared byte for byte). Links to `/faq` and `/verify` open them in the app.

The questions are bundled as `assets/faq/faq.json`, generated from the website's `src/lib/faq.ts` so both say the same. After the website's questions change, run this from the app's folder and commit the result:

```
node tool/faq-gen.js <path to the website repo> assets/faq/faq.json
```

A short stay's public page shows "Availability": the next 90 nights, free or not, with the same in words. It reserves nothing. A lister opens "Statistics" on one of their listings for that listing's own figures.

### Sign-in, deletion and the newer API contracts (0.71 to 0.81)

- **Locked sign-in (0.71).** A `429 SIGN_IN_LOCKED` shows the API's own sentence (how long the address is locked) and a "Reset your password" button, for the customer and the administrator sign-in.
- **Two-step sign-in (0.79).** When the emailed code answers `MFA_REQUIRED`, Sign in asks for the six-digit authenticator code, or a recovery code, and sends it to `POST /v1/auth/login/mfa`. Turning the second step on or off is done on the website.
- **Tracked deletion (0.73).** Delete Account lists what is kept from `GET /v1/me/deletion-request`, shows the deletion's reference afterwards with a link to its page on the website, and lets someone who cannot delete the account themself (the only owner of an organisation with members, or no password) ask the team, follow the request and withdraw it.
- **Over the package limit (0.74).** A listing with `quota_hidden` says "Hidden from the public" in My listings and explains why on its page, with a link to the packages on the website.
- **Proposing a viewing (0.77).** An enquiry that came without a time has "Viewing time": the person working it proposes one (market time), and the customer accepts, proposes another or declines under Viewings.
- **Sent on (0.78).** The customer's request status `SENT` ("Sent to agent or seller") is shown with its own explanation; `RECEIVED` now means nobody could be found yet.
- **Analytics choice (0.80).** "Count my visits anonymously" is saved to the account (`PUT /v1/me/analytics-choice`) when signed in, and the account's choice wins over the phone's.
- **People per slot (0.81).** Availability has "People per slot" (`slot_capacity`), always sent back with the other settings.
- Organisations, Deletion requests and Unanswered requests are in the administrator menu and open on the website (marked).

### What only the website does

Where the app does not do something, it says so and links to the website's page (`WebsiteLink` in `lib/core/widgets/website_link.dart`), so nobody is left at a dead end (FR-043). The portal menu ends with an "On the website" heading: the lead funnel report, the contact pipeline board, books reports, detailed listing reports, and a listing's applications, hourly fees and branch. Choosing a plan and paying are always on the website.

Administrators: Reports downloads each CSV in the app, Pricing packages has "Load the fees schedule", and Insights has "Notification health".

- **What shows comes from the dashboard.** `GET /v1/me/dashboard` decides the "Your work" tiles on the Account tab: Documents to sign and My signature for everyone signed in, Leases when `capabilities.creates_leases`, a Team tile per organisation with `can_manage_team`, and Join a team for professional accounts. The API checks every action again.
- **Teams.** Members with their role, job title, open enquiries and status; an Agency Principal or Administrator changes a role (only to the API's `allowed_roles`), the job title, suspends, reactivates or removes, and invites by email with a role (an owner: administrator, agent or staff; an administrator: agent or staff). Pending invitations can be cancelled. Refusals such as `ROLE_NOT_ALLOWED` or `LAST_OWNER` are said in plain words (`teamMessage`).
- **Invitations.** `/invitations/{token}` matches the emailed link, and the Join a team screen accepts a pasted link. It shows the agency, role and inviter before signing in, then accepts with `POST /v1/invitations/{token}/accept`.
- **Assigning enquiries.** In Enquiries Received, someone whose organisation has `can_assign_work` sees Assign or Reassign on each listing enquiry; the sheet lists the members who can hold leads (not staff) and can return it to the agency inbox. The call sends an idempotency key.
- **Leases.** Drafts are made from a published template (`GET /v1/me/lease-templates`): the agency's own templates are listed first under "Your templates", then the platform's "Samples"; a template of another of the caller's organisations is caught before sending. Templates are designed, copied and published on the website. A draft has an optional listing from `GET /v1/me/listings` (48 per page, the API's limit; a listing the agent can see but not edit is refused by the API with plain wording), 1 to 5 landlords and tenants, "Landlords also stamp the lease" (`landlord_stamp`: each landlord gets a STAMP field next to their signature), term, rent, payment day (a weekday for weekly rent), deposit, notice and optional clauses. Each save renders the draft PDF; the detail screen shows it in the app, the history, and Send for signing (message and reminders), Cancel and Delete when the API allows them.
- **Signing, the Adobe Sign way.** Documents to sign lists `GET /v1/me/signing-requests`; opening one asks for a fresh link token and opens `/sign/{token}`, the same path as the emailed link. The pages are drawn by the phone's own PDF renderer (`pdfx`: Android `PdfRenderer`, iOS PDFKit) with the fields placed over them. Start / Next goes through the signer's required fields in reading order (page, top, left); yellow boxes are theirs; name and date fill themselves. A signature or initials box opens **Adopt your signature**: Type (in the three script styles), Draw (a PNG at twice the pad's size, at most 200 KB) or Upload (PNG or JPEG of at most 500 KB, picked from the photo library). A STAMP field opens **Adopt your stamp**: shape (round, oval, rectangle), ink (blue, red, black, green, purple), the name along the top (required, 60 characters), up to 3 middle lines of 30, bottom text and whether to print the signing date. It starts from the signer's saved stamp (`saved_stamp` in the signing view, or `GET /v1/me/signature`) or their name in capitals. The API draws it: `POST /v1/stamp-preview` (no session, rate-limited) is asked for once typing pauses for 0.6 s and the preview stays in view while the text is edited; the adopted stamp is sent as `stamp` with Click to sign. Then the emailed code (resend after 30 seconds or `Retry-After`), the consent, and Click to sign. Declining asks for a reason. Every ending (signed, completed, declined, cancelled, expired, not your turn) shows the document read-only.
- **Typed signature fonts.** FLOWING, BOLD and CLASSIC are drawn in Great Vibes, Kaushan Script and Allura, the fonts the API uses (SIL Open Font License 1.1). The TTFs and their OFL texts are copied from the web repository's `src/fonts/signature/`; keep them in step if the API changes fonts.
- **Saved signature, initials and stamp.** My signature saves them with `PUT /v1/me/signature`. That call removes a signature or initials it does not get, so every save sends both again; the stamp is kept unless it is sent (or `null` to remove it).
- **Why `pdfx`.** `pdfrx` 2.x compiles a C library for the host even in `flutter test`, which needs Visual Studio on Windows, and `pdfrx` 1.x no longer compiles with this Dart. `pdfx` uses the platform renderers through a plain plugin. Tests use a fake renderer (`FakePdfRenderer`), so no PDF engine runs in tests.

## Conventions

- **Colours come from `context.colors`.** Screens never use raw hex or import `tokens.dart`.
- **Brand styling.** Cards use `BrandCard`: the indigo-to-turquoise gradient outline shows while pressed, focused or hovered, and always on featured listings and sponsored profiles. Section titles use `SectionHeading` (3px gradient rule). The search field uses `BrandSearchField`. Use the logo only through `BrandLogo`; never recolour or retype it.
- **Signing in is two steps.** The password step (`POST /v1/auth/login`, `token_delivery: bearer`) only returns a challenge; the API emails a code, and `POST /v1/auth/login/verify` exchanges it for the bearer token. The code field accepts 4 to 6 digits (staging also takes a shorter demo code), fills from the email with the one-time-code hint, and sends itself when all `code_length` digits are in. A new code can be asked for after 30 seconds, or after the API's `Retry-After`; an expired code goes back to the password step.
- **Sign-up is one side or the other.** The create-account screen first asks "I am looking for a property" or "I work in property, or I own property to sell or let", then shows only that side's roles. The API refuses a registration that mixes Property Seeker roles with any other role. Which roles are seeker roles comes from the API (`requires_verification: false`).
- **Sign-up needs the captcha.** The screen shows the question from `GET /v1/auth/captcha` and sends `captcha: {captcha_id, answer}` with the registration; the API refuses a registration without it. A question lasts ten minutes and one attempt, so the screen fetches a new one after any refused registration and when it expires, and never caches it. If the question cannot be loaded, the screen says the account cannot be created yet and offers a retry.
- **Every dropdown is searchable.** Use `SearchableSelectField` (`lib/core/widgets/searchable_select.dart`) for any pick-one list, short or long; do not use `DropdownButton`. It opens a sheet with a search box: typing matches any part of a label or its keywords, ignoring case and accents; group headings stay while their options match; "No matches" when nothing fits; an "any" row clears the choice where one is allowed; long lists show 100 options and ask for more typing. Pick-many lists (the sign-up roles) filter in place with a search box and keep ticked items ticked. This mirrors the web's `SearchableSelect`.
- **Contact is enquiry-only.** No screen shows a phone number or email address for a listing, agent or profile. Listing enquiries go to `POST /v1/property-requests`; directory enquiries go to `POST /v1/business-enquiries`. There is a test that fails if a profile screen shows contact details.
- **Say only what the system knows.** A saved enquiry is "received". It is never described as delivered or read.
- **Sponsored is always labelled.** Sponsored profiles sort first and carry a "Sponsored" badge.
- **Idempotency.** Enquiry repositories reuse the key when unchanged content is retried and create a new one when the content changes.
- **Sessions.** Sign-in uses `token_delivery: "bearer"`. The token is kept in the Android Keystore / iOS Keychain (`flutter_secure_storage`) and sent as `Authorization: Bearer`. When signed in, enquiries omit name and email and the API uses the account. Roles decide what is shown only; the API authorises every request.
- **Activity.** Signed in, My Enquiries is `GET /v1/me/property-requests` (the customer status: Received, In progress, Responded, Viewing scheduled, Closed; never the lead stage or notes) with each request's history, and My Viewings is `GET /v1/me/appointments` (upcoming and past) where the customer cancels, proposes another time or accepts the time the professional proposed. Requests sent as a guest are never linked to an account, so the phone also keeps what it sent (`ActivityStore`, `shared_preferences`: reference, title, recipient, date and receipt status, never the message or contact details) and lists those under "Sent from this phone". Saved properties are on the account (API 0.27.0, below).
- **Saved properties (API 0.27.0).** A heart on every listing card (outside the card, so it is its own button) and on the listing page. Saving needs an account: a guest is told why, signs in, comes back to the same page and the property is saved. Hearts come from `GET /v1/me/saved-listings/ids`, changes are `PUT` / `DELETE /v1/me/saved-listings/{id}`, shown at once and undone with a message if refused. Saved Properties in Activity is `GET /v1/me/saved-listings`: available ones open their listing; expired, let, sold or withdrawn ones are greyed with the API's label, never linked, and can be removed. Properties saved on the phone before 0.27 are moved to the account at sign-in and then forgotten on the phone. Nothing saved is kept on the phone after sign-out.
- **Video tours (API 0.28.0).** The listing page asks `GET /v1/listings/{slug}` for its `video` (the bundled sample listings share their slugs with the API) and, when there is one, shows "Video tour": YouTube's thumbnail as a poster and "Play the video tour (YouTube)", which hands over to the YouTube app or youtube.com (YouTube's official player) at the advertiser's start time. Nothing is played, downloaded or re-hosted in the app, and nothing loads from YouTube except the poster. A poster that cannot load (a removed video) becomes "This video can't be shown here" with Watch on YouTube; the privacy note and YouTube's privacy policy are next to it. No section without a video or without the API. An in-app embedded player would need a WebView package; the hand-off was chosen instead. The "Video tour" badge on cards waits for listings from the API (the bundled cards have no `has_video`).
- **Map search (API 0.29.0).** Search has a List / Map switch when there is a tile source; the list is the default and always works. The map searches the API (`GET /v1/listings` with `has_location=true`, then `bbox` from "Search this area" after the map is moved; 48 per page, the API's limit, and it says when there are more). Exact locations are pins; approximate ones (rounded by the API to about 1 km) are a shaded 1 km area with a small button, never a pin. Every pin and area is a button named after its listing and price, and the same results are listed under the map. It says how many results have no location. "Near me" explains why first, then asks for permission (geolocator, low accuracy) and searches the area around the phone; refusal or location turned off is said plainly and nothing else changes. The tile provider's attribution is always shown. The listing page has a small "Location" map that does not move until tapped, with an "Approximate location" note; it is absent without a location or a tile source.
- **Listings and the directory from the API.** Home, the list view, the listing page, the Directory and profiles read the API (`ApiListingRepository`, `ApiDirectoryRepository`). The list shows how many properties match in all and loads 48 at a time ("Show more"); the search field offers the API's suggestions for what is typed; short stays are searched in the list as well as on the map. Home's figures are the API's (`/v1/trust/summary`); Home still opens when they or the directory cannot be read. A directory shows its count, a page of 24 profiles at a time, and each profile's logo when it has one (initials otherwise). A listing links to its agency and agent pages from the API's `advertiser.agency` / `advertiser.agent`. A profile page comes from one request with its agents and listings. Contact details are never read from a profile. Offline, each of these pages shows this phone's last copy.
- **Listing statistics (API 0.30.0).** The app sends the four events the API takes from clients, to `POST /v1/analytics/events`: `property_card_impression` (a card at least half on screen for a second, once per card per screen; placement and rank), `listing_detail_view` (once per listing page), `contact_click` (once per request page, when the request is sent) and `youtube_play_intent`. Saves, enquiries, viewing requests and confirmations are counted by the API and never sent. Each event has its own UUID, so a retry is never counted twice; events are batched (at most 50, every 15 s, at 20 waiting, and when the app goes to the background), kept while offline or rate-limited, and dropped when refused or older than the API accepts. The session is a random pseudonym held in memory only, rotating at local midnight, after 24 h and on restart; `source` is `internal` and `device` is `mobile` or `tablet`. Phones send no Do Not Track signal, so Account has "Count my visits anonymously" (on by default, as first-party measurement): off sends nothing at all. Listing statistics (Your work, for those who manage listings) is `GET /v1/analytics/organisations/{id}` for 24 hours (near real time), 7 or 30 days: totals, conversion and contact rate with the API's definitions, a daily views chart with a spoken summary and a table, sources, devices, top listings, the bot and late counts, "How we count" and detailed reports on the website (`WEB_BASE_URL`). Agents see only their assigned listings.
- **Contacts (agent CRM, API 0.31.0).** Contacts (Your work) opens the contact book of each organisation the person belongs to, or an approved landlord's or seller's own book (their user ID). The book is shared across the agency; STAFF read it only. The list searches name, email and phone, filters by lead stage (with counts) and by a reminder due, and pages 25 at a time. A contact shows emails, phones, tags, type, source, relationship owner, marketing permission with when and how it was recorded, linked enquiries and appointments (and whether they were matched by email or phone), linked properties and the history, newest first (an unknown kind shows the API's own sentence). Writers add a note (append-only), move the stage (any to any, with an optional reason) and add or complete reminders. New contact warns when the email or phone is already in the book (`409 CONTACT_DUPLICATE`) and offers to open that contact or create a separate one anyway. "Add to contacts" on a received request and on an appointment creates the contact, or links to the existing one. Import, export, merging, tags editing and reassigning stay on the website (a link for owners and managers).
- **Applications (API 0.32.0).** A listing whose public `applications` is open shows "Apply" (paused or closed intake says so). Applying needs an account: `POST /v1/me/applications` starts or reopens the draft on the form version attached (`409 APPLICATIONS_CLOSED` is shown in the API's words). The form is one step per section, then a review: short and long text, number, date, single and multiple choice, and files (PDF, JPG, PNG, WebP, HEIC, DOCX; 10 MB each, up to the field's limit; a photo from the camera or a file from the phone, asked for only when added). Questions appear and disappear with `visible_if`; hidden ones are not required. Answers save themselves 0.8 s after a change (`PATCH`, merged) and once more when the screen closes; a draft can be reopened from Activity, My Applications. The review shows the purpose, the privacy notice and the retention period; submitting shows the reference (RPA-APP-...). An application waiting for more information shows what was asked and can be sent again; one can be withdrawn. The organisation's Applications (Your work) lists them by status with counts; an application shows the answers in the layout of the version it was submitted on (opening it is audited by the API), lets an Agency Principal, Administrator or the listing's agent move it on as `allowed_transitions` allow, ask for more information and add internal notes. Opening the applicant's files, and building and attaching forms, are on the website. Another organisation's or customer's application is "not found".
- **Hourly venue bookings (API 0.33.0).** A showroom or venue whose public `hourly_booking` is enabled shows "Book by the hour". The booking screen reads `GET /v1/venues/{id}/availability` (62 days): only days with a free slot are offered, start times are on the venue's increment and only where the minimum duration is free, durations run from the minimum to the maximum within one opening range and clear of booked time (which already includes cleaning buffers). Times are in the venue's time zone, named, with the phone's own time noted when it differs. Each choice asks `POST /v1/venues/{id}/quotes` for the itemised estimate, shown in bill order (rate and fixed fees, subtotal, percentage fees such as VAT, total, then the deposit "payable to the host if confirmed") with the no-payment notice, whatever order the API lists the lines in. Sending (signing in first if needed) is `POST /v1/me/venue-bookings` with consent; it is a request, not a booking or a payment. Activity, Hourly Bookings lists the customer's requests; a booking shows its estimate, the cancellation policy with "free until", a proposed time to accept, and Cancel. Hosts (Your work, Hourly bookings; an organisation's or a direct owner's own) confirm, decline or cancel with a reason, and mark completed or no-show, as the API's `actions` allow; `SLOT_TAKEN` is explained. Rates, opening hours, fees and proposing a new time are on the website.
- **Books (API 0.34.0).** Your work, Books opens the cashbook of each organisation the user belongs to, or a direct owner's own (`/v1/agent/organisations/{id}/ledger`). It is the user's own record, separate from subscription invoices. Totals come from `GET /reports/cashbook` per currency (opening, in, out, closing); currencies are never added together, and a running balance shows on entries only when one currency is chosen. Entries filter by period, currency and type (searchable pickers). Recording (`POST /entries`) takes type, direction (opening balance only), category, method (none for money owed), transfer-to for a transfer, amount checked against the currency's decimals, currency, date, description and reference, with an optional receipt photo or file uploaded afterwards. A posted entry is never edited: it is reversed with a reason. Every entry shows its status label from the API ("Recorded by you, not verified" or "Marked reconciled by your team"); nothing claims bank verification. What a user may do follows `permissions` and each entry's `can`: owners and managers in full, agents their own entries, staff read only; another organisation's book is `BOOK_NOT_FOUND`. Reports by category, statements, money owed, corrections, reconciling and exports are on the website, linked from the screen.
- **Notifications (API 0.35.0).** The bell on Activity and the Activity tab show the unread count (`GET /v1/me/notifications/unread-count`, refreshed at launch, on return to the app and when a push arrives). Account, Notifications lists them newest first, 20 at a time, with Unread only and Mark all as read; tapping an item marks it read and opens its link. Links are relative website paths mapped to the app's own screens (a lead, the inbox, appointments, an application, hourly bookings, the account); those the app has not got (listing review, subscription) open on the website, and anything that is not a relative path is never followed. Notification settings has Email and Push switches per type (`PUT /v1/me/notification-preferences`, sent with `X-Client: app`); in-app is always on, and essential types (account, security, subscription invoices) are locked with the API's reason.
- **News and offers (marketing, API 0.37.1).** At the top of Notification settings: one switch, off unless the person turns it on, next to the opt-in wording the API serves (`consent_text` in `GET /v1/me/marketing-preferences`; the app hard-codes no wording). Turning it on sends `PUT /v1/me/marketing-preferences` with that wording's version and `X-Client: app`; turning it off sends no version. Without wording from the API it can only be turned off. The card shows when and where it was last changed ("in the app", "when you registered") and the history. Service and account messages are separate (the notification switches below it).
- **Properties and tenancies (API 0.36.0).** Your work, Properties opens each book (an organisation, or a direct owner's own) with two views. Properties lists them with occupancy (a property with no units is one place, let or vacant), searchable by name or address; a property shows its units (a let unit cannot be removed), its tenancies, Add a unit and Set up a tenancy. A tenancy is set up as a draft: the unit (when the property has units), tenants and optional landlords picked from the book's CRM contacts, rent checked against the currency's decimals, frequency and due day (a weekday for weekly rent), an optional deposit in the rent's currency, start and optional agreed end dates, and notes. It is then made active (`UNIT_OCCUPIED` is explained) or deleted while a draft, and an active one is ended with a date and a reason; the API decides Ended or Terminated early. Tenancies lists them by status with counts. Owners, managers and agents write; staff only read. Editing a property's details and a tenancy's parties, deposit, end date and notes is on the website, linked from the screen. Tenants see their own tenancy, read only, in Activity, My Tenancy (`/v1/me/tenancies`), matched by the email address they confirmed.
- **Rent (API 0.36.1).** A tenancy shows its rent: outstanding, overdue, paid in advance and the next due, all in the rent's currency. Its Schedule, Receipts and Statement tabs list the dues by status (Due, Part paid, Paid, Waived, with days overdue), the receipts with what they paid and the ledger's own wording ("Recorded by you, not verified"), and the statement per currency with running balances, opening and closing balances (also as a PDF in the app; CSV on the website). Owners, managers and agents record a receipt (in the rent's currency only, going to the oldest dues first; splitting it differently is on the website), waive a due with a reason, and undo a receipt by reversing its ledger entry. Properties, Arrears shows rent in arrears as of today, one table per currency with the 0-30, 31-60, 61-90 and 90+ day bands and the tenancies most overdue first; currencies are never added together. Tenants see their own dues, payments and statement, read only, under My Tenancy.
- **Maintenance (API 0.36.2).** Your work, Maintenance lists each book's requests by status with counts, searchable by reference or title. A request shows its place, tenants, provider and enquiry reference, photos (read with the session), costs and their total per currency, and its history, and offers only what the API's `can` allows: the next statuses (cancelling asks for the reason; Resolved can be reopened), Assign to a provider (verified directory providers; the provider gets one enquiry quoting the request reference, category, priority and property, never the tenant's details, and assigning the same provider again sends nothing new), Record a cost (one expense in the books, "Recorded by you, not verified"; undone by reversing it there), comments (optionally only for the team) and photos (JPEG, PNG or WebP). Staff only read. Editing a request's text, category or priority and removing photos are on the website. Tenants open Repairs under My Tenancy: the requests on their tenancy, Report a problem while it is active, comments while open, and photos; never costs, internal notes or status controls. Notification links to a request open it in the book that has it.
- **Inspections (API 0.36.3).** Your work, Inspections lists each book's inspections by status with counts and progress. Schedule one on a property (optionally a unit and a tenancy, a draft tenancy included), as a move-in, routine or move-out, from a checklist template, with an inspector and a time. An inspection lists its areas and items: choosing OK, Needs attention, Damaged or Not applicable saves at once and a note saves when typing stops (one save at a time, in order; the first one starts the inspection), with photos per item from the camera (re-encoded JPEG; a wrong file type is explained). A move-out shows each item's move-in finding beside it. Complete asks for an optional summary and typed sign-off names, and lists the items still without a status when it is refused; a completed or cancelled inspection is read only. The report opens as a PDF in the app (marked Draft or Cancelled until completed). Staff only read. Editing the checklist and rescheduling are on the website. Tenants open Inspection reports under My Tenancy: completed inspections only, read only, with the PDF.
- **Reviews of service providers (API 0.36.4).** A service provider's profile shows its rating (published reviews only, one decimal) and the published reviews with the provider's replies; reviewers appear as first name and initial ("Casey C."), an organisation's name, or "Former customer". A profile the API does not have (the bundled sample data) shows no section. Signed in, Report sends a reason (one open report per person and review). Write a review checks eligibility for the person's own enquiries (at least 14 days old and marked replied by the provider) and for each book's maintenance jobs (resolved or closed, assigned to the provider), offers only those, and otherwise says why not yet; a review is 1 to 5 stars and at least 20 characters, and waits for moderation ("Awaiting moderation"). Account, Reviews lists the reviews written (by the person and their organisations) with their status and any moderator's reason, and deletes them. For a service provider's members, Your work, Reviews of your business lists the published reviews with one reply each. In the inbox, a business enquiry can be marked replied. Moderation is on the website.
- **Offline.** The answers to listings and to the person's own account, saved properties, enquiries, viewings, applications, hourly bookings, tenancy (dues, payments, repairs, reports) and notifications are kept on the phone (the 80 most recent, in shared preferences; never contacts, inboxes, books or other people's details) and shown when the API cannot be reached, so the last results and the person's own activity stay readable, the account included after a restart. A banner over every screen says "You are offline" and, when something shown is this phone's copy, from when; Try again (and returning to the app) checks the API's `/healthz`. The copy is emptied at sign-out. Saving or removing a property is the only change held back: the heart changes, the person is told it waits on the phone, and it is sent when the API answers again (changing it back before then sends nothing; sign-out forgets it). Nothing else is queued: an enquiry, application, booking or any other change that cannot leave the phone fails with "Nothing was sent: try again when you are connected", and one sent without an answer in time says to check whether it went through.
- **Add to calendar (API 0.39.0 calendar files).** A confirmed appointment (customer or professional) and a confirmed hourly booking (customer or host) that have not ended offer Add to calendar. **iPhone:** the app downloads the API's `.ics` with the session (`/v1/me/appointments/{id}/calendar.ics`, `/v1/inbox/...`, `/v1/me/venue-bookings/...`, the host's), never a link with a token, and shows it in the system preview (`CalendarFiles` in `ios/Runner/AppDelegate.swift`), which offers to add it to Calendar; its fixed UID and rising SEQUENCE mean a reschedule or cancellation updates the same entry. **Android:** the phone's own new-event screen, filled in, through `MainActivity.kt` (no calendar permission); kept because Google Calendar on Android does not import `.ics` files, so the file would be less useful there. If either fails (no calendar app, offline), Google Calendar's add-event page opens in the browser. The iPhone path is compiled in CI but not tried on an iPhone.
- **Virus checks (API 0.41.0 malware scanning).** Off unless the server sets `MALWARE_SCANNER`; with it off nothing changes. Photo and signature uploads (maintenance, inspection, signature) can fail with `422 FILE_INFECTED` (the file, not saved) or `503 SCANNER_UNAVAILABLE` (the checker, not the file: try again later); `ApiClient` gives both in plain words (`lib/core/api/scan.dart`). Application files and ledger receipts carry `scan_status`: `PENDING` shows "Being checked for viruses…" with Check again (the apply screen also looks again every 5 seconds, for a minute), `INFECTED` shows "Removed…" and can be removed and replaced; absent, `CLEAN` and `LEGACY_UNSCANNED` look as before. The app opens neither kind of file, so `409 FILE_SCAN_PENDING` reads cannot happen in it, and the offline cache keeps JSON answers only, never file bytes. Onboarding documents, agreement PDF uploads, listing photos and logos are on the website only. The scanner-on states are tested with fakes, not against a real scanner.
- **Updated legal documents (API 0.43.0).** `/v1/me` lists `pending_legal_acceptances` (GLOBAL; users have no market of their own). While any wait, a banner above every screen says so, with Review and Later (Later hides it until the app starts again; nothing is ever blocked). Review opens Updated terms: for each document, its version, date and summary of changes, a DRAFT notice when the API sends `draft_notice: true`, the text from `GET /v1/legal/{kind}?version=&market=`, and Accept (`POST /v1/me/legal-acceptances`). The list refreshes on sign-in, on return to the app and after each acceptance, and is emptied on sign-out. `body_markdown` is untrusted: `LegalMarkdown` shows headings, paragraphs, quotes, lists, bold, italic and code as plain text, drops HTML tags and shows only the words of links. Every request sends `Accept-Language` from the phone's languages, with English last; only English exists, and the API falls back to it. The app had no terms or privacy links, and none were added. Sign-up sends `privacy_version` only, not `terms_version`: its checkbox names only the privacy notice, so the app does not record acceptance of terms it never showed.
- **New developments (API 0.44.0).** Public side only: New developments (`GET /v1/developments`, search and paging, from Home) and a project page (`GET /v1/developments/{market}/{slug}`): photos, status and completion, phases and unit types (a range, a "from" price, or "Price on request"), the YouTube tour (a poster until tapped, as for listings), investment highlights labelled "Stated by the developer, not advice" with the API's disclaimer, amenities, and the linked listings, which open the listing screen. A developer's directory profile lists their projects (`profile.projects` of `GET /v1/directory/developers/{slug}`). Enquiries go through `POST /v1/business-enquiries` with the `development` block (and `unit_type_id` from "Ask about…"), with no `recipient`; no contact details are ever shown. A project that is not public (a draft) says so plainly. Website links `/developments` and `/developments/{market}/{slug}` open these screens: the Android filter claims `/developments` and `/developments/`, and on iPhone the web's apple-app-site-association must list them. The developer's editor and the review queue are on the website.
- **Listing expiry (API 0.45.0).** My listings (Account, for people the dashboard says manage listings: `capabilities.manages_listings`) lists `GET /v1/me/listings` with each row's `expiry`: "Expires 4 Dec 2026", a badge "Expires in 6 days" / "Expires tomorrow" while `EXPIRING_SOON`, and "Expired on …" for `EXPIRED`; chips filter with `?expiry=EXPIRING_SOON|EXPIRED`. A listing (`GET /v1/me/listings/{id}`) shows the same state; an expired one says it is hidden from search and offers Relist (`POST …/relist`) only when `actions` has `relist`; a relist waiting for review says so. Editing stays on the website ("Edit on the website"). The 14/7/1-day reminders and the expired notice (`LISTING_EXPIRY`) and the review notices link `/agent/listings/{id}`, which now opens this screen (in-app and push); `/agent/listings/new` and the calendar still open the website.
- **Subscription and prices.** Subscription (Account) shows `GET /v1/me/subscriptions`: the listings plan with usage and its recorded payment, a paid renewal, what waits for payment with how to pay, the other services held (`extras`, API 0.70.0) and earlier ones, plus a direct owner's package quota (`GET /v1/me/package`). A waiting request can be withdrawn (`POST …/cancel`). Renewing a running plan raises an invoice to pay, so "Renew on the website" opens the website: the app never calls `POST …/renew`, a checkout or an invoice's `pay_url` (the user's decision: there is no paying in the app). Prices (`/pricing`) lists `GET /v1/pricing`, or the account's own `GET /v1/me/subscription-plans` when signed in. **Choosing a plan and paying open the website** ("Payment is on the website"): the app starts no checkout and has no in-app purchase (FR-041).
- **Adding and editing a listing.** My listings has Add (`POST /v1/me/listings`: who it is for when the person lists for several accounts, the country, a title) and each listing has "Edit details and photos": every content field of `PATCH /v1/me/listings/{id}` (only what changed is sent), features, the video link and the map pin (typed, or the phone's position on request). Photos go through upload intents (`POST /v1/media/upload-intents`, PUT, complete, then `{upload_intent_id}`; API 0.60.0) and fall back to the multipart upload where intents are not available; the session token is never sent to a storage address. Describe, make cover, remove. "Save and send for review" (`POST …/submit`) lists what is still missing. A short stay has Calendar and stay rules (`/availability`, `/stay-rules`); a type that can be let by the hour has Hire by the hour (`/hourly`: rate, lengths, opening hours, closed days, rules). Taxes and fees of hourly hire are set on the website and are kept when saving in the app.
- **Role verification.** Role verification (Account, and the dashboard's "Your applications") lists `GET /v1/me/onboarding`: each role's status, what is still missing and what the reviewer said. A role's form asks for the details the API says the role has (`GET /v1/onboarding/requirements`), with the city as a choice where the country has reference cities and typed where it has none; documents are uploaded (`POST …/documents`, PDF, JPEG or PNG up to 10 MB, a file or the camera), replaced, saved as a copy or removed; "Save and submit for review" (`POST …/submit`) shows what is missing beside each field and document. Documents are private to the person and the verification team.
- **Replies on property requests (API 0.46.0).** A signed-in customer's request (`GET /v1/me/property-requests/{id}`, which marks replies read) shows the conversation (`messages`, oldest first, the professional by their public name, the customer as "You"), "You'll see the agent's reply here." before the first reply, and a composer (2000 characters) only while `can_reply`: `POST /v1/me/property-requests/{id}/messages`. List rows show "New reply" for `unread_reply`. The professional's request screen has "Conversation with the customer" (`POST /v1/agent/property-requests/{id}/messages`, which answers with the updated request; a reply moves a new request to Contacted) above a separately boxed "Private notes" section, which never reaches the customer; a closed request (`can_reply` false) says "Reopen it to reply". Inbox rows show "Awaiting your reply" for `awaiting_reply`. Refusals (`400 VALIDATION_FAILED`, `409 REPLY_NOT_OPEN`, `409 REQUEST_CLOSED`) show the API's message. Reply and status notices (`REQUEST_UPDATE`, `/account/requests/{id}`) and customer replies (`NEW_LEAD`, `/agent/requests/{id}`) open these screens. Guests have no thread (email only). The thread adds no contact details.
- **Renewal invoices (API 0.47.0), read-only.** Invoices (Account, for direct owners and organisation owners and managers) lists `GET /v1/me/invoices` with number, plan, service period, total, balance, due date and status (Awaiting payment, Part paid, Paid, Overdue, Void, Disputed; the API's `status_label` when sent). An invoice (`GET /v1/me/invoices/{id}`) shows its lines, the tax line or "No tax for this market", "Sample tax rate (test data)" when `tax_is_sample`, totals, payments with their receipt numbers, credit notes and terms. There is no pay button and no payment link: `pay_url` is ignored and an unpaid invoice says "This invoice cannot be paid in the app." (store billing rules keep payment on the website). The API has no document or receipt endpoints (the website prints them from the JSON), so the app shows the same details from the JSON: `tax` (null without a tax rule), `payer.name`, and the service period to the day before the exclusive `service_to`. `pay_online` and `offline_instructions` are not shown either. Links to `/account/invoices…` and to the subscription page (`/account/subscription…`, which offers payment) open the invoices in the app.
- **Listing lifecycle (API 0.48.0).** A listing in My listings offers, only when `actions` lists them, Resume, Pause, Mark as sold, Mark as let and Close listing (`POST /v1/me/listings/{id}/resume|pause|mark-sold|mark-let|close`), each after a confirm dialog that says what happens (a pause keeps the package place and the 90 days keep running; sold, let and closed free the place). Paused, Sold, Let and Closed show their own badge and note; a paused listing still shows its expiry and reminders; sold, let and closed ones offer Relist when `actions` has `relist`. A resume after the period ended says to relist. List chips filter by `?status=PAUSED|SOLD|LET|CLOSED`. `409 LISTING_STATE_CONFLICT` asks to refresh; other refusals show the API message. The public listing page shows a Sold or Let banner for `closed_state` and hides contact, booking and applying.
- **Account security (API 0.50.0).** Account → Account Management → Password, email and devices: change the password with the current one (`POST /v1/me/password`; other devices are signed out, this phone stays signed in; a wrong current password shows under its field), signed-in devices (`GET /v1/me/sessions`, "This phone" marked) with Sign out per device (`DELETE /v1/me/sessions/{id}`; this phone uses the normal sign-out, which also removes its push token) and Sign out everywhere else (`POST /v1/me/sessions/revoke-others`), and change email (`POST /v1/me/email`: says a link was sent to the new address; the API answers the same for an address in use). The emailed link `/confirm-email-change?token=` opens the app (Android App Link; the website's `apple-app-site-association` must list the path for iOS) and confirms with `POST /v1/auth/email-change/confirm`, updating the signed-in account. The app sends `User-Agent: RightProperty365/<version> (Android|iOS)` so the device list names it.
- **Appointment availability (API 0.51.0).** Booking a viewing or a consultation on a listing asks `GET /v1/appointments/slots` (`type`, `listing_id`, `service_id`): when `configured`, the customer picks a day and one of its free starts, shown in the market zone ("Times are in Harare time.", as all appointment times in the app) and sent as `preferred_slot_utc`; a consultation may choose one of the professional's services (`service_id`), which asks for its times again. Not configured, or not reachable: the free date and time picker, as before. Viewing Appointments → Availability (`/availability`, also for `/agent/availability` links): on/off, working hours per weekday, dates with other hours, appointment length, break, earliest and furthest booking and the daily maximum (`GET`/`PUT /v1/me/appointment-settings`; refusals show per field), and the consultations offered (`/v1/me/consultation-services`: add, change, remove). Consultations are free: the app never sends a price and offers no paid consultation. Appointment cards and details show the booked service. Reminders (`APPOINTMENT_REMINDER`) open the appointment through the existing appointment links. The time zone is changed on the website.
- **Saved searches (API 0.52.0).** Search has "Save this search" (signed out: sign in first, then back): a name (a summary of the filters by default) and how often to alert (as soon as they appear, daily, weekly, off), `POST /v1/me/saved-searches` with the same query string the website stores (`q`, `deal`, `category` as `GET /v1/listings` takes them). Account → Saved searches lists them (`GET /v1/me/saved-searches`), changes the alerts and the name (`PATCH`), deletes after confirming, and opens a search with the filters the app has (a search saved on the website with price or other filters says those stay on the website). Alert notices linking `/account/saved-searches/{id}` open that search; `/account/saved-searches` opens the list. The emails' unsubscribe link stays on the website.
- **Featured and sponsored placements (API 0.53.0).** Listing cards, the listing page and screen readers show the placement badge from the public listing's `placement.label` ("Featured" or "Sponsored"; "Featured" for a featured listing without a placement, as the sample data). The listing page adds the disclosure line from the contract next to it: "Sponsored: the advertiser paid for this placement." / "Featured: the advertiser paid to show this listing first." (only with a placement). The home hero labels a slide with its placement, or "New" when no listing is featured. Granting and ending placements is an administrator task on the website.
- **Listing reports (API 0.54.0).** The listing page has "Report this listing" for anyone, signed in or not: one of seven reasons (fraud or a scam, misleading details or photos, already sold or let, wrong price, listed more than once, offensive content, something else) and a note of up to 1000 characters, required for "Something else", sent as `POST /v1/listings/{slug}/reports` (`202`). A listing no longer public says so; other refusals (for example the rate limit) show the API's message in the dialog. Moderation (dismiss, unpublish, warn) and the duplicate and spam flags are on the website only.
- **Download your data (API 0.55.0).** Account → Account Management → Download your data (also linked from Delete Account, and opened by `/account/data-export` notices): says what the copy holds, asks for one (`POST /v1/me/data-export`; once in 24 hours, `EXPORT_RECENT` says so), shows whether it is being prepared, ready until when and its size, expired or failed (`GET /v1/me/data-export`), and downloads the ZIP through the API with the sign-in token in the header (`GET /v1/me/data-export/download`), handing it to the phone's "save as" screen (file_picker). The file is never kept by the app, and no link to it is ever made.
- **Branches (API 0.57.0).** Managed listings (list and detail), leads (inbox row and lead page), ledger entries and team members show "Branch: …" when the API returns `branch: {id, name}` (a personal book's free-text branch is shown as written). A member pinned to a branch only gets their branch's items and the unbranched ones; lists show what the API returns, so an empty list is the normal empty state; when a membership in `GET /v1/me` has `branch_id` (API 0.61.1), the empty listings and enquiries lists add that other branches' items are not shown. Opening an item of another branch (`403 BRANCH_FORBIDDEN`, for example from a notice) shows "Another branch" with a plain explanation instead of a retry, and an action refused the same way shows the same wording. Creating, renaming and archiving branches, pinning members and tying listings are on the website only.
- **Personal time zone (API 0.62.0).** Account → Account Management → Time zone: "Market time (default)", "Use my device's time zone" or a searchable list of zones (the bundled tz database plus the link names the app resolves, such as Africa/Harare), each with its current time and UTC offset, saved with `PUT /v1/me/time-zone` (only the mode for the device's zone, which is read on the phone at display time). The setting comes with `time_zone` in `/v1/me` and the sign-in answers, and goes back to market time at sign-out. Every time goes through `ViewerTime` (lib/core/viewer_time.dart) or `MarketTime`: instants (messages, notices, history, sign-ins, signing, invitations, exports) in the chosen zone and named, "(London time)"; place-bound times (appointments, viewings, consultation slots, venue bookings, inspections with their new `time_zone`) in the place's zone with "(08:00 your time)" alongside when it differs, both dates across midnight; calendar dates never converted; listing expiry a market day; reports, "today" and day groupings stay in market time.
- **Appointments for professionals.** Viewing Appointments (Account, Your work, for professional accounts) is `GET /v1/inbox/appointments` from the start of today, grouped by day. The detail shows the customer's contact and offers exactly what the API's flags allow: confirm (or accept the customer's time), propose another time, it took place, no-show, cancel with a reason. `SLOT_TAKEN` and `INVALID_STATE` are said in plain words. Assigning appointments to a member is on the website.
- **Times.** Appointment times are shown in the market's time zone (`timezone`, for example Africa/Harare) and named, and a new time is picked in that zone and sent as UTC.
- **Working a lead.** Work it on a listing enquiry opens `GET /v1/agent/property-requests/{id}`: move the lead stage to one of `allowed_stages` (`PATCH`, nobody is emailed), add internal notes (never shown to the customer) and read the history.
- **Deleting the account.** Account, Settings, Account Management, Delete Account explains what deletion removes and keeps, asks for the password again and a confirmation, then calls `DELETE /v1/me`. On success the token and everything the phone kept are removed. `INVALID_PASSWORD` is shown on the field; `SOLE_OWNER` (the only owner of an organisation with members) and `ADMIN_ACCOUNT_CANNOT_SELF_DELETE` are explained. Name, email and password changes are on the website.
- **Platform administrators** cannot sign in to the app: the API answers `INVALID_CREDENTIALS` for them at the customer sign-in, and the message says that administrators sign in on the website.
- **Account emails never reveal whether an address is registered.** Registration, resend and reset screens say "if this address has an account", matching the API.
- **Money** is a decimal string with an ISO 4217 code, always shown with the code (`USD 385,000`). **Times** are sent to the API in UTC.
- **Motion.** Entrance animations (`Reveal`), the rotating hero, the stat count-up and outline transitions are switched off when the OS asks for reduced motion.
- **Accessibility.** 48dp touch targets, one spoken summary per card, headings marked for screen readers, photo alt text, and layouts that hold at 200% text size (there is a test for the form).
- **Repositories are interfaces.** Sample repositories are replaced by API implementations once listing and directory endpoints exist.

## What is built

- Home: photo hero with the featured listings rotating, search, stats, just listed, featured, for sale, to rent, commercial and land, explore by city, popular suburbs, directory entry points
- Search with deal, category and text filters
- Listing detail with photo, the agent and agency (linked to their profiles), and the request form
- Directories: hub, list per kind (service providers grouped by trade), profile with services, areas, agents and listings, and an enquiry form
- Sign-in, registration with role selection, account screen with roles and memberships, sign-out
- Enquiries Received (the newest 100, with each request's lead stage and who it is assigned to) for Independent Agents, Agency Principals, Solicitors, Landlords, Property Sellers and other professionals, showing the enquiries the API authorises them to see; Agency Principals and Administrators can assign them
- Teams: members and roles, invitations, accepting an invitation
- Leases: list, draft from the agency's own or a sample template (optionally with landlord stamps), edit, view the PDF, send for signing, cancel, delete
- Signing: documents to sign, guided signing over the PDF pages, Adopt your signature (type, draw, upload), Adopt your stamp (generated company stamp with a live preview), the emailed code and consent, decline; saved signature, initials and stamp
- Solicitors directory (empty until solicitor profiles exist)
- Email confirmation (by link or by pasting it, with resend) and password reset (request and set new password)
- Activity: My Enquiries with live status and history, My Viewings (cancel, propose a time, accept), requests sent from this phone, and saved properties
- Viewing Appointments for professionals (confirm, propose a time, completed, no-show, cancel) and working a lead (stage and internal notes)
- Account Management and Delete Account (`DELETE /v1/me`)
- Properties: properties with units, tenancies from draft to active to ended, rent schedules, receipts, waivers, statements and arrears, maintenance requests with providers and costs, inspections with findings, photos and reports; reviews of service providers (rating, writing, reporting, replying); My Tenancy with dues, payments, repairs and inspection reports for tenants
- Notifications: the in-app centre with unread badge, notification settings per type, push on this phone when asked for
- Books: per-currency cashbook totals, entries with filters, recording with a receipt, notes, reversing
- Light and dark themes, official launcher icon and splash screen

## Not built yet

These are required by the specification and come later:

- Website links opening the app automatically (App Links and Universal Links). See "Email links" above for what the website and Apple set-up still need.
- Agent replies inside the app (replies go by email, phone or WhatsApp), opening applicants' files in the app, and the application form builder (both on the website).
- A month calendar view for appointments (the list is an agenda by day), assigning appointments, business-enquiry status changes, listing management, and statistics per single listing (on the website).
- Team join requests and the team audit trail (the API has them; the website shows them).
- Uploaded-PDF agreements (other than leases), placing fields, and designing, copying and publishing lease templates: done on the website.
- Saving or sharing a PDF to the phone's files; the app shows PDFs on screen only.
- Website links opening the app without asking: the app side is done; the website's `/.well-known` files (with the release key fingerprint and the Apple Team ID) are not.

- Onboarding for professional roles (details and document upload) in the app; it exists in the API and on the website.
- There is no payment in the app, by design: subscriptions are recorded by Platform Administrators on the web
- Push on iPhone: the APNs key is in Firebase and the entitlement is in the project; it still needs a signed build to be tried on a device. Push on Android needs the API's service account before anything is sent.
- Photo galleries
- Real listing and directory data from the API
- Bundled Inter font (the platform sans is used), localisation
- Publishing to the stores: prepared in `docs/release` (signing from an uncommitted upload key, versioning, store text, screenshot list, a draft of the privacy answers); the uploads, the Apple set-up and the confirmed privacy answers are the owner's
- Multi-factor authentication (not implemented by the backend yet)

## Branches

| Branch | Purpose |
| --- | --- |
| `dev` | Integration branch. Feature branches merge here first. |
| `main` | Reviewed, release-ready code. |
| `production` | What is published to the stores. |

Remote: `origin` is `https://github.com/adminweighty/rightproperty365-mobile.git`.
