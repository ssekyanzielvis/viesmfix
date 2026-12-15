# ViesMFix Architecture Audit

## Current architecture

- **Client:** Flutter application using Riverpod, GoRouter, Dio, Supabase Auth, and `video_player`.
- **Backend:** FastAPI under `backend/app`, with async SQLAlchemy/PostgreSQL access and Supabase JWT authentication.
- **Database:** Supabase PostgreSQL. `schema.sql`, `enterprise_schema.sql`, and incremental migrations define catalog, media streams, subscriptions, watch history, live programming, and audit logs.
- **Administration:** React 19/Vite dashboard in `myadmin_cms`, using Axios and role-protected FastAPI admin routes.
- **External services:** TMDB metadata through backend proxies, API-Football for sports data, Supabase authentication, Cloudflare helper code for R2 and Stream tokens, and Redis/Celery scaffolding.

## Already implemented

- TMDB-backed catalog, search, details, credits, videos, and admin-only metadata import.
- Movie catalog, movie detail, watchlist, playback-progress, and continue-watching foundations.
- Admin roles, audit-log helper, catalog CRUD scaffolding, and local raw-file upload/transcoding task scaffolding.
- `media_streams.cloudflare_stream_id` field and a Cloudflare token helper.
- Supabase RLS for user-owned watch history and engagement data.
- Existing player controls and Windows simulated-player fallback.

## Material gaps

- Cloudflare Stream direct/resumable upload sessions are not implemented. Current admin upload sends the full file to FastAPI and dispatches a mocked/local Celery transcode path.
- Cloudflare processing webhooks, signature verification, idempotency, reconciliation, and asset state transitions are absent.
- `media_streams` is not a complete asset model: no upload-session relation, processing metadata, rights table, or reliable publication gate.
- Public catalog queries do not consistently require a published, ready video asset; TMDB fallback can expose metadata without platform availability.
- Playback currently returns a placeholder Cloudflare token and falls back to a public sample video. It does not enforce a published/ready asset or short-lived signed playback end to end.
- Admin movie pages include mock/static data in places and do not yet manage Cloudflare processing state.
- Tests are sparse; no focused backend tests cover TMDB import, upload authorization, webhook idempotency, publication, or playback authorization.
- Deployment configuration contains placeholder/mock provider values. Secrets must be rotated and moved out of tracked files.

## Security findings

- Provider credentials and database credentials have appeared in local environment files. Rotate any credentials that were committed or shared, then keep real values in an ignored deployment secret store.
- The Cloudflare Worker contains placeholder JWT/Turnstile values and decodes JWT payloads without signature verification at the edge. Origin verification must remain authoritative.
- Cloudflare Stream API credentials must remain server-side. The client should receive only a direct-upload URL or short-lived playback token.
- Existing fallback behavior can return public sample media when platform data is unavailable; production playback should fail closed for unpublished or unready content.
- Administrative endpoints rely on role claims and need integration tests for every content-management operation.

## Recommended implementation sequence

1. Apply `supabase/cloudflare_stream_migration.sql` and verify the existing catalog remains intact.
2. Add server-side Cloudflare direct-upload session creation and asset persistence.
3. Add signed webhook handling, idempotency, and status reconciliation.
4. Gate catalog publication and playback on `is_published` plus `video_assets.status = 'ready'`.
5. Replace the admin raw-file upload flow with direct browser-to-Cloudflare upload and status polling.
6. Add focused backend and CMS tests, then integrate player resume and signed playback renewal.
7. Complete deployment configuration and manual verification using authorized test media.

## Implemented in the current slice

- Added `supabase/cloudflare_stream_migration.sql` for movie publication fields, video assets, upload sessions, content rights, and webhook idempotency records.
- Added server-side Cloudflare direct-upload creation and status reconciliation routes.
- Added signed, timestamped, idempotent Cloudflare webhook processing.
- Added fail-closed playback authorization and a ready-asset publication gate.
- Updated the admin CMS to upload through resumable Tus directly to Cloudflare.
- Added `backend/.env.example`, `MANUAL_CONFIGURATION.md`, and webhook signature tests.
