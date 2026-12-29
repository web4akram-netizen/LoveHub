# Next-Stage Feature Prep (Planning Only)

Status: **Scaffolding only.** Do not create or apply database migrations for
these features until migration `016_audit_reply_gate_grants_locking.sql` is
applied and verified on the live project. Existing security, unlimited daily
DM, 5-message Reply-Gate, disconnect revert, and per-session "Maybe Later"
update popup must stay unchanged.

## 1. Three-tier post visibility (`public`, `connections`, `custom`)

### Target behavior

- `public`: visible to every signed-in user who is not blocked (current
  behavior).
- `connections`: visible to the author, accepted connections of the author,
  and nobody else. Use the canonical `public.user_connections` status
  (`accepted`) in either direction; disconnected/declined/pending pairs never
  qualify.
- `custom`: visible to the author and the explicitly selected users only.
  Empty selection means author-only.
- Mutual blocks always override visibility, including for `custom` selections.
- Existing posts default to `public`; changing visibility on an existing post
  updates it without deleting the post or its stored image.

### Proposed future schema (not created yet)

- Add `visibility text not null default 'public'` to `public.posts` with a
  check constraint for `public`, `connections`, `custom`.
- Add `public.post_custom_audiences(post_id uuid, viewer_id uuid, primary key
  (post_id, viewer_id))` with cascading foreign keys to `posts` and `users`.
- Update the future migration's post `SELECT` RLS policy to combine the
  existing mutual-block rule with the visibility rule. Keep write policies for
  the author only.
- Filter Feed/detail queries through RLS; never rely on a client-side filter.
- Do not alter the active schema now. When scheduled, create the next numbered
  migration after `016` and add PGlite tests for all three tiers, blocked
  overrides, custom empty lists, and connection removal.

### Flutter TODO

- [ ] Add a `PostVisibility` enum in the feed feature with labels `Public`,
      `Connections`, `Custom`.
- [ ] Add a segmented control in `ComposePostSheet`, defaulting to `Public`.
- [ ] Build a custom-audience picker from accepted connections with search,
      selected-count summary, and empty-state copy.
- [ ] Show a small visibility badge on post cards/detail for non-public posts.
- [ ] Allow the author to edit visibility later, reusing the same picker.
- [ ] Add loading/error/retry states for the custom audience list.
- [ ] Keep feed pagination and existing skeleton components intact.

### Acceptance checklist

- [ ] Non-connected users cannot read `connections` posts via API or UI.
- [ ] Selected custom users can read them; unselected users cannot.
- [ ] Blocks hide posts even when a custom row exists.
- [ ] Author can always read their own posts.
- [ ] Removing a connection revokes `connections` access immediately.

## 2. Post/chat image lightbox + download

Current base already exists: `lib/core/widgets/media_viewer_screen.dart`
provides a full-screen `InteractiveViewer` and gallery/document download used
by post cards and chat image bubbles. This stage is about finishing the
remaining polish without regressing private chat media.

### Planned polish

- [ ] Support a multi-image gallery (`List<String> imageUrls`, initial index)
      with swipe/page indicator if posts or chats gain multiple images.
- [ ] Add Hero transition from thumbnail to viewer; keep pinch-zoom,
      double-tap zoom, and tap-to-dismiss/back behavior.
- [ ] For private `chat-media`, resolve/download from a fresh short-lived signed
      URL instead of replaying an expired URL.
- [ ] If `imageBytes` is already loaded, download those bytes instead of
      re-fetching the URL.
- [ ] Detect file extension/MIME when saving; keep `Gal` gallery save with the
      existing documents-directory fallback.
- [ ] Show progress while downloading, prevent duplicate taps, and show retry
      copy on failure or offline state.
- [ ] Keep download tooltip/labels in English and preserve dark rose/crimson
      styling via `AppColors`.
- [ ] Verify post images, avatar views, and private chat images all load with
      the correct signed/public URL source.

### Acceptance checklist

- [ ] Post image opens full-screen, zooms, and downloads successfully.
- [ ] Chat image opens full-screen, downloads through a valid signed URL, and
      never exposes a canonical URL in copy/share text.
- [ ] Expired signed URL shows a clear retry state and can refresh.
- [ ] Download denied/unavailable permission falls back without crashing.

## 3. Gender-categorized themes (Men / Women variations)

Current base already has `LoveHubThemeCategory.men` / `.women`, theme presets
that carry palette, font, icon pack, and chat background, and independent
`ThemeController` overrides for theme, font, chat background, and taskbar
icons. All presets must remain available to every user.

### Planned variation model

- [ ] Define explicit `Men` and `Women` variation metadata for colors, fonts,
      icons, and chat background assets while preserving the existing
      dark rose/crimson `lovehub_docs/UI-img/` visual direction.
- [ ] Treat gender as a **suggested default category** only; never lock a user
      out of any theme. Keep a neutral fallback for unset/other profiles.
- [ ] Pick the suggested default from the signed-in user's own profile gender
      without adding a new database column or sending gender to other users.
- [ ] Preserve separate user overrides: selecting a font, chat background, or
      taskbar icon pack must still win over the theme/gender default.
- [ ] Add assets under `assets/chat_backgrounds/` and register them in
      `pubspec.yaml` only when the feature is scheduled.
- [ ] Add `ThemeController` unit tests proving override preservation across
      category/theme switches and reload.

### Acceptance checklist

- [ ] Men and Women variations visibly differ in palette, font, icons, and chat
      background image.
- [ ] Every theme remains selectable by every gender.
- [ ] Existing saved theme/font/background/icon overrides survive app restart.
- [ ] No contrast regressions on auth, chat, feed, or profile screens.

## Shared verification before release

- [ ] Run `flutter analyze --no-pub` and `flutter test --no-pub`.
- [ ] Add/update unit/widget tests for each feature before enabling it.
- [ ] Run SQL tests in PGlite for any future migration before live apply.
- [ ] Keep all app UI/release-note strings in English; keep user-facing final
      summaries in Bengali when requested.
