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

The seed creates 500 accounts:

- Main account: `nova@pulse.local` / `Pulse!123`
- Test accounts: `test001@pulse.test` through `test498@pulse.test`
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
| `EMAIL_CODE_SECRET` | Secret for code hashing (falls back to `JWT_ACCESS_SECRET`); set a long random value in production |

Provider examples:

- **Gmail**: `SMTP_HOST=smtp.gmail.com`, `SMTP_PORT=465`, `SMTP_SECURE=true`, `SMTP_USER=you@gmail.com`, `SMTP_PASS=<16-character app password>` (requires 2-step verification; a regular account password will not work).
- **SendGrid**: `SMTP_HOST=smtp.sendgrid.net`, `SMTP_PORT=587`, `SMTP_SECURE=false`, `SMTP_USER=apikey`, `SMTP_PASS=<SendGrid API key>`.
- **Brevo**: `SMTP_HOST=smtp-relay.brevo.com`, `SMTP_PORT=587`, `SMTP_SECURE=false`, `SMTP_USER=<Brevo login>`, `SMTP_PASS=<SMTP key>`.
- **Mailtrap sandbox (testing only)**: `SMTP_HOST=sandbox.smtp.mailtrap.io`, `SMTP_PORT=2520`, `SMTP_SECURE=false`, `SMTP_USER=<user>`, `SMTP_PASS=<password>`.
- **Local capture server** (development): any SMTP server on `127.0.0.1:1025` with no `SMTP_USER`/`SMTP_PASS`.

Honest limits:

- Until `SMTP_HOST` and `SMTP_FROM` are configured, `POST /api/auth/register` and `POST /api/auth/resend-verification` return `503` with `Email delivery is not configured. Set SMTP_HOST and SMTP_FROM (plus SMTP_USER and SMTP_PASS when your provider requires authentication) in backend/.env and restart the API.` No account is created and no code is faked.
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
