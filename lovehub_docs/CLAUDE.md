# CLAUDE.md — LoveHub Working Rules

## Project Overview
Build **LoveHub**, a minimalist, ad-free dating & social mobile app on a **$0 initial budget**.
- **Frontend:** Flutter (Dart) with `supabase_flutter`
- **Backend & DB:** Supabase (PostgreSQL, Auth, Realtime, Storage, RLS, SQL RPC)
- **Auth (Phase 1):** Email login + 6-digit Email OTP verification (18+ required). Phone/SMS OTP is deferred to future paid scaling.

## Coding Standards
- Work one module at a time (`auth`, `onboarding`, `discover`, `feed`, `chat`, `profile`).
- Keep diffs small; do not rewrite unrelated files.
- Never hardcode API keys or secrets; use environment/config injection.
- Enforce all abuse/quota/privacy rules server-side via SQL RPC + RLS, never client-only checks.

## Folder Structure
```text
lib/
├── core/
│   ├── theme/app_theme.dart
│   └── guards/auth_guard.dart
├── features/
│   ├── auth/
│   ├── onboarding/
│   ├── discover/
│   ├── feed/
│   ├── chat/
│   └── profile/
└── main.dart
```
