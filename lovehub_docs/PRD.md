# PRD — LoveHub (Zero-Budget MVP)

## Core Screens & States
1. Splash & Welcome (Create Account, Log In, 18+ notice)
2. Email Input / Auth (Email + 18+ checkbox; OTP email)
3. Email OTP Verification (6-digit code with Gmail clipboard paste + long-press paste, resend timer, `is_email_verified`)
4. Profile Setup (User ID `@handle`, full name, DOB 18+, gender, short bio, 1 required photo)
5. Discover (Nearby list with distance, online status, direct Message CTA; dreamy Discover menu)
6. Feed (Text & photo posts only, no video)
7. Chats Overview (Inbox, unread counts, `Waiting for reply` status badge)
8. Chat Room + Locked State (Reply-Gate: max 5 unreplied messages for non-connected chats; unlimited when connected)
9. User Profile View (User ID `@handle`, name, bio, interests, Block/Report)
10. My Profile & Safety Settings (Edit profile, User ID copy/edit, online toggle, hide approximate distance, blocked list, themes, delete/logout)

Edge/Empty States: Reply-Gate locked (non-connected chats), No Nearby Users, Block/Report confirmation, User ID already taken.

## Business & Safety Rules
- **Email Gate:** Disposable/temp email domains are blocked; OTP requests are rate-limited.
- **Daily DM Quota:** Unlimited daily DMs (no daily new-DM cap; legacy quota tables/columns are not enforced).
- **Reply-Gate:** Max **5** consecutive unreplied messages in a conversation with a non-connected user, enforced server-side on text and media sends (`REPLY_GATE_LOCKED`). Accepted connections chat without the 5-message limit; disconnecting immediately reverts to the 5-message gate. A reply resets the streak.
- **User Identity:** Every account has a unique case-insensitive User ID (`@handle`, normalized lowercase `[a-z0-9._]`, length 3–24) alongside display `full_name`. The existing `auth.users` UUID primary key stays intact for foreign keys and RLS; handle availability is checked server-side and unique indexing prevents duplicates.
- **Blocks:** Mutual invisibility across Discover, Feed, and Chat.
- **Distance Privacy:** If `hide_approximate_distance` is true, omit or round exact `km` in queries.
- **App Updates:** Mandatory update dialog remains blocking; "Maybe Later" is offered per-session only for eligible optional updates.
