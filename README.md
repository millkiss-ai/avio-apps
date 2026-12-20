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

## Mobile setup

```powershell
cd mobile
flutter pub get
flutter run
```
