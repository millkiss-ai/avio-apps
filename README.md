# Pulse

Pulse is an original social entertainment mobile app with a NestJS backend.
This repository is an MVP foundation for Android and iOS, with authentication,
profiles, discovery, posts, follows, real-time messaging hooks, and a secure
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
