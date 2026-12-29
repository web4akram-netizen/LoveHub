# LoveHub Docs Bundle

Contents:
- `CLAUDE.md` — Working rules, Flutter + Supabase stack, module-by-module workflow
- `PRD.md` — Screens, states, Email OTP auth, 5/5 daily DM quota, Reply-Gate (4–5 messages), privacy & block rules
- `DESIGN_SYSTEM.md` — Dark minimalist palette (`#0B0F19`, `#131A2A`, `#FF4D6D`, `#7C3AED`, `#22C55E`) and UI specs
- `NEXT_STAGE_TODO.md` — Planning-only TODO scaffold for post visibility tiers, image lightbox/download polish, and gender-categorized theme variations
- `schema.sql` — Supabase PostgreSQL tables, RLS policies, and `send_message_guarded` RPC

## First Prompt for Claude
Read `CLAUDE.md`, `PRD.md`, `DESIGN_SYSTEM.md`, and `schema.sql`. First, only generate `lib/core/theme/app_theme.dart`, `lib/core/guards/auth_guard.dart`, and `pubspec.yaml` dependencies for Flutter + `supabase_flutter`. Do not generate feature screens yet.
