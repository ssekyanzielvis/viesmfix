# Manual Configuration

This project requires the following external configuration. Do not commit real secrets.

## Supabase

1. Open the project SQL editor.
2. Run `supabase/schema.sql`, then `supabase/enterprise_schema.sql`, then `supabase/cloudflare_stream_migration.sql`, and finally `supabase/notifications_feedback_migration.sql`.
3. Confirm that `movies`, `video_assets`, `upload_sessions`, `content_rights`, and `cloudflare_webhook_events` exist.
4. Confirm RLS is enabled on the new tables. FastAPI must connect with a server-side service role/database connection; the Flutter client must not write these tables directly.
5. Rotate any credentials that have ever been committed to a repository or shared in logs.

The final migration creates persistent `notifications` and `notification_preferences` tables. The Flutter notification preference screen reads and writes these records through FastAPI; the admin dashboard sends global broadcasts through the authenticated notification API.

Required backend variables:

- `SUPABASE_URL`: project URL.
- `SUPABASE_ANON_KEY`: public client key.
- `SUPABASE_SERVICE_KEY`: server-only service role key where required.
- `SUPABASE_JWT_SECRET`: only when HS256 verification is enabled.
- `DATABASE_URL`: pooled PostgreSQL connection string.

Verify with `GET /health` and an authenticated admin request.

## TMDB

Set `TMDB_API_KEY` in the backend deployment secret store. The backend uses it for admin search/import and catalog fallback. Never put this key in Flutter or the React bundle. Verify with the admin TMDB search screen and inspect that the backend returns `tmdb_available: true`.

## Cloudflare Stream

Create a Cloudflare API token scoped to the target account with only the Stream permissions required for:

- Creating direct upload URLs.
- Reading Stream video details.
- Creating signed playback tokens.

Set:

- `CLOUDFLARE_ACCOUNT_ID`: Cloudflare account ID.
- `CLOUDFLARE_STREAM_TOKEN`: server-only API token.
- `CLOUDFLARE_STREAM_WEBHOOK_SECRET`: webhook signing secret, when enabled by the Stream webhook configuration.

Do not use `mock` values in production. Verify by creating a direct-upload session with an authorized small test video and checking that the returned upload URL is accepted by Cloudflare.

## Cloudflare Stream webhook

Configure a webhook in the Cloudflare Stream dashboard targeting the deployed backend webhook endpoint documented by the backend route. Store the signing secret only as `CLOUDFLARE_STREAM_WEBHOOK_SECRET`. Verify with a provider-delivered test event and confirm one row is written to `cloudflare_webhook_events` and the matching `video_assets` row changes state only once.

The current endpoint is `POST /api/v1/streaming/cloudflare/webhook`.

## Flutter API URL

For desktop/web:

```powershell
flutter run --dart-define=BACKEND_API_URL=http://localhost:8000/api/v1
```

For an Android emulator, use `http://10.0.2.2:8000/api/v1`. For a physical device, use the development machine's LAN IP and ensure port 8000 is reachable. Production builds must use the HTTPS API origin.

## Admin CMS

Set `VITE_API_BASE_URL` to the backend `/api/v1` origin before building the dashboard. Ensure the logged-in Supabase session is present and the user's role is one of the explicitly permitted content-admin roles. Verify that unauthorized users receive HTTP 403 from the backend, not merely a hidden UI control.

The resumable upload flow calls `POST /api/v1/admin/catalog/movies/{movie_id}/cloudflare-upload` to create a direct-upload session, then uploads the file directly to the returned Cloudflare Tus URL. The backend never receives the movie bytes.

Support staff review feedback through `GET /api/v1/admin/feedback/tickets` and update ticket status through `PUT /api/v1/admin/feedback/tickets/{ticket_id}`. The dashboard must use an authenticated admin/support session.

## Authorized test content

Use only a movie or short test video that the platform operator owns or is authorized to distribute. Do not use copyrighted feature films as upload fixtures. Confirm upload, processing, publication, signed playback, unpublication, and replacement using that authorized asset.

## Deployment checklist

- Store all secrets in the hosting provider's secret manager.
- Rotate the credentials currently present in any local `.env` files.
- Configure HTTPS and CORS for the actual app and CMS origins.
- Configure Redis/Celery only if background processing is enabled.
- Apply database migrations before enabling the upload UI.
- Confirm public catalog endpoints exclude unpublished or unready assets.
- Confirm a revoked/expired playback token cannot start a stream.
