# JAAAGA platform

Flutter website + Android + iOS app for JAAAGA coworking (Jaaaga Info Solutions LLP), with member, admin/operator and partner areas, on a Supabase (Postgres) back end.

## Layout
- `app/` Flutter app (web, Android, iOS). Riverpod for state, go_router for navigation.
- `supabase/migrations/` database schema, row-level security, billing and auto-blocking rules.

## Run
```bash
cd app
flutter pub get
# Demo data (no back end):
flutter run -d chrome
# Live back end:
flutter run -d chrome --dart-define=SUPABASE_URL=https://<ref>.supabase.co --dart-define=SUPABASE_ANON_KEY=<publishable key>
flutter test
```

## Status
Step 1 of 4 (blueprint and design): schema, app shell and first screens. See the design doc for the full plan.
