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

After adding discovery columns, re-run the Prisma migration and seed:

```powershell
cd backend
npm run prisma:migrate
npm run prisma:seed
```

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
