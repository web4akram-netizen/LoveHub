# Design System — LoveHub

Default aesthetic: dark rose / crimson, matching `lovehub_docs/UI-img/` and
the shipped **Rose Crimson** theme in `lib/core/theme/lovehub_themes.dart`.
Alternate presets are available through the theme picker (Men/Women
categories) and all share the dark, glassy, high-contrast treatment.

## Default Color Tokens (Rose Crimson)
- Background: `#0F0A0D`
- Surface / Card: `#160F13`
- Elevated surface: `#1F151B`
- Primary Accent (CTA / active bubbles): `#FF2A55`
- Deep Primary: `#E91E63`
- Light Primary: `#FF4081`
- Accent (highlights / handles): `#FF7A99`
- Border: `#2D2027`
- Text primary: `#FFF7F9`
- Text secondary: `#D9C7CD`
- Text muted: `#9D8A91`
- Success: `#39E58C`
- Error: `#FF4D6D`
- Warning: `#FFB454`
- Secondary purple: `#A78BFA`

## Shipped Chat & Messaging Behavior
- Daily DMs are unlimited for all members (no daily new-DM cap).
- Non-connected chats use the server-enforced **5-message Reply-Gate**:
  after 5 consecutive unreplied messages the chat locks until the recipient
  replies. Accepted connections chat without that limit; disconnecting
  immediately reverts to the 5-message gate.
- Profile identity pairs the display name with a unique `@handle` User ID,
  rendered in the accent rose tone on Profile, Connections, and the Chat
  header without adding clutter to Nearby cards.

## Components & Copy
- Branding: approved interlocking-hearts logo (`assets/branding/lovehub_logo.png` / `GlowHeartMark`).
- Cards: glassy gradients with `16–24px` border radius; primary buttons and status badges: pill (`999px`); avatars: circular (`56px` in lists).
- Backgrounds: dark gradient base with soft rose/crimson radial glow; chat backgrounds from `assets/chat_backgrounds/`.
- Typography: Poppins default plus selectable theme fonts (Playfair Display, Cinzel, Quicksand, Cormorant Garamond, Montserrat).
- Language: Clean English UI labels; user-facing release summaries may be requested in Bengali.
- Tone: Calm, minimalist, respectful, zero ad clutter; dark rose/crimson contrast must stay legible across auth, discover, feed, chat, and profile screens.
