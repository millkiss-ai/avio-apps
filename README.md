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

## Test accounts

The seed creates 500 accounts:

- Main account: `nova@pulse.local` / `Pulse!123`
- Test accounts: `test001@pulse.test` through `test498@pulse.test`
- Shared test password: `Pulse!123`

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
