# Pulse

Pulse is an original social entertainment mobile app with a NestJS backend.
This repository is an MVP foundation for Android and iOS, with authentication,
profiles, discovery, posts, follows, realtime chat & messaging, and a secure
server-owned wallet ledger.

## Structure

- `backend/` - NestJS REST API, WebSocket gateway, Prisma/PostgreSQL data layer
- `mobile/` - Flutter Android/iOS application
- `docker-compose.yml` - local PostgreSQL and Redis services

## Prerequisites

- Node.js 20+
- Docker Desktop
- Flutter 3.24+
- PostgreSQL via Docker

## Local setup

```powershell
docker compose up -d
cd backend
Copy-Item .env.example .env
npm install
npm run prisma:generate
npm run prisma:migrate
npm run prisma:seed
npm run start:dev
```

The API runs at `http://localhost:3000`.

New registrations send a real email verification code, so fill in the SMTP settings in `backend/.env` before signing up (see Email Verification below).

## Test accounts

The seed creates 501 accounts:

- Main account: `nova@pulse.local` / `Pulse!123` (Woman; 250 coins and 6,500 diamonds seeded as an `ADJUSTMENT` diamond ledger entry that is explicitly not earnings)
- Second demo account: `kai@pulse.local` / `Pulse!123` (Man; 100 coins, 0 diamonds)
- Test accounts: `test001@pulse.test` through `test498@pulse.test` (shared password `Pulse!123`; `test001` has 0 coins)
- Economy admin account: `pulseadmin` / `Pulse!123` by default (`ADMIN_SEED_PASSWORD` overrides the password **before** seeding). It has `role = ADMIN` and unlocks **Profile → Economy admin dashboard**. Change `ADMIN_SEED_PASSWORD` (or the password) before using any shared or production database.
- Shared test password: `Pulse!123`
- Seeded accounts are marked email-verified, so they can sign in without SMTP configured. New registrations require SMTP credentials (see Email Verification below).

To regenerate or add test accounts safely:

```powershell
cd backend
npm run prisma:seed
```

## Mobile setup

```powershell
cd mobile
flutter pub get
flutter run
```

After schema changes, re-run the Prisma migration and seed:

```powershell
cd backend
npm run prisma:migrate
npm run prisma:seed
```

To build the web client:

```powershell
cd mobile
C:\src\flutter\bin\flutter.bat build web --release
```

## Email Verification

New registrations must verify a real email address before they receive a session. Pulse emails a 6-digit code through your SMTP provider (`nodemailer`, `backend/src/auth/email.service.ts`); the code is stored only as an HMAC hash (`backend/src/auth/auth.utils.ts`, `EmailVerificationCode` table) and expires after 10 minutes by default. Seeded accounts (`nova@pulse.local`, `test001`–`test498`) and every account that existed before the migration are grandfathered as verified, so they keep signing in.

### SMTP configuration

Add these to `backend/.env` (see `backend/.env.example`) and restart the API:

| Variable | Purpose |
| --- | --- |
| `SMTP_HOST` | SMTP server hostname (required) |
| `SMTP_PORT` | SMTP port, default `587` (use `465` with `SMTP_SECURE=true` when your provider requires implicit TLS) |
| `SMTP_SECURE` | `true` for implicit TLS (port 465), `false` for STARTTLS/plain (default `false`) |
| `SMTP_USER` / `SMTP_PASS` | SMTP credentials; authentication is used only when both are set |
| `SMTP_FROM` | From header, e.g. `Pulse <no-reply@yourdomain.com>` (required) |
| `SMTP_REPLY_TO` | Optional Reply-To header |
| `EMAIL_VERIFICATION_TTL_MINUTES` | Code lifetime, default `10` |
| `EMAIL_VERIFICATION_RESEND_COOLDOWN_SECONDS` | Minimum seconds between resends, default `60` |
| `EMAIL_VERIFICATION_MAX_ATTEMPTS` | Wrong-code attempts before the code is locked, default `5` |
| `PASSWORD_RESET_TTL_MINUTES` | Password reset code lifetime, default `10` (or `EMAIL_VERIFICATION_TTL_MINUTES` when set) |
| `PASSWORD_RESET_RESEND_COOLDOWN_SECONDS` | Minimum seconds between reset code resends, default `60` |
| `PASSWORD_RESET_MAX_ATTEMPTS` | Wrong reset-code attempts before lockout, default `5` |
| `EMAIL_CODE_SECRET` | Secret for code hashing (falls back to `JWT_ACCESS_SECRET`); set a long random value in production |

Provider examples:

- **Gmail**: `SMTP_HOST=smtp.gmail.com`, `SMTP_PORT=465`, `SMTP_SECURE=true`, `SMTP_USER=you@gmail.com`, `SMTP_PASS=<16-character app password>` (requires 2-step verification; a regular account password will not work).
- **SendGrid**: `SMTP_HOST=smtp.sendgrid.net`, `SMTP_PORT=587`, `SMTP_SECURE=false`, `SMTP_USER=apikey`, `SMTP_PASS=<SendGrid API key>`.
- **Brevo**: `SMTP_HOST=smtp-relay.brevo.com`, `SMTP_PORT=587`, `SMTP_SECURE=false`, `SMTP_USER=<Brevo login>`, `SMTP_PASS=<SMTP key>`.
- **Mailtrap sandbox (testing only)**: `SMTP_HOST=sandbox.smtp.mailtrap.io`, `SMTP_PORT=2520`, `SMTP_SECURE=false`, `SMTP_USER=<user>`, `SMTP_PASS=<password>`.
- **Local capture server** (development): any SMTP server on `127.0.0.1:1025` with no `SMTP_USER`/`SMTP_PASS`.

Honest limits:

- Until `SMTP_HOST` and `SMTP_FROM` are configured, `POST /api/auth/register`, `POST /api/auth/resend-verification` and `POST /api/auth/forgot-password` return `503` with `Email delivery is not configured. Set SMTP_HOST and SMTP_FROM (plus SMTP_USER and SMTP_PASS when your provider requires authentication) in backend/.env and restart the API.` No account is created, no reset code is stored and no code is faked.
- If the provider rejects or cannot be reached during registration, the new account is rolled back and the real error is returned. If a resend fails, the previous code stays valid and the UI shows the error.
- Codes are single-use: verifying deletes the code, marks `emailVerified`/`emailVerifiedAt`, and returns session tokens. Requesting a new code replaces the previous one and resets attempts.
- `POST /api/auth/register` no longer accepts phone-only sign-ups; a valid email address is required. Existing accounts keep their phone/username login.
- `GET /api/auth/me` returns `emailVerified` and `emailVerifiedAt` and never returns `passwordHash` or the verification record.

### Email verification flow (mobile)

- **Registration** (`onboarding_screen.dart` → `email_verification_screen.dart`): after **Continue**, the app shows **Verify email** with the destination address, the expiry sentence, six code boxes, a live resend countdown, **Resend code** and **Verify**. Wrong/expired codes show the server message inline and clear the boxes; resend confirms with `A new code was sent to <email>.`; a successful verification opens **Profile setup** and then the app shell.
- **Sign in** (`auth_screen.dart`): signing in with an unverified account shows **Verify email** for that account (using the server's `retryAfterSeconds` for the resend timer) and lands on the app shell after verification. The **New here? Create account** form on the same screen registers with email + password, emails a code, and verifies before signing in.
- The app never accepts a hard-coded or locally generated code; only codes verified by the API unlock the session.

### Email verification API

| Endpoint | Body | Result |
| --- | --- | --- |
| `POST /api/auth/register` | `{ fullName?, username, email, password, dateOfBirth?, phone?, gender?, country? }` | `201 { requiresEmailVerification: true, email, expiresInSeconds, resendAfterSeconds }`; sends the code and returns **no** tokens. `400` invalid email/password; `409` duplicate account (an unverified duplicate email gets a message to request a new code); `503` SMTP not configured |
| `POST /api/auth/login` | `{ identifier, password }` | `201 { accessToken, refreshToken }` for verified accounts. Unverified accounts get `403 { message, code: 'EMAIL_NOT_VERIFIED', email, retryAfterSeconds }` |
| `POST /api/auth/verify-email` | `{ email, code }` | `201 { accessToken, refreshToken, verified: true }`; marks the account verified and deletes the code. `400` malformed/wrong/expired/missing code (`Incorrect code. N attempts remaining.`, `Too many incorrect attempts. Request a new code.`); `409` already verified |
| `POST /api/auth/resend-verification` | `{ email }` | `201 { sent: true, email, expiresInSeconds, resendAfterSeconds }`; replaces the code (and resets attempts). `404` unknown email; `400` already verified; `429 { retryAfterSeconds }` within the cooldown; `503` SMTP not configured |

Migration `backend/prisma/migrations/20261224010000_email_verification` adds `User.emailVerified` (default `false`), `User.emailVerifiedAt`, and the `EmailVerificationCode` table, and marks every pre-existing account as verified.

## Password Recovery

The **Login** card now has a **Forgot password?** link, and every password entry in the app has an eye button that shows or hides the typed password: sign-in, create-account password + confirm password, the standalone **Sign Up** form (`onboarding_screen.dart`), the reset form's new password + confirm password, and **Account security → Change password** (current password + new password). Each field toggles independently.

### Recovery flow (mobile)

1. **Login → Forgot password?** (`auth_screen.dart` → `password_reset_screen.dart`). The email typed in the login identifier field is prefilled when it is a valid email address.
2. **Recover password** (`ForgotPasswordScreen`) asks for the account email, validates it locally and calls `POST /api/auth/forgot-password`. The server error (for example the SMTP `503` setup hint) is shown inline; the screen never pretends a code was sent.
3. **Reset password** (`ResetPasswordScreen`) collects the six-digit emailed code, a new password (at least 8 characters) and confirm password — each with its own eye button. It shows a live resend countdown, calls `POST /api/auth/forgot-password` for resends and respects server `retryAfterSeconds` cooldowns.
4. A successful `POST /api/auth/reset-password` consumes the code, updates the password, verifies the email, revokes all refresh tokens and returns to **Login** with the email prefilled and `Password reset. Sign in with your new password.` The user signs in with the new password; no session is created automatically.

### Recovery security and API

- Codes are six digits, stored only as a domain-separated HMAC hash (`PasswordResetCode`, `hashPasswordResetCode`), expire after 10 minutes by default, are single-use, allow 5 wrong attempts and obey the resend cooldown. Emails are sent by `EmailService.sendPasswordResetCode` through the same SMTP settings as verification.
- `POST /api/auth/forgot-password` returns the same generic `{ sent, email, expiresInSeconds, resendAfterSeconds }` response whether or not an account uses the email, and only sends mail when the account exists. A `429 { retryAfterSeconds }` is returned while a code was just sent for an existing account; this honest cooldown response can reveal that an account exists if the endpoint is probed again within the cooldown window. `503` is returned honestly when SMTP is not configured.
- `POST /api/auth/reset-password` requires `{ email, code, newPassword, confirmPassword? }`, rejects passwords shorter than 8 characters or mismatched confirm passwords, marks an unverified account's email as verified (the code proves mailbox ownership), revokes every active refresh token and never returns tokens.
- Migration `backend/prisma/migrations/20270101000000_password_reset` creates `PasswordResetCode`.

| Endpoint | Body | Result |
| --- | --- | --- |
| `POST /api/auth/forgot-password` | `{ email }` | `201 { sent: true, email, expiresInSeconds, resendAfterSeconds }`; sends a six-digit reset code only when the account exists. `400` invalid email; `429 { retryAfterSeconds }` during cooldown; `503` SMTP not configured or delivery failed |
| `POST /api/auth/reset-password` | `{ email, code, newPassword, confirmPassword? }` | `201 { reset: true }`; consumed code, new bcrypt hash, verified email, refresh tokens revoked. `400` invalid email/code, short or mismatched password, wrong/expired/locked code |

## User Profiles (Module 4)

- **Personal profile (Page 15, `Profile` tab / `profile_screen.dart`)**: shows
  avatar, cover photo, display name, username, age, gender, country/city,
  biography, interests, relationship status, relationship intentions, online
  status, verification badge, user rank, followers, following, and profile views.
  Actions: edit profile, manage gallery, refresh.
- **Profile gallery (Page 16, `profile_gallery_screen.dart`)**: upload photos and
  videos (from device gallery), delete items, set any photo as profile picture or
  cover picture, reorder items (move up/down), and set gallery visibility.
  Limits: 12 items total, photo <= 5 MB, video <= 12 MB. Supported formats:
  PNG/JPEG/WebP/GIF photos, MP4/WebM/MOV/OGG videos.
- **Edit profile (Page 17, `edit_profile_screen.dart`)**: edit name, username,
  biography, gender, birthday (day/month/year), country, city, interests,
  relationship status, and relationship intentions. Changes save to the backend
  and refresh the profile view.
- **Relationship status (Page 18, `relationship_status_screen.dart`)**: selectable
  statuses (`Single`, `Dating`, `In a Relationship`, `Engaged`, `Married`,
  `Prefer Not to Say`) and intentions (`Looking for Love`, `Looking for Friendship`,
  `Looking for a Serious Relationship`, `Looking for Marriage`,
  `Not Looking for a Relationship`), with independent public-visibility toggles
  for status and intention.
- **Public profile view (`user_profile_screen.dart`)**: opened from Discover/Search
  person sheets (?View profile?). Shows the same profile fields (respecting
  visibility), follow/unfollow, message, and gallery (locked when private or
  followers-only for non-followers). Viewing another user records a unique
  profile view.

### Profile behavior notes

- Gallery media is stored as base64 data URLs in PostgreSQL (`GalleryItem`); no
  external object-storage service is required for the MVP. The API JSON body limit
  is raised to 20 MB to support uploads.
- Video items are accepted and shown as honest placeholder tiles in the gallery
  (no in-app video playback package added).
- Profile views are unique per viewer/profile pair (`ProfileView`); viewing your
  own profile does not increment the count.
- Gallery visibility: `PUBLIC`, `FOLLOWERS` (only followers can see items), or
  `PRIVATE`. Relationship status and intention visibility are controlled
  separately by the owner.
- Rank is recomputed on profile/media changes (existing deterministic score).

### Profile API (all require `Authorization: Bearer <accessToken>`)

| Endpoint | Purpose |
| --- | --- |
| `GET /api/profile/options` | Profile options: genders, countries/cities, interests, relationship statuses/intentions, gallery visibilities, limits |
| `GET /api/profile/me` | Own profile (includes private fields, birthday, gallery, visibility flags) |
| `PATCH /api/profile/me` | Update own profile fields (name, username, bio, gender, birthday, country, city, interests, relationship fields) |
| `POST /api/profile/me/relationship` | Update relationship status/intent and their visibility |
| `GET /api/profile/me/gallery` | Own gallery + avatar/cover/visibility |
| `POST /api/profile/me/gallery` | Add gallery item (`{ type: "PHOTO"|"VIDEO", dataUrl }`) |
| `PATCH /api/profile/me/gallery/reorder` | Reorder gallery (`{ itemIds: [...] }`) |
| `PATCH /api/profile/me/gallery/privacy` | Set gallery visibility (`{ visibility }`) |
| `POST /api/profile/me/gallery/:id/avatar` | Set gallery photo as avatar |
| `POST /api/profile/me/gallery/:id/cover` | Set gallery photo as cover |
| `DELETE /api/profile/me/gallery/:id` | Delete gallery item |
| `GET /api/profile/users/:username` | Public profile view (records unique view; respects visibility) |

Legacy compatibility: `POST /api/users/me/profile` delegates to the same profile update service.

## Discovery & Matching (Module 3)

- **Discover hub** (`Discover` tab): dedicated discovery interface with scopes
  **Recommended**, **Global**, **Nearby**, **Popular** and **New members**, plus
  search and a filter sheet.
- **Discovery filters**: gender, age range, country, city, minimum user rank,
  interests, and *available now* (active in the last 5 minutes).
- **Quick Match**: choose gender, age range, country, city, relationship
  intention, minimum rank and availability, then press **Start Matching**.
  Pulse returns one available profile that fits. The result shows photo,
  name, username, age, country/city, rank tier, intentions, interests (shared
  ones highlighted) and match score, with **Send message**, **Voice call**,
  **Video call**, **Skip** and **Next user**.
- **Search users**: find people by username, country, city, age, gender or
  interests.
- **User rank (0–100)**: deterministic profile-completeness score — base 20,
  verified +15, avatar +15, bio ≥ 40 chars +10, up to 5 interests × 5, age +5,
  city +5, relationship intention +5. Tiers: Newcomer, Bronze (40+),
  Silver (60+), Gold (75+), Platinum (85+), Diamond (95+). Rank is recomputed
  whenever a profile is updated.
- **Availability**: accounts are "online" when `lastActiveAt` is within
  5 minutes. Activity is refreshed by sign-in, profile loads, discovery
  requests and Quick Match.
- **Calls**: Voice/Video buttons open a call screen that clearly states
  calling is not connected yet — Pulse has no media server, so no call is
  placed.

### Discovery API (all require `Authorization: Bearer <accessToken>`)

| Endpoint | Purpose |
| --- | --- |
| `GET /api/discovery/options` | Filter options: countries, cities, interests, genders, intents, rank tiers |
| `GET /api/discovery/people` | People list. `scope` = `recommended` \| `global` \| `nearby` \| `popular` \| `new`; filters: `search`, `gender`, `ageMin`, `ageMax`, `country`, `city`, `interests` (comma-separated), `minRank`, `maxDistanceKm`, `onlineOnly`, `intent`, `take`, `skip` |
| `GET /api/discovery/quick-match` | One random available match; same filters plus `exclude` (comma-separated user IDs already seen) |
| `GET /api/discovery/search` | Search by `username`, `country`, `city`, `age`, `gender`, `interests` |
| `POST /api/discovery/activity` | Refresh your own availability timestamp |

## Live Chat & Messaging (Module 5)

Realtime chat runs on the existing Socket.IO gateway (`backend/src/realtime/realtime.gateway.ts`), authenticated with the same JWT access token. Chat logic lives in `backend/src/chat/`, and the legacy `/api/conversations*` routes delegate to the same service.

- **Messages Dashboard (Page 19, `chat_screen.dart` / `Chat` tab)**: search conversations, people and messages; tabs with live counts for **All**, **Unread**, **New** (latest message is from the other person and arrived in the last 24 hours), **Online** and **Requests**; an **Online now** contacts strip; unread badges on the tab bar; long-press a conversation to mute, open info or delete it. **New chat** opens user search and starts a message request; **Requests** opens Page 21.
- **Private Chat (Page 20, `chat_thread_screen.dart` + `chat_composer.dart` / `chat_message_bubble.dart`)**: text, emoji picker, sticker packs, photos, videos, voice messages, files, message reactions, replies with a quote preview, delete for me / for everyone, copy text, read receipts (`Sent` / `Read`), typing indicators, online status / last seen, pending-request banners with Accept, Decline, Block, Report, and Withdraw for sent requests. Long-press a message for React, Copy, Reply, Translate / Show original, Delete and Report.
- **Chat Requests (Page 21, `chat_requests_screen.dart`)**: incoming and sent requests with Accept, Decline, Withdraw, Block sender and Report sender (optionally blocking at the same time).
- **Conversation Information (Page 22, `conversation_info_screen.dart`)**: view profile, search messages (jump to and highlight a match), media gallery with Photos / Videos / Voice / Files filters, mute notifications, automatic translation shortcut, block user, report user and delete conversation.
- **Automatic Translation (Page 23, `translation_settings_screen.dart`)**: detects each message's language, translates incoming messages into your preferred language, optionally translates outgoing messages into the other person's language, switch translation on/off, pick a preferred language from 26 options, and toggle **Show original** on any translated message. Messages translated on demand are cached on the message.
- **Realtime**: `ChatRealtime` (`mobile/lib/api/chat_socket.dart`) receives `chat:message`, `chat:message:updated`, `chat:typing`, `chat:read`, `chat:conversation`, `chat:conversation:removed` and `chat:presence` events, tracks unread totals for the tab badge and updates screens without manual refresh. Client emits `chat:join`, `chat:leave` and `chat:typing`.

### Chat behavior notes

- New conversations start as **message requests** until the recipient accepts; requesters can keep adding messages while waiting. Blocking removes the conversation from both inboxes.
- Attachments are stored as base64 data URLs in PostgreSQL (no object-storage service required). Limits: text 4,000 characters; photos up to 5 MB (PNG/JPEG/WebP/GIF); videos up to 12 MB (MP4/WebM/MOV/OGG/MKV); voice messages up to 8 MB / 5 minutes (recorded as WAV on web and AAC/M4A on native); files up to 10 MB.
- Video messages and video gallery items show an honest placeholder ("Video preview isn't available in the app yet") because no video-playback package is bundled.
- Saving/opening downloaded attachments works in the web build (Blob download or new tab); native builds show an honest "Saving attachments isn't supported on this device yet" message.
- Translation tries the configured network engines in order and falls back to the bundled offline phrasebook when network translation is unavailable; the engine status is shown on the translation settings screen.
- Voice recording needs microphone permission: Android `RECORD_AUDIO`, iOS `NSMicrophoneUsageDescription`.

### Chat API (all require `Authorization: Bearer <accessToken>`)

| Endpoint | Purpose |
| --- | --- |
| `GET /api/chat/options` | Static catalog: languages, sticker packs, reaction emojis, report reasons, limits |
| `GET /api/chat/dashboard` | Conversations, incoming/sent requests, online contacts, counts, translation settings; optional `q` search |
| `GET /api/chat/requests` | Incoming and outgoing message requests with counts |
| `GET /api/chat/translation/settings` | Preferred language, translation toggles, detected language, language list, engine status |
| `PATCH /api/chat/translation/settings` | Update `preferredLanguage`, `translationEnabled`, `translateOutgoing` |
| `POST /api/chat/conversations/with/:userId` | Get or create a conversation with a user (starts as a request) |
| `GET /api/chat/conversations/:id/messages` | Conversation summary, other user, messages, read timestamps, translation settings, `canSend` |
| `POST /api/chat/conversations/:id/messages` | Send a message (`type`: `TEXT`, `STICKER`, `IMAGE`, `VIDEO`, `AUDIO`, `FILE`; optional `replyToId`) |
| `POST /api/chat/conversations/:id/read` | Mark the conversation as read (updates read receipt) |
| `POST /api/chat/conversations/:id/typing` | Send a typing indicator |
| `GET /api/chat/conversations/:id/info` | Conversation info: member settings, media counts, translation settings, request state |
| `PATCH /api/chat/conversations/:id/settings` | Mute or unmute notifications |
| `DELETE /api/chat/conversations/:id` | Delete the conversation for you / withdraw a sent request |
| `GET /api/chat/conversations/:id/messages/search` | Search this conversation's messages (`q`) |
| `GET /api/chat/conversations/:id/media` | Shared media gallery, optional `type` filter |
| `POST /api/chat/conversations/:id/request/accept` | Accept an incoming message request |
| `POST /api/chat/conversations/:id/request/decline` | Decline an incoming message request |
| `POST /api/chat/conversations/:id/block` | Block the other user and remove the conversation |
| `POST /api/chat/conversations/:id/report` | Report the other user (optional `messageId`, `details`, `block`) |
| `POST /api/chat/messages/:id/reactions` | Toggle a reaction (`{ emoji }`) |
| `POST /api/chat/messages/:id/translate` | Translate a message on demand (optional `targetLanguage`) |
| `DELETE /api/chat/messages/:id?scope=me\|everyone` | Delete a message for yourself or for everyone |
| `POST/DELETE /api/chat/users/:userId/block` | Direct user block / unblock |
| `POST /api/chat/users/:userId/report` | Direct user report |

### Chat realtime events (Socket.IO, namespace `/`)

Handshake auth: `{ token: <accessToken> }`. Server emits `chat:ready`, `chat:error`, `chat:presence`, `chat:message`, `chat:message:updated`, `chat:typing`, `chat:read`, `chat:conversation`, `chat:conversation:removed`; client emits `chat:join`, `chat:leave`, `chat:typing`.

## Voice Calling (Module 6)

Voice calling reuses the authenticated Socket.IO gateway for call notifications and ICE relay signals, while the call lifecycle itself is an authenticated REST resource (`backend/src/calls/`): `CallsController` validates each transition and `CallsService` pushes `call:*` events to each participant's user room through `RealtimeGateway.emitToUser`. Audio flows peer-to-peer over WebRTC (`flutter_webrtc`, driven by `mobile/lib/api/call_manager.dart`), not through the server.

- **Voice Call Interface (Page 24, `voice_call_screen.dart`)**: the other person's profile picture, display name and username, live status (`Ringing…`, `Connecting…`, `Connected` with a green dot), a duration timer that only ticks while the call is really connected, and controls for microphone on/off, speaker on/off, **Cancel call** while ringing and **End call** once connected. Failures show the real reason inline instead of a fake connection. It lives in the global `CallOverlayHost` above the navigator, so an active call stays visible if the user changes pages.
- **Incoming Voice Call (Page 25, `incoming_voice_call_screen.dart`)**: the caller's photograph, display name, `@username`, "is calling you on Pulse", **Accept** and **Reject** buttons. Accept opens the microphone, builds the WebRTC answer and connects; Reject declines the call and tells the caller. The overlay can appear on any screen.
- **Voice Call History (Page 26, `call_history_screen.dart`, opened from the **Call history** button on the Chats tab app bar)**: incoming, outgoing and missed calls with an outcome pill (`Incoming · mm:ss`, `Outgoing · mm:ss`, `Missed`, `Declined`, `No answer`, `Cancelled`), the call date (`Today · 14:05`, `Yesterday · …`, older dates with the year when needed), counts on the **All** / **Missed** / **Incoming** / **Outgoing** filter chips, pull-to-refresh, and a **Return call** action on every row that starts a new call to that person. Filter buckets are mutually exclusive: Outgoing = calls you placed, Incoming = calls you received and answered, Missed = incoming calls you missed, declined or that the caller cancelled before you answered.
- **Entry points**: the **Voice call** button in a chat thread (`chat_thread_screen.dart`), the Quick Match result (`quick_match_screen.dart`) and the public profile (`user_profile_screen.dart`).

### Call behavior notes

- Backend rules: the callee must be online right now (`lastActiveAt` inside the online window), neither user may have blocked the other, and each user can have only one active call (a second incoming call is auto-declined for the caller). A ringing call becomes `MISSED` after `CALL_RING_TIMEOUT_MS` (default 35 s, accepted range 1–120 s). The caller hanging up while ringing records `CANCELLED`; the callee declining records `REJECTED`; an answered call records `ENDED` with the real duration in whole seconds.
- Offline cleanup: when a participant's socket disconnects, `CallsService.handleUserOffline` ends their active call (caller dropping while ringing → `CANCELLED` for the callee; callee dropping while ringing → `MISSED` for the caller; ongoing call → `ENDED` with the duration) and notifies the other participant.
- Signaling: the SDP offer/answer are relayed with `signalingSdp` (CRLF line endings, trailing CRLF) because libwebrtc rejects a final line that is not CRLF-terminated; the database stores the trimmed SDP. Trickled candidates go through `POST /api/calls/:callId/ice` → `call:ice`. Default ICE servers are Google's public STUN servers; override with `CALL_ICE_SERVERS` (JSON array of `{ urls, username?, credential? }`). Calls between symmetric-NAT networks on different networks need a TURN server configured there — without one the UI reports that the call could not connect instead of pretending it did.
- Controls: the mic toggle enables/disables the local audio track. The speaker toggle calls `Helper.setSpeakerphoneOn` on native platforms (ignored where the platform has no earpiece routing) and mutes/unmutes remote audio playback on web.
- Platform permissions: Android `INTERNET`, `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS`, `ACCESS_NETWORK_STATE`, `BLUETOOTH` (≤ API 30), `BLUETOOTH_CONNECT`; iOS `NSMicrophoneUsageDescription`. On web the browser prompts for microphone access when a call starts or is accepted, and autoplay rules may require the Accept / call-start gesture before remote audio plays.
- Honest limits: Module 6 covers voice calls only (video calling is added in Module 7 below on the same call stack); no call recording, voicemail or push notification for calls that arrive while the app is closed. When microphone permission is denied or audio capture fails, the call is not faked: the incoming screen stays ringing with an inline error (and the caller sees the ring timeout / decline), and outgoing calls report the failure and end.

### Calls API (all require `Authorization: Bearer <accessToken>`)

| Endpoint | Purpose |
| --- | --- |
| `GET /api/calls/options` | ICE servers, ring timeout in ms, call statuses and history filters |
| `GET /api/calls/history` | Voice call history for the current user; optional `filter` = `all` \| `missed` \| `incoming` \| `outgoing`; returns `calls` (newest first with `direction`, `isMissed`, `status`, `durationSeconds`, `startedAt`, `answeredAt`, `endedAt`, `otherUser`) and `counts` |
| `POST /api/calls` | Place a call: `{ calleeId, offer: { type: 'offer', sdp } }` (or flat `{ calleeId, offerSdp }`); returns the call, `ringTimeoutMs` and `iceServers` |
| `POST /api/calls/:callId/accept` | Callee accepts a ringing call with `{ answer: { type: 'answer', sdp } }` (or `answerSdp`); returns the call and `iceServers` |
| `POST /api/calls/:callId/reject` | Callee declines a ringing call |
| `POST /api/calls/:callId/end` | Caller cancels while ringing, or either participant ends an ongoing call |
| `POST /api/calls/:callId/ice` | Relay an ICE candidate to the other participant: `{ candidate }` or `{ candidate, sdpMid, sdpMLineIndex }` |

### Call realtime events (Socket.IO, namespace `/`)

Server emits `call:incoming` (to the callee: `{ call, ringTimeoutMs }`, where `call.offer` carries the SDP offer), `call:accepted` (to the caller: `{ call, answer }`), `call:ended` (to both participants: `{ call, reason, status }`) and `call:ice` (to the other participant: `{ callId, candidate, fromUserId }`). The client does not emit call events on the socket; every call action goes through the REST endpoints above, so signaling state stays consistent even if a socket reconnects.

## Video Calling (Module 7)

Video calling builds on the Module 6 call stack instead of duplicating it: the `Call` row now records a `kind` (`VOICE` or `VIDEO`, default `VOICE`), and the same authenticated REST lifecycle (`/api/calls/*`) and `call:*` Socket.IO events carry both kinds. A `VIDEO` offer/answer must include a video media line (`m=video`) and a `VOICE` offer/answer must not, so the UI never promises video that the peer connection cannot actually carry. Audio and camera video flow peer-to-peer over WebRTC (`flutter_webrtc`, driven by the same single `CallManager`), not through the server.

- **Video Call Interface (Page 27, `video_call_screen.dart`)**: full-screen remote camera once a real remote video track arrives (with an honest profile/status placeholder until then), a draggable picture-in-picture self-preview tile (mirrored for front cameras, showing `Camera off` / `Starting camera…` when there is no preview), top pills for `Video call · <name>` and the live status/duration, and five controls: camera on/off, microphone on/off, **Flip camera**, speaker on/off, and **Cancel call** while ringing / **End call** once connected. Camera and mic toggles touch only their own track kind, so muting the mic never freezes the camera (and vice versa). Inline notices report real failures; terminal states read `Video call ended`, `Video call declined`, `Video call cancelled`, `Missed video call` and `Video call failed`.
- **Incoming Video Call (Page 28, `incoming_video_call_screen.dart`)**: caller avatar, display name, `@username`, "is video calling you on Pulse", **Decline video call** and **Accept video call** buttons, and a note that accepting opens the camera and microphone. No camera or microphone is opened until Accept; accepting negotiates a video SDP answer and connects. Declining tells the caller, and a caller cancelling while ringing shows as missed on the callee.
- **Video Call History (Page 29, `video_call_history_screen.dart` → `CallHistoryScreen(kind: 'video')`, opened from the **Video call history** button on the Chats tab app bar)**: incoming, outgoing and missed video calls with outcome pills (`Incoming video · mm:ss`, `Outgoing video · mm:ss`, `Missed video call`, `Video call declined`, `Video call failed`, `Incoming video call`, …), the call date, filter chips with counts scoped to video calls only, pull-to-refresh, and a **Video call** action on each row that places a new video call to that person. Voice history stays voice-only and video history stays video-only.
- **Entry points**: the **Video call** button in a chat thread app bar (`chat_thread_screen.dart`), the Quick Match result (`quick_match_screen.dart`), the public profile (`user_profile_screen.dart`) and each row of Video Call History; **Video call history** is reached from the Chats tab app bar (`main_shell.dart`).

### Video call behavior notes

- Kind rules: `POST /api/calls` accepts `kind` = `VOICE` (default) or `VIDEO`; anything else is rejected. Video offers/answers must contain `m=video`, voice offers/answers must not (a mismatched answer is rejected and the call keeps ringing). `GET /api/calls/history` accepts `kind` = `all` \| `voice` \| `video` (default `all`; unknown values fall back to `all`) and computes chip counts within that kind. The one-active-call rule, online/block checks, ring timeout, offline cleanup and busy/decline/cancel behavior are shared across both kinds.
- Signaling and media: video offers request audio and video; the same `call:*` events, `call:ice` trickle and `signalingSdp` CRLF normalization apply. The remote renderer is created only after a real remote track arrives; media attach is serialized and guarded by a generation token so stale async attaches from a previous call cannot leak renderers or streams. The self-preview is muted on web and never plays local audio.
- Camera switching: on native Android/iOS `Helper.switchCamera` flips the active video track; on web the next `videoinput` device is opened, swapped into the video sender with `replaceTrack`, and the self-preview is rebuilt with the new track (mirrored only for front-facing labels). When only one camera exists the UI shows `No other camera was found on this device.` instead of pretending it switched.
- Controls & layout: camera/mic toggles affect only `getVideoTracks()` / `getAudioTracks()`; the speaker toggle uses `Helper.setSpeakerphoneOn` on native and mutes the remote renderer on web. The PiP preview is draggable (clamped above the controls), remote video uses cover fit, and the duration timer only ticks while the call is really connected.
- Platform permissions: Android `CAMERA` plus the existing `RECORD_AUDIO`, `INTERNET`, audio-setting and Bluetooth permissions; iOS `NSCameraUsageDescription` and `NSMicrophoneUsageDescription`. On web the browser prompts for camera and microphone when a video call starts or is accepted; missing cameras, busy devices and permission errors are reported inline.
- Honest limits: no call recording, voicemail or push notification for calls that arrive while the app is closed; no virtual background or screen sharing; web camera switching depends on the browser exposing a second `videoinput` device. When camera/microphone access is denied or unavailable the call is not faked: the incoming screen stays ringing with an inline error (and the caller sees the decline or timeout), and outgoing calls report the failure and end. TURN is still required for video across symmetric NATs (same `CALL_ICE_SERVERS`).

### Calls API additions (Module 7)

| Change | Purpose |
| --- | --- |
| `Call.kind` | New column (`VOICE` default, `VIDEO`), migration `20261224000000_video_calling`; returned as `kind` on every shaped call |
| `GET /api/calls/options` | Now also returns `kinds` (`VOICE`, `VIDEO`) and `kindFilters` (`all`, `voice`, `video`) |
| `GET /api/calls/history` | Optional `kind` = `voice` \| `video` \| `all` scopes rows and `counts` to that kind; response includes `kind` |
| `POST /api/calls` | Accepts optional `kind`: `VOICE` (default) or `VIDEO`; a video call requires a video media line in the offer |
| `POST /api/calls/:callId/accept` | The answer must match the call's kind (a video answer requires `m=video`; a voice answer must not include video) |

### Video call realtime events (Socket.IO, namespace `/`)

No new event names: the existing `call:incoming`, `call:accepted`, `call:ended` and `call:ice` events carry the shaped call with `kind`, so the client picks the incoming video screen / video call interface from the same events, and `call:ended` refreshes both voice and video history automatically.

## Social Community (Module 8)

Module 8 turns the Feed tab into the community timeline and adds the create, post details, comments and follow-list screens. Everything is backed by authenticated REST endpoints under `/api/social/*` and Postgres (`20261225055136_social_community` migration); screens show real API results and real errors instead of faking success, and the previous convenience routes (`GET /api/feed`, `POST /api/posts`, old like/comment/follow handlers) keep working.

- **Social Feed (Page 30, `feed_screen.dart`)**: timeline scopes as chips - `Recommended`, `Following`, `New` and `Trending` - with pull-to-refresh, infinite pagination (20 per page) and real loading, error/retry and empty states. Hashtag pills open a hashtag-filtered feed (`FeedScreen(tag: ...)`), tapping an author opens their profile, and a **Create post** floating button opens Page 31. Each `SocialPostCard` shows the author, audience pill for non-public posts, rank badge, text, photo/video media with captions, hashtags, counts and actions: like/unlike, comment, share (copies the API's real share text to the clipboard), save/unsave and a report sheet.
- **Create Post (Page 31, `create_post_screen.dart`)**: text (up to 2000 characters), add photos or videos from the device with per-attachment captions, add explicit hashtags (hashtags typed in text or captions are detected automatically), choose the audience (`Everyone`, `Followers`, `Only me`) and publish. Enforces the real server limits client-side with clear messages and surfaces actual publish errors. Photo picking downscales to 1600px/quality 85; files are sent as base64 data URLs.
- **Post Details (Page 32, `post_details_screen.dart`)**: one post with fresh counts and viewer state, like/unlike, save/unsave, share, a **Report post** bottom sheet (reason from `/api/social/options`, optional details; own posts cannot be reported) and a comments preview. **Open comments** / **Write a comment** opens Page 33; hashtags open the tag feed; the author opens their profile.
- **Comments (Page 33, `comments_screen.dart`)**: top-level comment threads with nested replies, a composer that switches to reply mode (`Replying to @username`), comment like/unlike, and deleting your own comments after confirmation. Deleted comments become tombstones (`This comment was deleted`) while their replies stay readable. Supports pull-to-refresh and **Load more comments** pagination.
- **Followers & Following (Page 34, `follow_list_screen.dart`)**: opened from the **Followers** / **Following** stats on `ProfileScreen` (own account, `userId: 'me'`) and on public profiles (`UserProfileScreen`). Two tabs (`Followers`, `Following`), search with debounce, paginated lists, **Follow** / **Following** toggle buttons, and **Remove** on your own followers list with a confirmation dialog. Tapping a row opens that account's profile.
- **Shared widgets (`widgets/social_widgets.dart`)**: `SocialPostCard`, `SocialAvatar`, `SocialMediaGrid`, `ReportPostSheet`, hashtag/audience pills, `socialRelativeTime`, hashtag helpers and `socialInt`.

### Social Community behavior notes

- **Audiences & visibility**: `POST /api/social/posts` accepts `audience` = `PUBLIC` (default), `FOLLOWERS` or `PRIVATE`. Public posts are visible to everyone (unless blocked); `FOLLOWERS` posts are visible to the author and users who follow the author; `PRIVATE` posts only to the author. Block relationships hide the other user's posts in both directions; a hidden, private or blocked post returns 404 on `GET /api/social/posts/:postId`.
- **Feeds**: `GET /api/social/feed` accepts `scope` = `recommended` (default), `following`, `new` or `trending`, optional `tag` (with or without `#`), `take` (default 20, max 50) and `skip`. `following` returns posts from the viewer and the people they follow; `new` is reverse chronological; `recommended` scores posts by engagement, freshness and shared interests; `trending` considers posts from the last 7 days with engagement, weighted by recency. A `tag` restricts any scope to posts carrying that hashtag. Unknown scope or invalid tag returns 400. Responses are `{ scope, tag, take, skip, total, hasMore, items }`.
- **Post shape**: each post exposes `id`, `authorId`, `text`, `audience`, `audienceLabel` (`Everyone` / `Followers` / `Only me`), lowercase `hashtags` without `#`, `media` (`[{ id, type: 'PHOTO' | 'VIDEO', url, caption }]`), legacy `mediaUrls`, `createdAt`, `updatedAt`, `author` (`id`, `username`, `displayName`, `avatarUrl`, `isVerified`, `rank`, `rankTier`, `isOnline`), `likeCount`, `commentCount`, `shareCount`, `saveCount`, `likedByViewer`, `savedByViewer`, `isOwnPost` and `isFollowingAuthor`.
- **Limits & validation**: post text max 2000 characters, caption max 200, max 6 attachments per post, photo max 5 MB, video max 12 MB, combined decoded attachments max 14 MB per post, max 10 hashtags, hashtag tokens `[A-Za-z0-9_]{1,30}` (case-insensitive, stored lowercase). A post needs non-empty text or at least one attachment. Explicit hashtags are merged with hashtags found in post text and captions, without duplicates.
- **Media storage honesty**: uploaded photos/videos are stored as base64 data URLs in `PostMedia` rows with optional captions (JSON body limit is 20 MB, hence the 14 MB combined cap after base64 expansion). Legacy `mediaUrls` arrays are still accepted and exposed; their item type is inferred from the URL. Photos render in the app. There is no in-app video playback yet, so videos render an honest `Video` placeholder tile rather than pretending to play; the attachment and its caption are still stored and validated.
- **Likes, saves, shares, reports**: like/save endpoints are idempotent toggles returning the updated counts. Saved posts are listed newest-save-first at `GET /api/social/posts/saved`. Sharing records a real share, increments `shareCount` and returns `shareText` for the clipboard. Reporting requires a valid reason from `options.reportReasons`; reporting your own post returns 400, and a second open report for the same post by the same user returns 409. Submitting a report creates a real `Report` row with status `OPEN`.
- **Comments**: lists return top-level threads (paged by `take`/`skip`) each with its nested `replies`. Creating a comment accepts optional `parentId`; replies to a missing comment, a comment on another post or a deleted comment are rejected. Deleting is soft (`deletedAt`): the rendered tombstone has `text: ''`, `isDeleted: true`, `likeCount: 0`, `likedByViewer: false` and `canDelete: false` (the comment's original author info stays attached), the comment cannot be liked or replied to, and existing replies remain readable. Only your own comments can be deleted (403 otherwise). Deleted comments are still counted in the database's `commentCount` and top-level `total` metadata.
- **Follow lists**: `:userId` accepts a user id or `me` (the signed-in user). Lists are paginated (`take` default 30, max 50, `skip`), searchable with `q` (username/display name), and include `isSelf`, `isFollowing` (viewer follows this person), `followsViewer`, `followedAt` and `counts: { followers, following }`. Following returns 201 `{ userId, following: true, followersCount }`; unfollowing is idempotent. Removing a follower is only allowed on your own follow list (`userId` must be `me` or the signed-in user), returns 403 otherwise and 404 if the user is not actually a follower.
- **Mobile wiring**: `PulseApi` has `getSocialOptions`, `getSocialFeed`, `createSocialPost`, `getPost`, `setPostLiked`, `setPostSaved`, `getSavedPosts`, `sharePost`, `reportPost`, `getComments`, `addComment`, `setCommentLiked`, `deleteComment`, `getFollowers`, `getFollowing`, `setFollowing` and `removeFollower`; existing API methods used by other modules are untouched.

### Social Community API (all require `Authorization: Bearer <accessToken>`)

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/api/social/options` | Audiences, feed scopes, report reasons and upload limits |
| `GET` | `/api/social/feed` | Timeline by `scope`, optional `tag`, `take`, `skip` |
| `POST` | `/api/social/posts` | Create a post with text, media, hashtags and audience |
| `GET` | `/api/social/posts/saved` | Posts the signed-in user saved (newest save first) |
| `GET` | `/api/social/posts/:postId` | One post with fresh counts and viewer state |
| `POST` / `DELETE` | `/api/social/posts/:postId/like` | Like or unlike a post |
| `POST` / `DELETE` | `/api/social/posts/:postId/save` | Save or unsave a post |
| `POST` | `/api/social/posts/:postId/share` | Record a share and return share text |
| `POST` | `/api/social/posts/:postId/report` | Report a post (`reason`, optional `details`) |
| `GET` | `/api/social/posts/:postId/comments` | Paged top-level comment threads with replies |
| `POST` | `/api/social/posts/:postId/comments` | Add a comment, or a reply with `parentId` |
| `POST` / `DELETE` | `/api/social/comments/:commentId/like` | Like or unlike a comment |
| `DELETE` | `/api/social/comments/:commentId` | Soft-delete your own comment |
| `GET` | `/api/social/users/:userId/followers` | Followers of a user (`me` or id), with `q`, `take`, `skip` |
| `GET` | `/api/social/users/:userId/following` | Accounts a user follows (`me` or id), with `q`, `take`, `skip` |
| `POST` / `DELETE` | `/api/social/users/:userId/follow` | Follow or unfollow a user |
| `DELETE` | `/api/social/users/:userId/followers/:followerId` | Remove a follower from your own list |

### Schema & legacy routes

- New Prisma models `PostMedia`, `PostSave` (unique per post + user) and `CommentLike` (unique per comment + user); `Post` gains `audience`, `hashtags` and `shareCount`; `Comment` gains `author`, `parentId`/`replies` and soft-delete `deletedAt`; `Report` can reference a `postId`.
- Legacy routes kept for compatibility: `GET /api/discover`, `GET /api/feed` (raw post list), `POST /api/posts` (now delegates to the Module 8 create-post handler), `POST /api/posts/:postId/like`, `POST /api/posts/:postId/comments`, `POST/DELETE /api/users/:userId/follow` and the profile/gallery/conversation routes in the same controller.

## Module 9 — Virtual Gifts (Mobile + Backend)

Pages 35–38 are implemented as real, API-backed flows (no fake success states).

| Page | Flutter screen | What it does |
| --- | --- | --- |
| 35. Gift Store | `mobile/lib/screens/gift_store_screen.dart` | Browse the TikTok LIVE gift catalogue by category (Popular, Love & hearts, Animals, Fantasy & space, Luxury, Fan Club) with real TikTok gift icons, exact coin prices cheapest → most expensive, verification badges, search, and your coin balance. |
| 36. Send Gift | `mobile/lib/screens/send_gift_screen.dart` | Select a recipient (people you follow or user search), search/filter gifts, choose a gift, see the gift price and your balance, confirm the transaction, then send. Real balance/insufficient-funds/validation errors are shown inline; gifts with unverified prices cannot be selected. |
| 37. Received Gifts | `mobile/lib/screens/received_gifts_screen.dart` | Gift collection showing received gifts with sender, real gift icon, coin value, date, and a "Send a gift back" action. |
| 38. Gift History | `mobile/lib/screens/gift_history_screen.dart` | Sent/Received gift tabs plus a Transactions tab (sent gifts, received gifts, coin purchases) backed by wallet ledger records, with real gift icons. |

Navigation: Profile → **Gift store / Gift history / Received gifts**; another member's profile → **Send gift** (preselects the recipient).

### TikTok LIVE gift catalogue

`backend/src/gifts/gifts.constants.ts` is the single source of truth for the catalogue (the API is authoritative, so prices cannot be tampered with by the client). It is no longer a placeholder list: gift names, coin prices, real icon assets and categories mirror TikTok LIVE.

- **Included gifts (49):** Rose, Heart Me, GG, Ice Cream Cone, Finger Heart, Perfume, Doughnut, Confetti, Sunglasses, Corgi, Money Gun, Galaxy, **Drama Queen**, **Lion**, Go Popular, Super Popular, Rosa, Paper Crane, Hand Heart, Love Balloon, **Swan**, Whale Diving, Leon the Kitten, Leopard, Gorilla, Sam the Whale, Leon and Lion, **Baby Lion**, **Rocket**, Meteor Shower, Future City, Interstellar, Falcon, Rosa Nebula, Castle Fantasy, Phoenix, Dragon Flame, Thunder Falcon, Fire Phoenix, Pegasus, Little Crown, Train, Disco ball, Motorcycle, Private Jet, Flying Jets, Sports Car, Diamond flight and Yacht.
- **Excluded:** TikTok-branded gifts (`TikTok`, `TikTok Universe`, `TikTok Universe+`, `TikTok Stars`, `TikTok Wonderland`) and their icons were removed from the catalogue. Tests enforce that no gift name matches `TikTok`.
- **Ordering:** verified gifts are returned cheapest → most expensive (ties by name); unverified gifts are always placed at the end so unconfirmed prices never mix into the verified price order.
- **Verification:** every gift records `verified`, `verificationStatus` (`verified` / `conflicting` / `retired` / `unlisted`), `verificationNote`, and the public `sources` checked. Verified prices are cross-checked on at least two current public catalogues (Livecade live gift list, TokConnect, GetLikes, ScrollPlay, TikPlay, BeetGames, RevenueLab). TikTok has no official public price API, prices vary by region, and the coin count in the TikTok app is always final — so future changes should be re-checked against current trackers.
- **Flagged instead of guessed:** **Baby Lion** has no confirmed price or icon (`priceCoins: null`, `unlisted`); **Rocket** has conflicting prices (5 coins in current live catalogues vs 15,000/20,000 in other trackers, `conflicting`); **Drama Queen** is missing from current live catalogues and marked retired at its last widely reported 5,000 coins. Flagged gifts are shown in the catalogue with an "Unverified" badge and explanation in the app, and the backend refuses to send them (`400`) until their price is verified.
- **Icons & animations:** real TikTok gift icons are bundled in `mobile/assets/gifts/<code>.webp` (47 files; Baby Lion and Drama Queen have no verified official icon and fall back to their emoji with an Unverified badge). The Money Gun icon is Pulse-branded (Pulse wordmark on the gun and a pulse-line symbol on the banknote instead of TikTok branding). `animated: true` marks gifts priced 100+ coins, which get a full-screen animated effect in live rooms (Module 10A). `priceCoins` is never guessed.
- **Updating for new TikTok gifts:** add/edit the entry in `RAW_GIFTS` in `backend/src/gifts/gifts.constants.ts`, cross-check the price on two current public catalogues (or set `verified: false` plus a note), drop the icon into `mobile/assets/gifts/<code>.webp` and set `icon`, then run `npm test` in `backend/` (tests enforce ordering, required gifts, verification metadata and that bundled icon files exist).

### Gift APIs (JWT, `/api`)

| Method | Endpoint | Notes |
| --- | --- | --- |
| `GET` | `/api/gifts/catalog?category=&q=` | Catalogue metadata + categories + sorted items. Optional category filter (`popular`, `love`, `animals`, `fantasy`, `luxury`, `fanclub`) and case-insensitive search (`q`, matches names, category labels and descriptions; every word must match). Returns `version`, `checkedAt`, `priceSourceNote`, `references`, `verifiedCount`, `unverifiedCount`, `total`, `count`, `query`, `sort: "price_asc"`. |
| `GET` | `/api/gifts/balance` | Current coin balance (creates a wallet record on first access). |
| `POST` | `/api/gifts/send` | Send a gift: `{ recipientId, giftCode }` (plus optional `liveRoomId` for Module 10A live rooms). Atomically debits sender / credits recipient by the gift's exact TikTok coin price, writes `GIFT_SENT` + `GIFT_RECEIVED` ledger entries, and returns the new sender balance. Rejects self-send, missing recipient/gift, unverified-price gifts, and insufficient coins. |
| `GET` | `/api/gifts/received?take=&skip=` | Gifts received by the signed-in user (sender, gift with icon/price/animation metadata, date). |
| `GET` | `/api/gifts/history?type=all|sent|received&take=&skip=` | Sent/received gift history with counts and balance. |
| `GET` | `/api/wallet/transactions?type=ALL|COIN_PURCHASE|GIFT_SENT|GIFT_RECEIVED|REWARD|REFUND|CALL_CHARGE&take=&skip=` | Unified wallet transactions (ledger entries plus unpaid coin-purchase rows). See Module 10 — Coins & Wallet below. |

### Schema

- Prisma model `GiftSend` (sender, recipient, gift code/name/category/emoji/price, animated, createdAt) with indexes for recipient/sender history; migration `20261226023031_virtual_gifts`. Icon and verification metadata are looked up from the authoritative catalogue by `giftCode` when sends are returned, so historical sends display real icons without duplicating the catalogue in the database.
- Gift catalogue is server-owned (`backend/src/gifts/gifts.constants.ts`) and sorted/validated server-side; client requests only send a `giftCode` and the server resolves the coin price.
- Coin movement is transactional: wallet debit/credit + `GiftSend` + paired `LedgerEntry` rows (`GIFT_SENT` / `GIFT_RECEIVED`) are committed together.


## Module 10A — LIVE Rooms & Live Gifts (Backend + Mobile)

> The LIVE module was originally delivered as Module 10. It is labelled 10A here because the newer Module 10 is **Coins & Wallet** (see the next section).

TikTok-style LIVE rooms with real-time gift animations for everyone watching.

### Backend APIs (JWT, `/api`)

| Method | Endpoint | Notes |
| --- | --- | --- |
| `GET` | `/api/live/rooms?status=live|ended|all` | Browse LIVE rooms (default `live`) newest first with host, live viewer count, category and total gift coins received. Also returns `categories` and `liveCount`. |
| `POST` | `/api/live/rooms` | Go live: `{ title, category? }`. Title is 3–80 characters; category is one of `Chat`, `Music`, `Gaming`, `Dance`, `Lifestyle`, `Other` (default `Chat`). A host can only have one active room at a time. |
| `GET` | `/api/live/rooms/:id` | Room details (live or ended) with gift coin total. |
| `POST` | `/api/live/rooms/:id/end` | Host ends the room; broadcasts `live:ended` to viewers. Idempotent for rooms that already ended. |
| `POST` | `/api/gifts/send` | Accepts optional `liveRoomId`. The room must be LIVE and the recipient must be its host; after the coin transaction commits, `live:gift` is broadcast to everyone in `live:<roomId>`. |

### Socket.IO events

Connect to the existing gateway with the access token (same as chat). `live:join` validates the room is LIVE and joins `live:<roomId>`; `live:leave` (or disconnecting) leaves it.

| Direction | Event | Payload |
| --- | --- | --- |
| Client → server | `live:join` | `{ roomId }` → ack `{ ok, roomId, viewerCount }` or `{ ok: false, error }` |
| Client → server | `live:leave` | `{ roomId }` |
| Server → room | `live:viewers` | `{ roomId, viewerCount }` whenever a viewer joins or leaves |
| Server → room | `live:gift` | `{ roomId, sendId, gift, sender, recipient, createdAt }` — emitted only after the coin debit/credit transaction commits |
| Server → room | `live:ended` | `{ roomId, endedAt }` when the host ends the stream |

### Schema

- Prisma model `LiveRoom` (host, title, category, `LiveRoomStatus` LIVE/ENDED, startedAt, endedAt) plus nullable `GiftSend.liveRoomId` (indexed, `onDelete: SetNull`) so gift history can be tied to a live room and room coin totals are computed from real sends; migration `20261227045216_live_rooms`.
- Viewer counts are real in-memory Socket.IO room sizes exposed by `RealtimeGateway.liveRoomCount`.

### Mobile screens

| Screen | Flutter file | What it does |
| --- | --- | --- |
| LIVE rooms | `mobile/lib/screens/live_rooms_screen.dart` | Browse live rooms (pull to refresh + 12s polling, category filter chips), see real viewer counts, elapsed time and coins received. **Go LIVE** creates a real room via `POST /api/live/rooms` (title + category); if you already have an active room the button returns to it. Reachable from the Feed top-bar LIVE icon and Profile → **LIVE rooms & go live**. |
| LIVE room | `mobile/lib/screens/live_room_screen.dart` | Joins `live:<roomId>` over Socket.IO (auto re-joins after reconnect via `ChatRealtime`). Shows host, title, category, elapsed timer, real viewer count and a live gift ticker. Hosts get **End LIVE** (`POST /api/live/rooms/:id/end`); viewers get **Send a gift**. When a room ends, everyone sees the ended summary card. |
| Live gift sheet | `mobile/lib/screens/live_gift_sheet.dart` | TikTok gift catalogue bottom sheet: search, categories, real icons, exact coin prices cheapest first and your real coin balance. Verified gifts confirm and send with `liveRoomId`; unverified-price gifts are dimmed and explain why sending is disabled. Errors (insufficient coins, room ended, network) are shown inline with no fake success. |
| Gift animation overlay | `mobile/lib/widgets/live_widgets.dart` | `LiveGiftEffect` plays for every viewer and the sender on `live:gift` (queued so rapid gifts don't overwrite each other): pop-in gift icon, sender + gift name + coin value and glow. Gifts priced 100+ coins get the full-screen animated treatment with particle burst, rings and rotating icon. Sender-side duplicate events are de-duplicated by `sendId`. |
| Realtime client | `mobile/lib/api/chat_socket.dart` | `ChatRealtime` exposes `liveGifts`, `liveViewers`, `liveEnded`, `joinLiveRoom` (acknowledged with timeout), `leaveLiveRoom`, and re-subscribes to joined live rooms on reconnect. `PulseApi` adds `getLiveRooms`, `createLiveRoom`, `getLiveRoom`, `endLiveRoom`; `sendGift` accepts `liveRoomId`. |

Live rooms are audio/video-less stage rooms: viewers see the room state and real-time animated gift effects (no fake camera feed or fake viewer numbers — viewer counts come from real connected sockets). Live notifications are surfaced by the 12s polling in the room browser rather than a push service.

## Module 10 — Coins & Wallet (Backend + Mobile, Pages 39–42)

Coin wallet, real ledger-backed rewards, server-priced coin packages, unified transactions and worldwide payment methods covering all 195 countries across six continents (Africa, Asia, Europe, North America, South America, Oceania). Everything is backed by real API data: no fake payment success, no client-side coin credits, and unconfigured providers report their real status and setup hint.

### Pages & screens

| Page | Screen | Flutter files | What it does |
| --- | --- | --- | --- |
| 39 | Wallet Dashboard | `mobile/lib/screens/wallet_dashboard_screen.dart` | Real coin balance, claimable daily/weekly rewards (real ledger claim with idempotent response), recent wallet activity with status/reference, shortcuts to Buy Coins, Transactions and Payment Methods, pull-to-refresh. Reachable from Profile → **Coins & wallet** for women and other non-man profiles. Men see **Coins** instead, which opens `coin_balance_screen.dart` showing only the remaining coin balance. |
| 40 | Buy Coins | `mobile/lib/screens/buy_coins_screen.dart` | Server-priced Starter, Standard, Premium and VIP packages with USD price, base coins, bonus and total coins. Web opens a real Stripe Checkout session; Android starts Google Play Billing; iOS starts Apple In-App Purchase. Coins are shown only after the backend verifies payment. Pending web orders show **Open Stripe Checkout** + **Check payment status** and auto-resume on return; failed store verification keeps a **Retry verification** button. |
| 41 | Transactions | `mobile/lib/screens/wallet_transactions_screen.dart` (also reused in `gift_history_screen.dart` Transactions tab and `mobile/lib/widgets/wallet_widgets.dart`) | Unified history: coin purchases, gifts sent/received, rewards, refunds, and call charges. Filters come from the server; **Call charges** is hidden unless `features.callChargesEnabled` is `true` (with an honest note that call charging is not enabled yet). Each row shows payment status; paid rows show amount and balance after, while unpaid purchase rows are shown as **Not credited**. Details sheet exposes package, provider, reference, reward period, failure reason, copy-reference and pending Stripe Checkout link. |
| 42 | Payment Methods | `mobile/lib/screens/payment_methods_screen.dart` | Google Play Billing, Apple In-App Purchase and web Stripe Checkout cards with real server `configured` status, reasons and env setup hints, worldwide country coverage grouped into expandable continent sections (195 countries across six continents), billing-choice note and wallet feature flags. Never labels an unconfigured provider as ready. |

Supporting mobile code:

- `mobile/lib/utils/wallet_helpers.dart` — purchase-channel resolution (`web`, `googlePlay`, `appStore`, `unsupported`), labels/colors, package formatting, transaction title/details/amount (unpaid purchases never counted as credited), filter visibility and date formatting.
- `mobile/lib/utils/coin_billing.dart`, `coin_billing_factory_native.dart`, `coin_billing_factory_stub.dart` — `in_app_purchase ^3.3.2` wrapper for Android/iOS; web/desktop uses an honest stub. Android buys consumables with `autoConsume: false` (the server consumes the token after verification); iOS calls `completePurchase` only after the server credits the coins.
- `mobile/lib/utils/wallet_platform*.dart` — opens the Stripe Checkout URL in a web browser tab (only http/https accepted).
- `mobile/lib/api/pulse_api.dart` — `getWalletDashboard`, `getWalletStore`, `getCoinPackages`, `getPaymentMethods`, `claimWalletReward`, `createCoinPurchase`, `completeGooglePlayPurchase`, `completeAppStorePurchase`, `getCoinPurchase` and existing `getWalletTransactions`.
- `mobile/lib/widgets/wallet_widgets.dart` — balance card, reward card, package card, status chip, notice banner, unified transaction tile, payment-method card, empty/error states.
- `mobile/lib/utils/countries.dart` and `mobile/lib/widgets/country_picker_sheet.dart` — worldwide country catalogue (195 countries across six continents), continent grouping helper, and the searchable continent-grouped country picker used by registration, profile setup, edit profile and wallet coverage.

### Backend APIs (JWT, `/api`)

| Method | Endpoint | Notes |
| --- | --- | --- |
| `GET` | `/api/wallet` | Legacy balance endpoint (`{ balance }`), unchanged for compatibility. |
| `GET` | `/api/wallet/dashboard` | Page 39: `{ balance, walletUpdatedAt, rewards: { items, availableCount, availableCoins }, recentTransactions, recentTotal, features: { callChargesEnabled } }`. Reward items carry `id`, `title`, `description`, `coins`, `cadence` (`daily`/`weekly`), `period`, `status`, `claimed`, `claimable`, `claimedAt`, `nextAvailableAt`. |
| `GET` | `/api/wallet/packages` | Server-owned packages (with `priceLabel` formatted from cents), `currency: USD`, note and `launchCountries` (all 195 countries, each `{ code, name, continent }`). |
| `GET` | `/api/wallet/store` | Page 40/42 combined payload: `balance`, `packages`, `currency`, notes, `methods` (same shape as payment methods), `launchCountries`, `features`. |
| `GET` | `/api/wallet/payment-methods` | Page 42: `methods` (Google Play, App Store, web gateway) with `configured`, `status` (`ready`/`not_configured`), `reason`, `setupHint`; `launchCountries` (all 195 countries with `continent`); `note`; `features.callChargesEnabled`. |
| `POST` | `/api/wallet/rewards/:rewardId/claim` | Claims `daily` (10 coins once per UTC day) or `weekly` (50 coins once per ISO week). Real atomic ledger entry (`type: REWARD`) with idempotency key `reward:<id>:<period>`. Replaying returns `{ claimed: false, alreadyClaimed: true, coins: 0, balance }`; the balance never increases twice. Unknown ids return 400. |
| `POST` | `/api/wallet/purchases` | `{ packageId, provider: "WEB_GATEWAY" }` starts a real Stripe Checkout session and returns `{ purchase, checkoutUrl, balance }`. Missing Stripe credentials return **503** before any order row is created. Passing `GOOGLE_PLAY`/`APP_STORE` is rejected here — those providers must use their verification endpoints below. |
| `POST` | `/api/wallet/purchases/google-play` | `{ packageId, purchaseToken, productId? }`. Verifies product match, verifies and consumes the purchase with the Google Play Android Publisher API (OAuth service account), then credits coins transactionally. Duplicate tokens are idempotent (`alreadyProcessed: true`) and owner-checked. Missing credentials return **503** before verification/credit. |
| `POST` | `/api/wallet/purchases/app-store` | `{ packageId, transactionId?, receipt? }`. Resolves the transaction id (from payload or JWS receipt), verifies it with the App Store Server API (ES256 developer token), checks bundle/product/quantity/revocation, then credits coins transactionally. Duplicates are idempotent and owner-checked. Missing credentials return **503**. |
| `GET` | `/api/wallet/purchases/:idOrReference` | Purchase status lookup for polling/returning from Stripe Checkout; includes `checkoutUrl` only while the web order is `PENDING`. Returns 404 for unknown or other users' orders. |
| `GET` | `/api/wallet/transactions?type=&take=&skip=` | Unified, paged history: `{ balance, type, take, skip, total, hasMore, filters, features, items }`. `type` is `ALL`, `COIN_PURCHASE`, `GIFT_SENT`, `GIFT_RECEIVED`, `REWARD`, `REFUND` or `CALL_CHARGE`; invalid types return 400. `items` combine ledger entries (`source: "ledger"`) and unpaid orders (`source: "purchase"`, status `PENDING`/`FAILED`/`CANCELLED`, never credited) sorted newest first. Entries include `status`, `reference`, `provider`, `purchase`, `gift`, `reward` and `counterparty`. |
| `POST` | `/api/wallet/webhooks/stripe` | Stripe webhook (raw body + `Stripe-Signature` verified with `STRIPE_WEBHOOK_SECRET`). Handles `checkout.session.completed` / `checkout.session.async_payment_succeeded` (only when `payment_status` is `paid`; amount/currency/session id are checked against the purchase), `checkout.session.async_payment_failed` (marks `FAILED`), `checkout.session.expired` (marks `CANCELLED`), and full `charge.refunded` events (marks `REFUNDED`, reverses credited coins via a `REFUND` ledger entry, idempotently; partial refunds are ignored with an explicit `handled: false` reason). Missing secret → 503; bad signature → 400. |
| `POST` | `/api/wallet/provider-webhook` | Legacy generic HMAC webhook retained for older integrations (`PAYMENT_WEBHOOK_SECRET`). |

Non-payment responses use standard Nest status codes with explicit error messages; sensitive credential values are never returned to the client, only the **names** of missing env variables in `setupHint`.

### Coin packages (server-owned, USD list price)

| Package id | Name | Base coins | Bonus | Total credited | Price | Store product id |
| --- | --- | --- | --- | --- | --- | --- |
| `starter` | Starter package | 100 | 0 | 100 | `$0.99` | `pulse_coins_starter` |
| `standard` (most popular) | Standard package | 500 | 50 | 550 | `$4.99` | `pulse_coins_standard` |
| `premium` | Premium package | 1,200 | 180 | 1,380 | `$9.99` | `pulse_coins_premium` |
| `vip` | VIP package | 6,500 | 1,300 | 7,800 | `$49.99` | `pulse_coins_vip` |

Packages live in `backend/src/wallet/wallet.constants.ts`; clients only send a `packageId`, and the server decides coins, bonus, price and provider product id. Google Play and the App Store charge in local currency using their store price tiers (configure the same four consumable product ids in Play Console and App Store Connect); web checkout charges the USD amount through Stripe. Seed accounts start with `nova` = 250 coins, `kai` = 100 coins, and `test001`–`test498` = 0 coins; test passwords stay `Pulse!123`.

### Payment methods & worldwide coverage

| Method id | Provider | Platform | Verification |
| --- | --- | --- | --- |
| `google_play` | `GOOGLE_PLAY` | Android app | Purchase token verified and consumed via Google Play Android Publisher API. |
| `app_store` | `APP_STORE` | iOS app | Transaction id / JWS receipt verified via App Store Server API, then StoreKit transaction is finished by the app. |
| `web_gateway` | `WEB_GATEWAY` | Web | Stripe Checkout session + signed Stripe webhook. |

Worldwide coverage: all **195 countries** from `backend/src/profile/profile.constants.ts` (193 UN member states plus Palestine and Vatican City), grouped by continent in UN geoscheme order — **Africa (54), Asia (48), Europe (44), North America (23), South America (12), Oceania (14)**. The same `COUNTRIES` list powers `GET /api/wallet/packages`, `GET /api/wallet/store`, `GET /api/wallet/payment-methods` (as `launchCountries: [{ code, name, continent }]`), `GET /api/profile/options` and registration/profile country validation, so every country worldwide can be selected at signup, in Edit Profile and in Payment Methods. The picker is searchable by country name, ISO code or continent. `CITIES_BY_COUNTRY` still seeds common cities for the original 10 countries; other countries accept a free-form city/location.

### Provider configuration (`backend/.env`)

Copy the names from `backend/.env.example`; leave a provider blank to keep it disabled (the API and UI report it as not configured with setup hints, and purchase attempts fail with 503 instead of faking success).

| Provider | Variables | Notes |
| --- | --- | --- |
| Web checkout | `WEB_APP_URL`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET` | Create a Stripe Checkout webhook to `POST /api/wallet/webhooks/stripe` with `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed`, `checkout.session.expired` and `charge.refunded`. For local testing use Stripe CLI, e.g. `stripe listen --forward-to localhost:3000/api/wallet/webhooks/stripe` and put the printed `whsec_...` in `STRIPE_WEBHOOK_SECRET`. `WEB_APP_URL` is used for the success/cancel return URLs. |
| Android | `GOOGLE_PLAY_PACKAGE_NAME`, `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | Create a Google Cloud service account, grant it financial data + order management access in Play Console → Users and permissions, enable the Google Play Android Developer API, and paste the service-account JSON (raw or base64). Create the four consumable products listed above. |
| iOS | `APPLE_BUNDLE_ID`, `APPLE_ISSUER_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`, `APPLE_IAP_ENVIRONMENT` | Use an App Store Server API key (.p8) from App Store Connect → Users and Access → Integrations. `APPLE_IAP_ENVIRONMENT` defaults to `Production`; use `Sandbox` for TestFlight/sandbox. Create the same four consumable product ids. |
| Legacy webhook (optional) | `PAYMENT_WEBHOOK_SECRET` | Only for the legacy `POST /api/wallet/provider-webhook`. |

After editing `.env`, restart the API. `GET /api/wallet/payment-methods` and the Payment Methods screen then reflect the live configuration.

### Schema & migration

- Prisma enums: `TransactionType` gained `REWARD` and `CALL_CHARGE`; new `PaymentProvider` (`GOOGLE_PLAY`, `APP_STORE`, `WEB_GATEWAY`), `PaymentStatus` (`PENDING`, `PAID`, `FAILED`, `CANCELLED`, `REFUNDED`).
- New model `CoinPurchase`: owner, package snapshot (id/name/coins/bonus/total/price/currency), provider, unique `providerRef` (Stripe session id or `google:<token>` / `apple:<transactionId>`), unique `reference`, status, `checkoutUrl`, `failureReason`, timestamps (`paidAt`, `refundedAt`).
- Migration: `backend/prisma/migrations/20261227055325_coin_wallet`.
- Ledger remains the source of truth for credited coins: purchases write a `COIN_PURCHASE` ledger entry only after verified payment, refunds write a negative `REFUND` entry, rewards write a `REWARD` entry with a unique idempotency key. Wallet + ledger writes run in the same database transaction.

### Honest limitations

- **Call charging is not enabled yet.** `CallsService` does not debit coins for calls; the API exposes `features.callChargesEnabled = false` and the `CALL_CHARGE` filter type for forward compatibility. The Transactions screen hides the Call charges filter until the server flag is true and shows a note explaining that no call charges are recorded yet.
- **No payment credentials are committed.** Without real Stripe, Google Play or App Store credentials (and store-console products), purchases return honest 503/`not_configured` errors; rewards and browsing work live.
- **Native store billing requires a real Android/iOS build** signed into the store; the web/desktop builds use an honest "in-app purchases are only available in the Android and iOS apps" stub. Store prices may differ from the USD reference list price because Apple/Google use local price tiers.
- **Stripe confirmation is webhook-driven.** A web purchase is credited only after Stripe calls the signed webhook; if the webhook is not configured/reachable (e.g. local dev without `stripe listen`), the order stays `PENDING` until the `checkout.session.expired` event or manual investigation. The UI never credits coins locally.
- Store purchases are verified server-side before crediting; a failed verification keeps the purchase available for **Retry verification** and never credits coins. If the app is killed between store payment and backend verification, the store's unconsumed/unfinished purchase remains for recovery via the store flows; there is no fake local credit.

### Verification

```powershell
cd backend
npm test -- --runInBand   # 11 suites, 148 tests (24 wallet tests)
npm run build

cd ..\mobile
flutter test              # 86 tests (wallet helpers + wallet widget smoke tests)
flutter analyze
flutter build web --release
```

Local API checks against seeded accounts (`nova` 250 coins, `kai` 100 coins, `test001` 0 coins; password `Pulse!123`) confirm dashboards, packages, payment-method status, transactions filters, 400s, 503s for unconfigured providers, and idempotent reward claims; test reward rows on a throwaway test account should be reverted if you need the seeded balances to stay untouched.

## Module 11 — VIP Membership (Backend + Mobile, Pages 43–45)

VIP subscription plans, benefit catalogue, subscription management and payment history backed by real APIs. Basic is the free default; Silver, Gold and Premium are paid monthly plans started through real Stripe Checkout subscriptions. A paid membership is activated, renewed and expired only from signed Stripe webhooks — the client never fakes payment success or VIP status. With no Stripe credentials configured, paid actions fail honestly with **503** and the server's setup hint.

### Pages & screens

| Page | Screen | Flutter files | What it does |
| --- | --- | --- | --- |
| 43 | VIP Membership | `mobile/lib/screens/vip_membership_screen.dart`, `mobile/lib/widgets/vip_widgets.dart` | Loads the Basic, Silver, Gold and Premium plans from `GET /api/vip/plans` with the current plan highlighted (`Current plan`), prices, per-month captions, benefit previews, "MOST POPULAR" marker on Gold and the server note. Current-plan header shows plan, status, expiry and renewal date. Paid plans start a real Stripe subscription checkout; the pending card offers **Open checkout**, **I've paid — check status** and **Copy link**. Paid members can upgrade to higher plans; downgrades are rejected honestly. Not-configured payment methods show the reason + env setup hint. Reachable from Profile → **VIP Membership** and Wallet Dashboard → **VIP membership & benefits**. |
| 44 | VIP Benefits | `mobile/lib/screens/vip_benefits_screen.dart` | Lists the six VIP benefits from `GET /api/vip/benefits` with a "x of 6 benefits included" summary and progress bar for the current plan. Each benefit tile shows **Included**/**Locked** for the current plan, description, and the plans that unlock it (Silver/Gold/Premium chips), followed by "Plans at a glance" with real prices and benefit counts, plus CTAs to plans and subscription management. |
| 45 | Subscription Management | `mobile/lib/screens/vip_subscription_screen.dart` | Shows current plan, subscription status, subscription expiry, renewal date, time remaining, member-since and billing from `GET /api/vip/subscription`. **Upgrade membership** lists only higher plans (`subscribe` from Basic, `upgrade` from paid plans) and starts Stripe Checkout. **Cancel membership** confirms first, then cancels at period end: benefits stay active until expiry, renewal stops, and the action is idempotent. **Payment history** shows paid, pending, failed and cancelled attempts with reference, amount, period and failure reason, with **Load more payments** pagination. |

Supporting mobile code:

- `mobile/lib/utils/vip_helpers.dart` — plan names/ranks/colours/icons, benefit icons, subscription status labels, payment kind/status labels, expiry/renewal/days-remaining and payment date/period formatting, pending-checkout URL extraction.
- `mobile/lib/widgets/vip_widgets.dart` — gradient `VipHeaderCard`, `VipPlanCard`, `VipBenefitTile`, `VipPendingCheckoutCard`, `VipPaymentTile`, detail rows and section headers.
- `mobile/lib/api/pulse_api.dart` — `getVipPlans`, `getVipBenefits`, `getVipSubscription`, `getVipPayments`, `getVipPayment`, `subscribeVip`, `upgradeVip`, `cancelVip`.
- `mobile/lib/screens/main_shell.dart` — handles Stripe return URL `/?vip_checkout=success|cancelled&payment=<reference>` by opening Subscription Management so the pending payment can be verified against the server.
- Reuses wallet UX patterns: `openWalletCheckoutUrl`, `WalletNotice`, `WalletStatusChip`, `WalletErrorState`, `WalletEmptyState`, `formatWalletDate`.

### Plans & benefits (server-owned)

| Plan | Price | Billing | Rank | Benefits | Stripe price data product id |
| --- | --- | --- | --- | --- | --- |
| Basic | `$0` | Free forever (default) | 0 | None (standard Pulse access) | — |
| Silver | `$4.99` / month | Monthly, auto-renewing | 1 | VIP badge, Profile visibility boost, Additional daily matching opportunities | `pulse_vip_silver_monthly` |
| Gold (most popular) | `$9.99` / month | Monthly, auto-renewing | 2 | Everything in Silver + Advanced discovery filters, Exclusive gifts | `pulse_vip_gold_monthly` |
| Premium | `$19.99` / month | Monthly, auto-renewing | 3 | All six benefits (adds Additional profile customisation) | `pulse_vip_premium_monthly` |

Benefit keys: `vip_badge`, `visibility_boost`, `advanced_discovery_filters`, `profile_customisation`, `exclusive_gifts`, `daily_matching`. Plan and benefit definitions live in `backend/src/vip/vip.constants.ts`; clients send only a `planId`, and the server decides price, currency (USD), interval, benefits and product id.

### Backend APIs (`/api`)

| Method | Endpoint | Notes |
| --- | --- | --- |
| `GET` | `/api/vip/plans` | Page 43: plans with `current`, `benefits`, `benefitKeys`, `priceCaption`, `interval`, `isFree`, `popular`, `rank`, `productId`; benefits with `availableInPlanIds`; `currentPlanId`, `currency`, `note`, `paymentMethod`, `pendingPayment` and the subscription payload. |
| `GET` | `/api/vip/benefits` | Page 44: `benefits` (key, title, description, `availableIn`, `availableInPlanIds`, `includedInCurrentPlan`), compact `plans`, `currentPlanId`, `note`, `pendingPayment` and the subscription payload. |
| `GET` | `/api/vip/subscription` | Page 45: subscription payload (`currentPlan`, `subscription`, `isVip`, `lastExpired`), `pendingPayment`, `canUpgrade`, `upgradeAction` (`subscribe`/`upgrade`), `upgradeOptions` (higher plans only, each with `action`), `canCancel`, `paymentMethod`, `paymentHistory` (latest 20), `paymentHistoryTotal`, `note`. |
| `GET` | `/api/vip/payments?take=&skip=` | Paged VIP payment history `{ items, total, take, skip, hasMore }` (take 1–50, default 20). |
| `GET` | `/api/vip/payments/:idOrReference` | Payment status polling for Stripe Checkout returns; owner-scoped, 404 for unknown/other users. Includes `checkoutUrl` only while `PENDING`. Returns `{ payment, ...subscriptionPayload }`. |
| `POST` | `/api/vip/subscribe` | `{ planId, provider: "WEB_GATEWAY" }`. Starts a real Stripe Checkout subscription session (inline `price_data[recurring][interval]=month`) and returns `{ payment, checkoutUrl, planId, kind: "NEW" }`. Basic is rejected (400); native `GOOGLE_PLAY`/`APP_STORE` are rejected honestly (400) until store subscriptions exist; missing Stripe credentials return **503** before creating a payment row. An existing active paid member is rejected (must use upgrade). |
| `POST` | `/api/vip/upgrade` | `{ planId, provider: "WEB_GATEWAY" }`. Higher paid plans only; downgrades/same plan return 400. Starts Stripe Checkout for the new plan with `kind: "UPGRADE"`; old subscription is cancelled best-effort only after the new payment is verified. |
| `POST` | `/api/vip/cancel` | Cancels a paid membership at period end (Stripe `cancel_at_period_end` first, then local `status: "CANCELLED"`, `cancelAtPeriodEnd: true`, `renewalDate: null`). Access is retained until expiry; idempotent (`alreadyCancelled: true`); Basic returns 400. If Stripe cancellation fails, local state is not changed. Returns `{ cancelled, alreadyCancelled, ...subscriptionManagement }`. |
| `POST` | `/api/vip/webhooks/stripe` | Stripe webhook (raw body + `Stripe-Signature`). Source of truth for membership state: `checkout.session.completed` / `checkout.session.async_payment_succeeded` (verifies amount, currency and session id, activates plan, writes/updates `VipPayment` and `VipSubscription`), `invoice.paid` (renewal: extends period and records a `RENEWAL` payment; handles Stripe `parent.subscription_details`), `checkout.session.async_payment_failed` (marks `FAILED`), `checkout.session.expired` (marks `CANCELLED`), `customer.subscription.deleted` (marks `EXPIRED`). Missing secret → 503; bad signature → 400. Fulfilment is idempotent. |

Subscription payload: `currentPlan` (always present; falls back to Basic when expired/cancelled), `subscription` (planId, planName, status `ACTIVE`/`CANCELLED`/`EXPIRED`, isVip, isFree, startedAt, expiresAt, renewalDate, cancelAtPeriodEnd, cancelledAt, autoRenew, daysRemaining), `isVip` and `lastExpired`. Expired paid subscriptions are lazily marked `EXPIRED` on read when `expiresAt <= now`; the effective plan returns to Basic. All dates are ISO strings; monetary values include formatted `amountLabel`/`priceLabel` and cents.

### Provider configuration (`backend/.env`)

| Provider | Variables | Notes |
| --- | --- | --- |
| Stripe subscriptions (web) | `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `WEB_APP_URL` | Point a Stripe webhook at `POST /api/vip/webhooks/stripe` with `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed`, `checkout.session.expired`, `invoice.paid`, `customer.subscription.deleted` (the wallet webhook endpoint receives the wallet events; both use the same signing secret). For local testing: `stripe listen --forward-to localhost:3000/api/vip/webhooks/stripe` and put the printed `whsec_...` in `STRIPE_WEBHOOK_SECRET`. `WEB_APP_URL` (default `http://localhost:8080`) builds the return URLs `/?vip_checkout=success&payment=<reference>` and `/?vip_checkout=cancelled&payment=<reference>`. |

Without credentials, plans/benefits and Basic remain fully usable live; subscribe/upgrade/cancel return honest 503/`not_configured` errors with the env setup hint. No secret values are ever returned to the client.

### Schema & migration

- New Prisma models `VipSubscription` (one per user: `planId`, `status` `ACTIVE`/`CANCELLED`/`EXPIRED`, `startedAt`, `currentPeriodStart`, `expiresAt`, `renewalDate`, `cancelAtPeriodEnd`, `cancelledAt`, unique `stripeSubscriptionId`, `stripeCustomerId`) and `VipPayment` (`userId`, optional `subscriptionId`, `planId`, `planName`, `kind` `NEW`/`UPGRADE`/`RENEWAL`, `amountCents`, `currency`, provider, `status` `PENDING`/`PAID`/`FAILED`/`CANCELLED`/`REFUNDED`, unique `reference`, unique `providerRef`, `checkoutUrl`, `failureReason`, `periodStart`, `periodEnd`, `paidAt`, `refundedAt`).
- Reuses wallet enums `PaymentProvider` and `PaymentStatus`.
- Migration: `backend/prisma/migrations/20261228090000_vip_membership` plus `backend/prisma/migrations/20261229000000_vip_profile_customisation` (adds the `Profile.profileTheme` and `Profile.profileFrame` columns written when VIP entitlements are applied). Apply with `npx prisma migrate deploy` (or `prisma migrate dev`) and regenerate the client with `npx prisma generate`.
- `PaymentGatewaysService` (exported from `WalletModule`) adds `createStripeSubscriptionCheckoutSession`, `setStripeSubscriptionCancelAtPeriodEnd` and `cancelStripeSubscriptionImmediately`.

### Honest limitations

- **No live payment credentials are committed.** With empty Stripe variables, paid subscribe/upgrade/cancel return 503 and the UI shows the real error + setup hint; the live demo shows Basic, all four plans, all six benefits and empty payment history until real payments occur.
- **VIP benefits are plan entitlements exposed by the API.** They are not yet enforced across discovery ranking, filters, profile customisation, gift access or daily Quick Match limits (those modules currently use their own rules).
- **Web subscriptions only.** Google Play and App Store subscriptions are rejected with an honest 400; only Stripe Checkout subscription mode is implemented, and billing is USD per month as configured by the server.
- **Webhook-driven activation and renewal.** Without a reachable `stripe listen`/webhook, payments remain `PENDING` and VIP stays inactive (the UI never activates locally). Cancel is at period end; there is no self-serve immediate refund flow, and downgrades are not supported — an active member upgrades to a higher plan or cancels at period end.
- **Lazy expiry.** Expired memberships are marked `EXPIRED` when the API is next read for that user (or by `customer.subscription.deleted`), returning the user to Basic; there is no background scheduler.

### Verification

```powershell
cd backend
npm test -- --runInBand   # 13 suites, 177 tests after merging Modules 12-15
npm run build

cd ..\mobile
flutter test              # 124 tests (28 VIP tests in test/vip_smoke_test.dart)
flutter analyze
flutter build web --release --no-wasm-dry-run
```

Live browser verification against a seeded database (`nova` / `Pulse!123`) covers Pages 43–45: Basic default, Silver `$4.99`, Gold `$9.99` (most popular), Premium `$19.99`, all six benefits with included/locked state and plan chips, current plan/expiry/renewal date, upgrade options, disabled cancel for Basic, payment history empty state, and a real `503` error notice with setup hint when subscribing without Stripe credentials.

## Module 12 — Rankings & Leaderboards (Backend + Mobile, Pages 46–48)

Deterministic, real-data rankings built on top of existing Pulse activity (`Profile`, `Follow`, `Post`, `Comment`, `Message`, `GiftSend`, `ProfileView`, `LiveRoom`, `Call`, and `VipSubscription`).

### Pages & screens

| Page | Screen | Flutter file | What it does |
| --- | --- | --- | --- |
| 46 | Ranking Dashboard | `mobile/lib/screens/ranking_dashboard_screen.dart` | Personal rank summary card plus **Top users**, **Popular users**, **Top gift receivers**, **Most active users** and **VIP members**. Reachable from Profile → **Rankings & leaderboards**. |
| 47 | User Ranking | `mobile/lib/screens/user_ranking_screen.dart` | **Current rank** (global & country), **Experience points** (with level bar & breakdown), **Next rank requirements** checklist, **Achievement badges** (12 badges with progress bars) and persisted **Ranking history**. |
| 48 | Leaderboards | `mobile/lib/screens/leaderboards_screen.dart` | **Daily**, **Weekly**, **Monthly**, **Global** and **Country** rankings (reusing the searchable worldwide country picker) with category filters, pinned personal position and paged results. |

### Backend APIs (JWT, `/api/rankings`)

| Method | Endpoint | Notes |
| --- | --- | --- |
| `GET` | `/api/rankings/dashboard?limit=5` | Page 46: all 5 sections plus viewer's `mySummary`. |
| `GET` | `/api/rankings/me` | Page 47: records a daily `RankingSnapshot` and returns rank, XP, next requirements, badges and history. |
| `GET` | `/api/rankings/users/:username` | Page 47: another user's ranking details. |
| `GET` | `/api/rankings/leaderboards?period=&category=&country=&take=&skip=` | Page 48: `period` = `daily` \| `weekly` \| `monthly` \| `global` \| `country`; `category` = `top` \| `popular` \| `gifters` \| `active` \| `vip`. |

### Schema & migration

- New model `RankingSnapshot` (unique per `userId` + `periodKey`, stores rank position, profile rank, tier, XP, followers and gift coins received).
- Migration: `backend/prisma/migrations/20261228162000_rankings_leaderboards`.




## SOYO-inspired Redesign & UX Upgrade (Pulse)

Pulse keeps its own name, backend and data model while adopting the bright, playful visual language and feature flow of **SOYO** (`https://www.newlumos.com/`, Play Store `com.haflla.soulu`). Every tile, button and number described below is backed by a real Pulse API — nothing is a mock.

### Design system

- `mobile/lib/theme/pulse_theme.dart` — `PulseColors` (sky `#2AA4E8`, deep sky `#1577B5`, electric yellow `#FFE600`, ink `#142133`, sky mist `#F2F7FC`, border `#E2ECF6`, plus orange `#FF8A3D`, pink `#FF5C93`, mint `#23C99A`, lilac `#7B6CF6`), `PulseShadows` and `buildPulseTheme()`: Poppins typography, white rounded cards (20–28px radius), pill (stadium) buttons, soft outlined inputs, rounded chips/dialogs/snackbars and a clean white navigation bar with a sky pill indicator.
- `mobile/pubspec.yaml` + `mobile/assets/fonts/` — Poppins bundled locally (Regular, Medium, SemiBold, Bold, ExtraBold, Black, plus italics) so the look works offline and on web without Google Fonts network calls.
- `mobile/lib/app.dart` — app now uses `buildPulseTheme()` with the light theme.
- Palette sweep across ~70 Dart screens/widgets: the old violet/indigo primary (`#6C63FF` and shades) was replaced with the SOYO sky family, light lavender surfaces with sky-tinted surfaces, dark navy ink, and yellow accents. Chat outgoing bubbles, bottom sheets, wallet and ranking cards, call overlays and LIVE room backgrounds all follow the new palette.

### SOYO comparison matrix (module by module)

| SOYO feature / screen | Pulse equivalent | Status |
| --- | --- | --- |
| Blue/yellow landing with phone mockup, orbit ring, mascot, pastel tiles and store banner | `landing_screen.dart` — hero copy ("Meet New Friends"), yellow highlight word, floating Gifts / Quick Match / Voice Rooms tiles, "Hi!" bubble and mascot, phone mock with Discover preview, 4 pastel feature cards, store banner, footer links; responsive narrow/wide; keeps `Open Pulse` flow and honest store dialog | Done |
| Login / sign-up welcome | `screens/onboarding_screen.dart` (`WelcomeScreen`) and `screens/auth_screen.dart` — sky gradient, yellow rounded logo, pill CTAs, white rounded form card, inline error chip; real registration/OTP/login flows unchanged | Done |
| Home with colourful quick tiles (Voice Chat / Secret Note / Tasks) | `screens/discover_screen.dart` — 3 candy tiles: **Voice Chat** -> real `LiveRoomsScreen`, **Quick Match** -> real `QuickMatchScreen`, **Tasks Center** -> real `RankingDashboardScreen`; header shortcuts for search and rankings | Done (mapped honestly: no fake secret-note or recording feature) |
| Discover/Recommend list with outline cards, online dot, level, distance pill, "Hi" bubble, photo thumb | `screens/discover_screen.dart` + `widgets/person_widgets.dart` (`PersonResultTile`) — sky-outlined white cards with avatar/online state, real rank tier + score, VIP badge, `distanceKm`/location pill, 3 interest tags (shared interests first), match %, photo thumb and a working **Hi** button. Underline tabs: Recommend / Nearby / New / Popular / Global (server scopes `recommended`, `nearby`, `new`, `popular`, `global`). `user_search_screen.dart` reuses the same card | Done |
| Quick Match | `screens/quick_match_screen.dart` — sky hero with yellow bolt, pill filters, yellow **Start Matching**; match result uses the SOYO profile card with **Say hi** (real greeting), Open chat, Voice call, Video call, Skip and Next; "Filters" returns to preferences | Done |
| Say hi quick greeting | `utils/quick_actions.dart` (`sayHiToUser`) — calls `startConversation` + `sendChatMessage('Hi 👋')` only when the conversation is not an incoming pending request, shows a real snack bar, then opens `ChatThreadScreen`; API errors are surfaced, never faked. Used from Discover cards, Quick Match result and the user profile | Done |
| User profile: cover hero, floating circular controls, overlapping white sheet, interest tags, rank emblem, big Say hi button + circular message/voice/follow buttons, gallery thumbnails | `screens/user_profile_screen.dart` — edge-to-edge cover with gradient scrim and floating back/refresh buttons, rank pill, overlapping rounded white sheet, name + age pill, candy interest tags, level/VIP/online/location pills, **Say hi** pill + Message/Voice/Follow circle buttons, Video call + Send gift row, tinted section cards, and up to 3 real gallery thumbnails on the hero; all existing self-edit, follow, gift, call and gallery logic preserved | Done |
| Community feed tabs | `screens/feed_screen.dart` — underline tabs Recommend / Follow / New / Trending mapped to real scopes `recommended`, `following`, `new`, `trending`; existing post composer, reactions, comments and follow actions unchanged | Restyled |
| Chats list | `screens/chat_screen.dart` + `widgets/chat_widgets.dart` — large white rounded conversation cards with bigger avatars and red unread badge (`#FF3B5C`), pill New chat / Requests buttons, icon chips without overlapping checkmarks; requests, search, filters, call history and realtime unread counts unchanged | Restyled |
| Bottom navigation and top bar | `screens/main_shell.dart` — white bottom bar with sky pill active indicator, italic "P Pulse" brand lockup on Feed, LIVE shortcut, notification bell with unread badge wired to the real Notification Centre | Restyled |
| LIVE rooms | `screens/live_rooms_screen.dart`, `screens/live_room_screen.dart` — navy/blue stage, yellow **Go LIVE** CTA, yellow/white back icons on dark bars, "View host" link to the host profile, gift animation overlay | Restyled (audio/video staging not implemented — honest room + real-time gifts only) |
| VIP membership and wallet | `screens/vip_membership_screen.dart`, `utils/vip_helpers.dart`, `widgets/wallet_widgets.dart`, `screens/user_ranking_screen.dart` — sky-blue Basic hero, gold/amber Gold identity, brighter gradients; no functional change to Stripe/VIP logic | Restyled |
| Notifications | `screens/notification_centre_screen.dart` — added a real empty state when the API returns zero notifications, plus an unread count pill when there are new items; existing mark-read / delete / realtime events unchanged | Improved |
| Rankings / tasks | `screens/ranking_dashboard_screen.dart` — brighter sky summary card, pill shortcuts that no longer wrap at 320px | Restyled |

### New backend/schema fix found during live verification

- Discovery and profile reads were failing with Prisma `P2022: The column Profile.profileTheme does not exist` because the VIP entitlement columns (`Profile.profileTheme`, `Profile.profileFrame`) were present in `schema.prisma` but in no migration. Added migration `backend/prisma/migrations/20261229000000_vip_profile_customisation/migration.sql` and applied it to `pulse_vip`; `prisma migrate diff` against the database now reports no drift. After this fix `/api/discovery/people`, `/api/discovery/quick-match`, `/api/rankings/*`, `/api/notifications`, `/api/settings/app-info`, `/api/privacy/sessions` and `/api/vip/*` respond correctly.

### Honest limitations / what is intentionally not faked

- **No Secret Note, no fake voice-room participants, no fake feed.** SOYO features without a Pulse backend equivalent were mapped to real modules (see matrix) instead of being simulated.
- **LIVE rooms are stage rooms** with real room state, real viewer counts and real-time gift effects; there is no audio/video streaming or host recording.
- **Paid VIP and coin purchases still require real credentials.** With the current `backend/.env` (no Stripe keys), Silver/Gold/Premium subscribe returns `503 not_configured` with the exact env hint and the user stays on Basic; wallet balance and rewards are real ledger data. No payment success, subscription activation or entitlement is simulated.
- **Feed may be empty on a fresh seed** (the seed does not create posts); the honest empty state is shown until users post.
- **Web-only paid VIP.** Native Google Play / App Store subscriptions are rejected with an honest 400 as documented in Module 11.
- `flutter analyze` reports no errors; 100 info/warning lints remain, mostly pre-existing `deprecated_member_use` notes and unused helper warnings in merged screens.

### Verification

```powershell
# Backend
cd backend
npm run build
npm test -- --runInBand        # 13 suites, 177 tests passing
npx prisma migrate deploy      # applies 20261229000000_vip_profile_customisation
npx prisma migrate diff --from-url "$env:DATABASE_URL" --to-schema-datamodel prisma/schema.prisma --script   # empty migration = no drift
node dist/src/main.js          # API on http://localhost:3000

# Mobile
cd ../mobile
flutter analyze                # 0 errors
flutter test                   # 124 tests passing
flutter build web --release --no-wasm-dry-run
```

Live browser verification was performed at `http://localhost:8080` (320px viewport, fresh local storage) with the seeded account `nova` / `Pulse!123`:

1. Landing -> `Open Pulse` -> Welcome -> Login -> Feed (underline tabs) -> Discover.
2. Discover shows 499 real members with the new SOYO cards; quick tiles open LIVE rooms, Quick Match and Rankings; filters/search remain wired to `/api/discovery/people`.
3. **Hi** on a Discover card created a real conversation, sent `Hi 👋`, and opened the thread with the honest "waiting to accept your message request" banner (network: `POST /api/chat/conversations/with/:id`, `POST .../messages`).
4. Card tap -> person sheet -> View profile -> SOYO hero/sheet profile with working Say hi / Message / Voice / Follow / Video call / Send gift controls.
5. Quick Match preferences -> result card -> real match from `/api/discovery/quick-match` (result card shows real rank, location, match score and shared interests).
6. LIVE rooms (empty state + Go LIVE sheet), Rankings dashboard (live `/api/rankings/dashboard`), Notifications (empty state after fix), Chats (empty state + Requests), Profile, Coins & wallet (250 coins after restoring seeded balance), VIP Membership (Basic hero, 4 plans, honest `503` on Silver subscribe).
7. No console errors were reported during these flows.

Seeded balances were restored after verification (`nova` = 250 coins, `kai` = 100 coins; test accounts keep 0). `backend/.env` remains untracked, the `pulse` database and the separate `C:\Users\USER\Documents\avio-apps` checkout were not modified.

## Module 16 — Coin & Diamond Economy (SOYO-style earning & withdrawals)

Pulse separates **coins** (bought by everyone, spent by men) from **diamonds** (earned by women and cashed out). Men buy coin packages and pay for eligible private interactions; women automatically earn diamonds from those paid interactions and can request a withdrawal once their identity is verified. Every rate, package, conversion and payout rule is stored in the database and editable from the **Economy admin dashboard**, and every charge, earning, KYC review, withdrawal transition and settings/package change is written to an append-only ledger plus an admin audit log. Nothing is credited client-side and no payment success is faked.

### SOYO research: verified vs. unverified

What the public sources actually support (captured during research):

| Item | Finding | Status |
| --- | --- | --- |
| Charges | Publicly reported SOYO: 30 coins/message, 250 coins/voice minute, 1,000 coins/video minute. **Pulse defaults are owner-configured: 20 coins/message, 400 coins/voice minute, 600 coins/video minute** (editable in Admin Settings). | Publicly reported SOYO rates (Dating App Report hands-on check); **Pulse defaults are configurable and not SOYO-official** |
| Package denominations / price points | Public MENA reseller listings list much larger coin bundles (e.g. 20,000 coins / `$1.99` up to 1,000,000 / `$99.99`). **Pulse defaults are owner-configured (not SOYO-official):** 1,000/$1.99, 2,500/$4.99, 5,000/$9.99, 10,000/$14.89, 25,000/$40.00, 50,000/$79.99, 100,000/$150.00. | Public reseller listings; **Pulse coin amounts/prices are configurable defaults (not SOYO-official)**. Current in-app SOYO prices not officially published. |
| Coin vs. diamond roles | Coins are spendable only; diamonds are the cash-out currency | Publicly reported |
| Withdrawal review | Manual review (commonly 1–3+ business days), payout method/account must be verified and in good standing; methods/minimums vary by region | Publicly reported |
| Other | First-purchase offer (2,200 coins + 7-day cosmetics for `$1.99`); VIP points 1 per coin (VIP1 = 1,000 … VIP7 = 3,000,000) | Publicly reported; not part of this module |
| **Diamond earning share** | SOYO does not publish what share of spent coins becomes diamonds | **Not publicly confirmed** — implemented as configurable `diamondEarnBps = 5000` (50%) Pulse default, clearly labelled as such in API and UI |
| **Diamonds → USD rate** | Public payout reports conflict (e.g. 250,000 diamonds ≈ `$56` implies ≈ 4,464 diamonds/USD) | **Not officially confirmed** — implemented as requested `diamondsPerUsd = 5000` (5,000 diamonds = `$1`) |
| **Minimum withdrawal** | Region-dependent, no official global figure | **Not officially confirmed** — implemented as requested `minWithdrawalDiamonds = 5000` |
| **Withdrawal fees / deductions** | No official public schedule discovered | Configurable `withdrawalFeeBps = 0` (0%); when > 0 the fee is deducted from the requested diamonds before USD conversion |

The same caveats are returned by `GET /api/economy/rates` (`researchNote`) and `GET/PATCH /api/admin/settings` (`researchNote`), and shown on the Diamond earnings and Admin Settings screens. If you have SOYO's real earning share, conversion or fee schedule, change them in **Admin → Settings**; no code change is needed.

### Configurable defaults (`EconomySettings`, row `default`)

| Setting | Default | Meaning |
| --- | --- | --- |
| `billingEnabled` | `true` | Master switch for chat, call and gift economy billing |
| `chatBillingEnabled` | `true` | Charge private chat messages from an eligible man to a woman |
| `callBillingEnabled` | `true` | Charge voice/video calls from an eligible man to a woman per started minute |
| `giftEarningEnabled` | `true` | Eligible gifts from a man to a woman credit diamonds instead of coins |
| `chatRateCoins` | `20` | Coins per message (1–1,000,000) |
| `voiceRateCoinsPerMinute` | `400` | Coins per started voice minute |
| `videoRateCoinsPerMinute` | `600` | Coins per started video minute |
| `diamondEarnBps` | `5000` | Share of spent coins credited as diamonds, in basis points (0–10,000; 5000 = 50%) |
| `withdrawalsEnabled` | `true` | Allow women to request withdrawals |
| `requireKyc` | `true` | Require admin-verified KYC before a withdrawal request is accepted |
| `diamondsPerUsd` | `5000` | Diamonds per `$1.00` USD |
| `minWithdrawalDiamonds` | `5000` | Minimum diamonds per withdrawal request |
| `withdrawalFeeBps` | `0` | Fee deducted from requested diamonds (basis points; 0 = no fee) |
| `payoutMethods` | `bank_transfer`, `paypal`, `gcash`, `payoneer` | Enabled payout methods (`usdt` is implemented but not enabled by default) |
| `payoutNote` | `Manual payout after admin review. Processing usually takes 1-3 business days.` | Shown on the withdrawal screen |

**Formula:** `diamondsForCoins(coins) = floor(floor(coins) * diamondEarnBps / 10000)`. Example at defaults: a 20-coin message charges the man 20 coins and credits the woman `floor(20 * 0.5) = 10` diamonds; a 400-coin voice minute credits 200 diamonds; a 600-coin video minute credits 300 diamonds. Values are snapshotted onto `CallBilling`, `DiamondLedgerEntry` and `WithdrawalRequest` rows so later rate changes never rewrite history.

**Eligible pair:** only `Man` payer → `Woman` earner is billed/credited by the economy module. All other pairs keep their legacy behavior (no chat/call charge; gifts still credit the recipient's coin wallet as before). Women message and call free; men never earn diamonds. Diamond earnings and withdrawals are women-only: men receive `403 "Diamond earnings and withdrawals are available to women accounts only"`.

### Coin packages (`CoinPackageConfig`)

Seeded packages are owner-configured Pulse defaults (ids `coins_20k`, `coins_50k`, `coins_100k`, `coins_200k`, `coins_500k`, `coins_800k`, `coins_1m`; `Popular` flagged): 1,000/$1.99, 2,500/$4.99, 5,000/$9.99, 10,000/$14.89, 25,000/$40.00, 50,000/$79.99, 100,000/$150.00. Each row stores name, coins, bonus coins, price in cents, currency, product id, description, popular flag, sort order and active flag. These rows drive `GET /api/wallet/packages`, `GET /api/wallet/store`, `GET /api/wallet/dashboard` and `POST /api/wallet/purchases*`, so admin package edits take effect immediately without redeploying. Package ids, coins, bonus, price and currency are validated and snapshotted onto `CoinPurchase` at checkout. Purchases still require real provider credentials: with none configured, `WEB_GATEWAY` and `GOOGLE_PLAY`/`APP_STORE` return **503** with the exact env variable names (`STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, …) before any order is created. Coin packages only affect purchases — existing wallet reward definitions (`daily` 10, `weekly` 50) are unchanged.

### Automatic billing rules

| Interaction | Payer | Earner | Behavior |
| --- | --- | --- | --- |
| **Private chat message** (`POST /api/chat/conversations/:id/messages`) | Eligible man | Woman recipient | Charge is inside the message-creation transaction: debit man `CHAT_CHARGE`, credit woman `EARNING` diamonds. With insufficient coins → `402 { code: "INSUFFICIENT_COINS" }` and the transaction rolls back so **no free message is created**. Successful response includes `billing: { coinsCharged, diamondsCredited, coinBalance }`. Request status restrictions still apply (e.g. blocked / declined). |
| **Voice / video call** (`/api/calls/*`) | Eligible man | Woman callee | Per started minute: minute 1 is billed when the woman **accepts** (`POST /api/calls/:id/accept`), further minutes via a 15s ticker while connected, and `POST /api/calls/:id/end` bills the final started minute (`ceil(durationSeconds / 60)`). `CallBilling` has a unique `(callId, minuteIndex)` constraint and ledger entries use idempotency keys so a minute can never be charged twice. If the man cannot afford minute 1 at start, `POST /api/calls` returns `402 { code: "INSUFFICIENT_COINS" }`; if a later minute fails, the call ends with reason `insufficient_balance`. Ringing is free. Calls require realtime presence (both sides online over Socket.IO) as before. |
| **Gift** (`POST /api/gifts/send`) | Eligible man | Woman recipient | Debits sender's coins (exact catalogue price, never negative), credits recipient `GIFT_EARNING` diamonds (`floor(price * earnBps / 10000)`) when `giftEarningEnabled`, and records the gift in history. Response includes `diamondsCredited` and the sender's new coin balance. Non-eligible pairs keep the legacy coin credit. Insufficient coins is rejected with the existing error and no balance change. |
| **Coin purchase** | Buyer | — | Admin-managed package pricing; coins credited only by verified payment/webhook as before. `CHAT_CHARGE` was added to the wallet transaction filters and `features.chatChargesEnabled` / `chatRateCoins` / call rates are exposed by wallet endpoints. |

All mutations use `prisma.$transaction` with conditional `updateMany` guards (`balance >= amount`) and unique idempotency keys on ledger rows, so concurrent requests, retries or duplicate webhooks cannot double-charge or double-credit.

### Identity verification (KYC) & withdrawals

Diamonds are visible on **Profile → Diamonds & earnings** for every account; earning/withdrawal actions are women-only.

1. **KYC** (`GET/POST /api/economy/kyc`): a woman submits `{ legalName, idType: PASSPORT | NATIONAL_ID | DRIVERS_LICENSE, idNumber, country?, phone? }`. The record starts `PENDING`; an admin reviews it with `POST /api/admin/kyc/:id/review { status: "VERIFIED" | "REJECTED", note }` (`note` required for rejection). Rejected users can resubmit (record returns to `PENDING`). Responses mask the ID number and show only the last characters to the user; the admin sees the submitted details. Only metadata is stored — **no ID document images are uploaded or stored** in this module.
2. **Withdrawal request** (`POST /api/economy/withdrawals`): body `{ diamonds, method, accountName, accountNumber, bankName?, note?, idempotencyKey }`. Validations: woman-only; `withdrawalsEnabled`; KYC `VERIFIED` when `requireKyc` (distinct `403` messages for missing/pending/rejected KYC); method enabled by admin; account name/number lengths (bank name required for bank transfer); `diamonds >= minWithdrawalDiamonds`; `diamonds <= available`; converted payout at least `$0.01`; `idempotencyKey` 8–120 characters. On success, diamonds are **reserved atomically** in the same transaction: `DiamondWallet.balance -= diamonds`, `pending += diamonds`, and a `WITHDRAWAL` hold entry (`-diamonds`) is written. The row snapshots conversion (`diamondsPerUsd`, `feeBps`, gross/net/fee USD cents) and the payout account details. Replaying the same `idempotencyKey` returns the same request with `alreadyProcessed: true` and never double-reserves.
3. **Admin review**: queue at `GET /api/admin/withdrawals` (filter `status`, `search`, pagination) with user, KYC status and full payout details.
   - `POST /api/admin/withdrawals/:id/approve` → `APPROVED` (still reserved).
   - `POST /api/admin/withdrawals/:id/paid` with `{ payoutReference }` (2–120 characters) → `PAID`: `pending -= diamonds`, `lifetimeWithdrawn += diamonds`; the admin must enter the **real** payout/transaction reference. Missing/invalid reference returns `400`.
   - `POST /api/admin/withdrawals/:id/reject` with `{ adminNote }` (2+ characters) → `REJECTED`: reserved diamonds are refunded (`balance += diamonds`, `pending -= diamonds`) with a `WITHDRAWAL_REFUND` ledger entry.
   - Each transition uses a conditional `updateMany` on the current status; repeating an already-applied transition returns `alreadyProcessed: true` without side effects. Only `PENDING` requests can move to `APPROVED` or `REJECTED`; only `APPROVED` can move to `PAID`.
   - User cancel: `POST /api/economy/withdrawals/:id/cancel` is allowed only while `PENDING`, releases the reservation back to `balance`, marks `CANCELLED`, and is idempotent for an already `CANCELLED` request (returns `alreadyProcessed: true`, no second refund); cancelling an `APPROVED`/`PAID`/`REJECTED` request returns `409`.
4. **My withdrawals** (`GET /api/economy/withdrawals`): paged list of the signed-in woman's requests with status, diamonds, USD payout, payout reference (when paid), admin note (when rejected) and timestamps. Payout account numbers are masked.

**Diamond ledger types** (`DiamondTransactionType`): `EARNING`, `GIFT_EARNING`, `WITHDRAWAL`, `WITHDRAWAL_REFUND`, `ADJUSTMENT` (used for the seeded `nova` balance, explicitly labelled "Seeded demo diamond balance for local testing (not earned from payments)"). Transaction history (`GET /api/economy/diamonds/transactions?type=&take=&skip=`) is paged, filterable and shows counterparty, amount, balance after and timestamps.

### Admin dashboard & role

- `User.role` (`USER` default, `ADMIN`) plus `AdminGuard` (runs after `JwtAuthGuard` and re-reads role/status from the database, so revoking admin access or suspending an account takes effect immediately even with an unexpired token). Non-admins receive `403 "Admin access required"`; unauthenticated requests remain `401`.
- Seeded admin `pulseadmin` (see Test accounts). Set `ADMIN_SEED_PASSWORD` before `npm run prisma:seed` to override the default password. **Change it before sharing or deploying the database.**
- The **Economy admin dashboard** opens from Profile → **Economy admin dashboard** (the entry is only shown to users with `role = ADMIN`, sourced from the profile API / `/api/economy/rates` viewer flags). Ten tabs, modelled on the SOYO-style back office (queue-first overview, quick actions, moderation, support, ledgers and audit):
  - **Overview** — quick actions (Reports, Support, Transactions, Audit log, Announcement), live users/gender counts, circulating coins, coins spent, circulating/pending diamonds, lifetime earned/withdrawn, paid coin revenue and purchases, withdrawal counts and USD by status, KYC counts, moderation counts (open reports/support tickets, suspended/banned users), a 14-day analytics card (paid revenue, coins spent, purchases, diamonds earned, payouts, new users/women, reports filed), open moderation/support previews, pending withdrawal/KYC previews, recent audit trail and the SOYO research note.
  - **Settings** — edit all `EconomySettings` fields (toggles, rates, earn share %, diamonds per `$1`, minimum withdrawal, fee %, payout methods, payout note) with validation and live save.
  - **Packages** — list, create, edit, deactivate/reactivate coin packages (price, coins, bonus, product id, description, popular flag, sort order).
  - **Payouts** — withdrawal queue with status filter/search, approve, mark paid with real reference, reject with admin note, and full account details for payout execution.
  - **KYC** — pending/all KYC submissions, verify or reject with note.
  - **Users** — search by username/name/email, filter by role (`ALL`/`ADMIN`/`USER`) and status (`ALL`/`ACTIVE`/`SUSPENDED`/`BANNED`), view coin balance, diamond balance/pending, KYC status, lifetime earned/withdrawn and withdrawal counts. **View & manage** opens a user sheet with full profile/KYC metadata, recent coin and diamond ledgers, withdrawals, and guarded actions: adjust coins/diamonds (signed whole number, required reason, never below zero, writes an `ADJUSTMENT` ledger entry + audit + realtime balance update), change account status (suspend/ban require a reason, revoke refresh tokens, cannot target yourself), and promote/remove admin (cannot target yourself; never removes the last active admin).
  - **Reports** — moderation queue from user reports (`OPEN`/`RESOLVED`/`DISMISSED`/`ALL`) with reporter/reported user, reason, details and reported post; resolve as Dismiss, Warn, Remove post (deletes the post and cascades its reports), Suspend user or Ban user, with optional note. Suspend/ban revokes refresh tokens.
  - **Support** — support ticket inbox (`OPEN`/`IN_PROGRESS`/`RESOLVED`/`CLOSED`/`ALL`) with type, user, subject, message and timestamp; move tickets between open, in progress, resolved, closed and reopened.
  - **Transactions** — global coin and diamond ledger with type filter and user search, paged load-more, balance after and admin actor; plus coin purchase history with provider, price, package snapshot, status and failure reason.
  - **Audit** — newest-first admin audit log of the last 100 recorded actions with admin, target, details and timestamp.

### API summary (all require `Authorization: Bearer <accessToken>`, `/api` prefix)

**User economy endpoints**

| Method | Endpoint | Notes |
| --- | --- | --- |
| `GET` | `/api/economy/rates` | Effective billing rates, diamond earn percent, conversion, minimum withdrawal, enabled payout methods with labels, payout note, `researchNote`, and `viewer: { isWoman, isAdmin, canEarnDiamonds, canWithdrawDiamonds }` |
| `GET` | `/api/economy/diamonds` | Diamond dashboard: `wallet` (`balance`, `pending`, `available`, `lifetimeEarned`, `lifetimeWithdrawn`), `conversion` (rate, min withdrawal USD, fee, `balanceUsdCents`, summary), `eligibility`, `rules`, `kyc`, recent `transactions`, recent `withdrawals` |
| `GET` | `/api/economy/diamonds/transactions?type=&take=&skip=` | Paged diamond history; `type` = `ALL`, `EARNING`, `GIFT_EARNING`, `WITHDRAWAL`, `WITHDRAWAL_REFUND`, `ADJUSTMENT`; returns `items`, `total`, `hasMore`, `wallet`, `filters` |
| `GET` / `POST` | `/api/economy/kyc` | Get own KYC status (masked) / submit or resubmit KYC (women only) |
| `GET` / `POST` | `/api/economy/withdrawals` | List own withdrawal requests / create a request (`201`, reserves diamonds atomically; `alreadyProcessed: true` on idempotent replay) |
| `POST` | `/api/economy/withdrawals/:id/cancel` | Cancel a `PENDING` request and release reserved diamonds (idempotent) |

**Admin endpoints** (`AdminGuard`: `ADMIN` role + active account; `403` otherwise)

| Method | Endpoint | Notes |
| --- | --- | --- |
| `GET` | `/api/admin/overview` | Live stats, pending withdrawals/KYC, counts, `analytics` (14-day buckets + totals), `openReports`/`openReportsTotal`/`reportCounts`, `openSupportTickets`/`openSupportTicketsTotal`/`ticketCounts`, recent audit, `settings`, `researchNote` |
| `GET` / `PATCH` | `/api/admin/settings` | Read / update `EconomySettings` (validated: integer rate ranges, `diamondEarnBps` 0–10,000, `diamondsPerUsd` 1–10,000,000, `minWithdrawalDiamonds` ≥ 1, `withdrawalFeeBps` 0–5,000, non-empty subset of supported payout methods) |
| `GET` / `POST` | `/api/admin/packages` | List all packages / create a package (`409` on duplicate id) |
| `PATCH` / `DELETE` | `/api/admin/packages/:id` | Update a package / deactivate it (soft delete: `active = false`; seeded default packages can be re-activated/edited) |
| `GET` | `/api/admin/withdrawals?status=&search=&take=&skip=` | Withdrawal queue with user, KYC state, full payout account details, counts and `total` |
| `POST` | `/api/admin/withdrawals/:id/approve` | `PENDING → APPROVED` (idempotent: `alreadyProcessed`) |
| `POST` | `/api/admin/withdrawals/:id/paid` | `APPROVED → PAID` with `{ payoutReference }` (required, real reference; idempotent) |
| `POST` | `/api/admin/withdrawals/:id/reject` | `PENDING/APPROVED → REJECTED` with `{ adminNote }` (required); refunds reserved diamonds (idempotent) |
| `GET` | `/api/admin/kyc?status=&take=&skip=` | KYC submissions with counts |
| `POST` | `/api/admin/kyc/:id/review` | `{ status: "VERIFIED" \| "REJECTED", note }`; note required when rejecting |
| `GET` | `/api/admin/users?q=&role=&status=&take=&skip=` | Search users with coin/diamond balances, KYC status, lifetime earned/withdrawn, withdrawal count; optional role/status filters |
| `GET` | `/api/admin/users/:id` | User detail: profile, balances, KYC record, recent coin and diamond ledger entries and withdrawals |
| `POST` | `/api/admin/users/:id/adjust` | `{ currency: "COINS" \| "DIAMONDS", amount, reason }` - signed non-zero whole number, reason required, balance never goes negative; writes an `ADJUSTMENT` ledger entry, audit log and realtime balance update |
| `PATCH` | `/api/admin/users/:id/status` | `{ status: "ACTIVE" \| "SUSPENDED" \| "BANNED", reason? }` - reason required for suspended/banned; rejects self-targeting; revokes refresh tokens |
| `PATCH` | `/api/admin/users/:id/role` | `{ role: "USER" \| "ADMIN" }` - rejects self-targeting and removing the last active admin |
| `GET` | `/api/admin/reports?status=&take=&skip=` | Moderation report queue with counts (`OPEN`/`RESOLVED`/`DISMISSED`/`ALL`) and reporter/reported/post details |
| `POST` | `/api/admin/reports/:id/resolve` | `{ action: "DISMISS" \| "WARN" \| "REMOVE_POST" \| "SUSPEND_USER" \| "BAN_USER", note? }` - closes the report; remove post deletes it, suspend/ban revokes refresh tokens |
| `GET` | `/api/admin/support-tickets?status=&take=&skip=` | Support ticket inbox with counts (`OPEN`/`IN_PROGRESS`/`RESOLVED`/`CLOSED`/`ALL`) |
| `PATCH` | `/api/admin/support-tickets/:id` | `{ status }` - move a ticket between open, in progress, resolved, closed |
| `GET` | `/api/admin/transactions?currency=&type=&q=&take=&skip=` | Global coin (`CHAT_CHARGE`, `CALL_CHARGE`, `GIFT_SENT`, `GIFT_RECEIVED`, `COIN_PURCHASE`, `ADJUSTMENT`, ...) or diamond ledger with type filter and user search |
| `GET` | `/api/admin/purchases?status=&take=&skip=` | Coin purchase history with user, package snapshot, provider, price and status |
| `GET` | `/api/admin/analytics?days=` | Daily buckets (up to 90 days, default 14) with revenue, purchases, coins spent, diamonds earned, payouts, new users/women and reports, plus totals |
| `POST` | `/api/admin/notifications/broadcast` | `{ title, body?, audience: "ALL" \| "WOMEN" \| "MEN" }` - sends a `SYSTEM` notification to active users (chunked) and returns the recipient count |
| `GET` | `/api/admin/audit?take=&skip=` | Admin audit log entries (`action`, `targetType`, `targetId`, `details`, admin, timestamp) |

Audit actions recorded: `ECONOMY_SETTINGS_UPDATED`, `COIN_PACKAGE_CREATED`, `COIN_PACKAGE_UPDATED`, `COIN_PACKAGE_DEACTIVATED`, `KYC_VERIFIED`, `KYC_REJECTED`, `WITHDRAWAL_APPROVED`, `WITHDRAWAL_PAID`, `WITHDRAWAL_REJECTED`, `USER_COINS_ADJUSTED`, `USER_DIAMONDS_ADJUSTED`, `USER_STATUS_UPDATED`, `USER_ROLE_UPDATED`, `REPORT_RESOLVED`, `SUPPORT_TICKET_UPDATED`, `NOTIFICATION_BROADCAST`.

**Changes to existing endpoints**

- `POST /api/chat/conversations/:id/messages` — optional `billing` in the response for eligible charged messages; `402 INSUFFICIENT_COINS` rolls back message creation.
- `POST /api/gifts/send` — returns `diamondsCredited` and debits/credits for eligible pairs (legacy behavior otherwise).
- `POST /api/calls`, `/accept`, `/end` — billing notes above (`402 INSUFFICIENT_COINS`, `insufficient_balance` end reason, `billing` fields on call payloads).
- `GET /api/wallet/transactions` — accepts `CHAT_CHARGE` in addition to previous filters; `features` now includes `callChargesEnabled` (now driven by the economy settings, `true` by default), `chatChargesEnabled`, `chatRateCoins`, `voiceRateCoinsPerMinute`, `videoRateCoinsPerMinute`; `GET /api/wallet/dashboard` reflects the same features.
- `GET /api/wallet/packages`, `GET /api/wallet/store`, `POST /api/wallet/purchases*` — read active packages from `CoinPackageConfig`; 503 setup messages still list the missing env variables.

### Mobile screens

| Screen | Flutter file | What it does |
| --- | --- | --- |
| Diamond earnings | `mobile/lib/screens/diamond_wallet_screen.dart` | Women's (and visible to all with honest eligibility notice) diamond balance, USD value, pending/lifetime figures, KYC status, conversion & minimum-withdrawal summary from live rates, rate card for chat/voice/video with earn share, research note, recent transactions and quick actions **Diamond transactions**, **Request withdrawal**, **Verify identity (KYC)**. Reachable from Profile → **Diamonds & earnings** and the Wallet dashboard diamond card. |
| Diamond transactions | `mobile/lib/screens/diamond_transactions_screen.dart` | Paged, filterable diamond ledger with `DiamondTransactionTile` (type label/colour/icon, signed amount, balance after, counterparty, date, reference), loading/error/empty states and load-more. |
| KYC | `mobile/lib/screens/kyc_screen.dart` | Legal name, ID type, ID number, optional country/phone; shows current status (`NONE`, `PENDING`, `VERIFIED`, `REJECTED` with reviewer note), allows resubmission for `PENDING`/`REJECTED`, explains masking and that no document image is uploaded. |
| Withdraw | `mobile/lib/screens/withdraw_screen.dart` | Shows available diamonds and USD estimate, validates against the live minimum and payout methods, collects method, account name/number, bank name (when required) and note, generates an idempotency key per submission so double taps never double-reserve, and lists recent requests with status, payout reference / admin note and **Cancel** for `PENDING` rows. |
| Wallet dashboard | `mobile/lib/screens/wallet_dashboard_screen.dart` | Adds a real diamond card (balance, USD value, eligibility) and links to Diamond earnings/transactions; coin purchase packages now come from the admin-managed catalogue. |
| Coin balance (men) | `mobile/lib/screens/coin_balance_screen.dart` | Minimal screen opened from a man's Profile **Coins** entry: shows only the real remaining coin balance (with live balance updates, pull-to-refresh and honest error/retry). No diamonds, rewards, purchases or transactions. |
| Wallet transactions | `mobile/lib/screens/wallet_transactions_screen.dart` + `mobile/lib/utils/wallet_helpers.dart` | Adds `CHAT_CHARGE` (Chat charges filter, chat-bubble icon, honest labels) and hides it unless `features.chatChargesEnabled`; call charges filter follows the live `callChargesEnabled` flag. |
| Economy admin | `mobile/lib/screens/admin/admin_dashboard_screen.dart` (shell + overview), `admin_settings_screen.dart`, `admin_packages_screen.dart`, `admin_payouts_screen.dart`, `admin_kyc_screen.dart`, `admin_users_screen.dart`, `admin_user_detail_sheet.dart`, `admin_reports_screen.dart`, `admin_support_screen.dart`, `admin_transactions_screen.dart`, `admin_audit_screen.dart` | Ten-tab admin dashboard described above; every mutation calls the real admin API, shows server errors inline, and refreshes data after success. |
| Profile entries | `mobile/lib/screens/profile_screen.dart` | Men (`gender = Man`) see only a **Coins** entry (opens the coin-balance-only screen) and no **Diamonds & earnings** entry. Women and other genders keep **Coins & wallet** and **Diamonds & earnings** untouched. **Economy admin dashboard** only when the profile payload reports `role == ADMIN` (server-enforced regardless of UI). |
| Shared helpers | `mobile/lib/utils/economy_helpers.dart`, `mobile/lib/widgets/diamond_transaction_tile.dart`, `mobile/lib/api/pulse_api.dart`, `mobile/lib/api/chat_socket.dart` | Formatting/validation helpers (rates, USD conversion, diamond amounts, statuses, labels), transaction tile widget, `PulseApi` economy/admin methods and realtime `chat:ready` / presence hooks used for online call eligibility tests. |

### Schema & migration

- Migration `backend/prisma/migrations/20261229020000_coin_diamond_economy` adds:
  - `User.role` (`UserRole`: `USER`, `ADMIN`) and relation fields for the models below.
  - `DiamondWallet` (1:1 per user: `balance`, `pending`, `lifetimeEarned`, `lifetimeWithdrawn`) and `DiamondLedgerEntry` (`EARNING`, `GIFT_EARNING`, `WITHDRAWAL`, `WITHDRAWAL_REFUND`, `ADJUSTMENT`; amount, balanceAfter, counterparty, snapshot `earnBps`, idempotency key, metadata) — appends only, unique idempotency keys prevent duplicates.
  - `EconomySettings` (single `default` row with all rates/flags/fees), `CoinPackageConfig` (admin-managed packages), `CallBilling` (per call + `minuteIndex` unique, coins, diamonds, timestamps), `KycProfile` (per user, status `PENDING`/`VERIFIED`/`REJECTED`), `WithdrawalRequest` (reference, idempotency key, diamonds, USD math snapshot, status `PENDING`/`APPROVED`/`PAID`/`REJECTED`/`CANCELLED`, payout method/account snapshot, payout reference, admin note, timestamps) and `EconomyAuditLog`.
  - `TransactionType` gains `CHAT_CHARGE` and `ADJUSTMENT` (the latter applied by migration `20261231000000_admin_adjustment`).
- Seeder updates: `pulseadmin` (`ADMIN`, password `ADMIN_SEED_PASSWORD ?? 'Pulse!123'`), default `EconomySettings`, 7 default packages, and `nova`'s 6,500 diamonds as a logged `ADJUSTMENT` (not `EARNING`). `nova` keeps 250 coins, `kai` keeps 100 coins / 0 diamonds.

### Configuration (`backend/.env`)

| Variable | Purpose |
| --- | --- |
| `ADMIN_SEED_PASSWORD` | Optional seed-time override for the `pulseadmin` password. If unset the seed uses `Pulse!123`; **change it before seeding or change the password afterwards**. |
| `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `WEB_APP_URL` | Real web checkout for admin-priced coin packages. Without them, `POST /api/wallet/purchases` returns `503` and names the missing variables. |
| `GOOGLE_PLAY_PACKAGE_NAME`, `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | Real Google Play Billing verification for the package product ids (default `pulse_coins_20000` … `pulse_coins_1000000`; update product ids if you change packages). Missing credentials → `503`. |
| `APPLE_BUNDLE_ID`, `APPLE_ISSUER_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`, `APPLE_IAP_ENVIRONMENT` | Real App Store verification for the same product ids. Missing credentials → `503`. |

No secrets are committed; `backend/.env` stays untracked.

### Honest limitations

- **SOYO's diamond earning share, official diamonds→USD conversion, global minimum withdrawal and fee schedule are not publicly confirmed.** The shipped values are configurable defaults (50% earn share, 5,000 diamonds = `$1`, 5,000 diamond minimum, 0% fee), surfaced as such in the API/UI. Change them in Admin → Settings if you have official figures.
- **No live payment credentials are configured in this environment**, so paid coin purchases cannot complete live; checkout returns honest `503` messages with setup hints. Package pricing, coin balances, chat/call/gift billing, diamonds, KYC and manual payouts all run live without payment credentials.
- **Payouts are manual.** `mark paid` requires the admin to enter the real transaction reference from the bank/PayPal/GCash/Payoneer/USDT payout; Pulse does not call a payout API or pretend a payout succeeded. No automatic fee withholding or tax handling is implemented beyond the configurable `withdrawalFeeBps`.
- **KYC is metadata review only** (legal name, ID type/number, optional country/phone). No ID image upload, OCR or third-party verification provider is integrated; an admin verifies or rejects each submission.
- **Diamond earning/withdrawals are women-only**, as specified; non-binary and other gender values are not eligible and keep legacy behavior.
- **No self-referral or fake-earning paths**: earnings only come from eligible man→woman charges committed inside the billing transactions; seeded diamonds are an explicit `ADJUSTMENT` marked "not earned from payments".

### Verification

```powershell
# Backend
cd backend
npm run build
npm test -- --runInBand        # 15 suites, 216 tests passing (economy, admin-ops, auth password recovery + email delivery)

# Mobile
cd ../mobile
C:\src\flutter\bin\flutter.bat analyze                 # 0 errors (pre-existing warnings/info in unrelated screens)
C:\src\flutter\bin\flutter.bat test                    # 194 tests passing (incl. auth_password_reset_test.dart)
C:\src\flutter\bin\flutter.bat build web --release --no-wasm-dry-run
```

Live verification performed against the seeded database, live backend (`http://localhost:3000`) and Flutter web build (`http://localhost:8080`):

- **API E2E harness (90/90 checks passed)** using throwaway `e2e_man`, `e2e_poor`, `e2e_woman`, `e2e_woman2` accounts and both raw Socket.IO connections for online call tests:
  - Seeded state: `nova` Woman 250 coins / 6,500 diamonds / no KYC; `kai` Man 100 coins / 0 diamonds; `pulseadmin` role `ADMIN`; non-admins get `403` on `/api/admin/overview`, `/api/admin/settings`, `/api/admin/users`.
  - Admin overview/settings/package create-update-deactivate/audit; invalid settings (`chatRateCoins=0`, empty payout methods) rejected `400`; duplicate package id `409`.
  - Purchases: `WEB_GATEWAY` and `GOOGLE_PLAY` return honest `503` with env hints and no balance change; store packages show the 7 admin-managed packages.
  - Chat: man→woman message charged 30 coins / +15 diamonds, ledger filter `CHAT_CHARGE` works; poor man (100 coins) charged for 3 messages (balance 10), 4th message → `402 INSUFFICIENT_COINS`, balance unchanged, message count grew only by the paid message.
  - Gifts: man→woman 30-coin `doughnut` gift → +15 diamonds; poor man with 10 coins rejected with no balance change.
  - Calls: voice call accepted and billed per started minute (250 coins / +125 diamonds), `CallBilling` unique per minute; poor man with 10 coins → `402 INSUFFICIENT_COINS` at start.
  - KYC: reject requires note; resubmit → `PENDING`; verify → `VERIFIED`; admin KYC queue/counts.
  - Withdrawals: below-minimum (`4,999` → `400`), unsupported method `400`, above-balance `400`; request reserves 5,000; idempotency replay returns same request (`alreadyProcessed`); hold ledger `-5000`; cancel refunds; idempotent cancel; kyc/approval-state guards; admin queue shows user/KYC/account; approve → paid without reference `400`; paid with real reference; repeated transitions `alreadyProcessed`; second request paid, third rejected with note and refunded; final wallet balance `B - 5000` (`7,200` = 12,200 − 5,000), `pending 0`, `lifetimeWithdrawn 5000`, `lifetimeEarned 200`; stats `PAID=1`, `REJECTED=1`.
  - Admin users search, overview stats, audit log contains settings/package/KYC/withdrawal actions.
  - Fixture cleanup removed all `e2e_*` users, ledger rows, audit rows and packages; economy settings were restored (`chatRateCoins=30`, billing enabled) and seeded state verified (`nova` 250/6,500, `kai` 100/0, 7 packages).
- **Password recovery live check** (migration `20270101000000_password_reset` applied, backend rebuilt/restarted and web rebuilt): **Login** shows **Forgot password?**; the eye button changes the password input from `type=password` to `type=text` and back (`Show password` / `Hide password`); **Create account** mode shows Password + Confirm password with separate eye buttons and blocks mismatches with inline `Passwords do not match.`; **Recover password → Reset password** works for a generic email response and shows the code / new password / confirm password fields with independent eye buttons, resend countdown and inline validation. API E2E against a throwaway `resetcheck` user with an inserted hashed reset code confirmed `POST /api/auth/reset-password` returns `201 {reset:true}`, the old password returns `401`, the new password returns `201` with tokens, `emailVerified` becomes `true`, the old refresh token is revoked and the reset code is deleted; unknown emails get the same generic forgot-password response without sending mail, and throwaway data was removed afterwards.
- **Flutter tests** (`auth_password_reset_test.dart`, `economy_helpers_test.dart`, `economy_smoke_test.dart`, `admin_economy_smoke_test.dart`, wallet helper tests + existing suites) - 194 passed (password reset tests cover eye toggles on sign-in/create-account/sign-up/reset/account-security, confirm-password mismatch, forgot-password validation and honest 503 errors, full recover → reset flow, wrong-code errors, resend cooldown and prefilled return to sign-in; admin smoke covers user filters/manage sheet adjust/status/role, reports, support, transactions/purchases, audit, analytics and broadcast; economy smoke covers the men-only **Coins** profile entry and coin-balance-only screen, and verifies the woman profile stays unchanged). Backend tests (`auth.service.spec.ts`, `email.service.spec.ts` + suite) - 216 passed, including reset code hashing, generic unknown-email response, cooldown/replacement, rollback on SMTP failure, expiry, 5-attempt lockout, single use, session revocation, email verification on reset and configurable TTL/cooldown/attempts.
- **Live browser verification** at `http://localhost:8080` with the rebuilt web bundle:
  - Logged in as `pulseadmin` → Profile shows **Economy admin dashboard** → Overview tab renders live stats (501 users, 239 women, coins in wallets, 6,500 diamonds, pending queues empty, audit) from `/api/admin/overview`; Settings tab renders all editable inputs (chat 30, voice 250, video 1,000, earn share, diamonds per `$1`, minimum withdrawal, fee) with live values.
  - Logged in as `nova` → Profile shows **Diamonds & earnings** (no admin dashboard entry) → renders `6,500 diamonds ≈ $1.30`, lifetime earned 0, withdrawn 0, live conversion/minimum note, rate card, **Request withdrawal** / **Verify identity (KYC)** buttons and the seeded `ADJUSTMENT` ledger row labelled as not earned from payments.
  - **Admin expansion live check** (after migration `20261231000000_admin_adjustment`, backend rebuild and web rebuild): `pulseadmin` opens the 10-tab Economy admin; Overview shows the new quick actions, 14-day analytics card, moderation counts and open reports/support previews from real API data; **Reports**, **Support**, **Transactions** (coins/diamonds/purchases) and **Audit** (32 real recorded actions) load from `/api/admin/*` with HTTP 200; **Users** filters by role/status and searches `nova`; the **View & manage** sheet shows Nova's real 250 coins / 6,500 diamonds, recent diamond ledger, KYC state and guarded action buttons (adjust coins/diamonds, change status, make admin).
  - **Men-only coin profile live check** (rebuilt web): logged in as man `moses` → Profile shows only the **Coins** entry (no **Coins & wallet**, no **Diamonds & earnings**); tapping **Coins** opens a screen showing only `Coin balance 0 coins`. Logged in as woman `nova` → Profile still shows **Coins & wallet** and **Diamonds & earnings**, and Diamonds & earnings opens the full live diamond wallet.
- Seed balances were never spent during verification; throwaway accounts were used for all mutations and deleted afterwards.
