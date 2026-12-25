# PRD — LoveHub (Zero-Budget MVP)

## Core Screens & States
1. Splash & Welcome (Create Account, Log In, 18+ notice)
2. Email Input / Auth (Email + 18+ checkbox + note that SMS OTP is future)
3. Email OTP Verification (6-digit code, resend timer, `is_email_verified`)
4. Profile Setup (Full name, DOB 18+, gender, short bio, 1 required photo)
5. Discover (Nearby list with distance, online status, `5/5 DM Left Today`, direct Message CTA)
6. Feed (Text & photo posts only, no video)
7. Chats Overview (Inbox, unread counts, `Waiting for reply` status badge)
8. Chat Room + Locked State (Reply-Gate: max 4–5 unreplied messages before lock)
9. User Profile View (Bio, interests, Block/Report)
10. My Profile & Safety Settings (Edit profile, online toggle, hide approximate distance, blocked list, delete/logout)

Edge/Empty States: Daily DM Limit Reached (5/5), No Nearby Users, Block/Report confirmation.

## Business & Safety Rules
- **Email Gate:** Disposable/temp email domains should be blocked where possible; rate-limit OTP requests.
- **Daily DM Quota:** Max **5** new DMs per user per day (server-enforced).
- **Reply-Gate:** Max **4–5** consecutive unreplied messages in a conversation; resets to `0` when the other user replies.
- **Blocks:** Mutual invisibility across Discover, Feed, and Chat.
- **Distance Privacy:** If `hide_approximate_distance` is true, omit or round exact `km` in queries.
