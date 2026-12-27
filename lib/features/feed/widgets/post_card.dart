import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/media_viewer_screen.dart';
import '../../../core/widgets/skeleton.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../utils/feed_repository.dart';
import 'compose_post_sheet.dart';

class PostCard extends StatefulWidget {
  const PostCard({
    super.key,
    required this.post,
    this.onMessage,
    this.onSavedChanged,
    this.onUpdated,
    this.onDeleted,
  });

  final FeedPost post;
  final VoidCallback? onMessage;
  final ValueChanged<bool>? onSavedChanged;
  final ValueChanged<FeedPost>? onUpdated;
  final VoidCallback? onDeleted;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  final _repo = FeedRepository();
  late bool _liked;
  late int _likeCount;
  bool _likeBusy = false;
  bool _savedBusy = false;
  bool _menuBusy = false;
  late bool _saved;
  late String _body;
  late String _imageUrl;

  String? get _myId => Supabase.instance.client.auth.currentUser?.id;
  bool get _isOwner => _myId != null && _myId == widget.post.authorId;

  @override
  void initState() {
    super.initState();
    _liked = widget.post.likedByMe;
    _likeCount = widget.post.likeCount;
    _saved = widget.post.savedByMe;
    _body = widget.post.body;
    _imageUrl = widget.post.imageUrl;
  }

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id) {
      _liked = widget.post.likedByMe;
      _likeCount = widget.post.likeCount;
      _saved = widget.post.savedByMe;
      _savedBusy = false;
      _body = widget.post.body;
      _imageUrl = widget.post.imageUrl;
    } else {
      if (oldWidget.post.body != widget.post.body) {
        _body = widget.post.body;
      }
      if (oldWidget.post.imageUrl != widget.post.imageUrl) {
        _imageUrl = widget.post.imageUrl;
      }
      if (!_likeBusy &&
          (oldWidget.post.likeCount != widget.post.likeCount ||
              oldWidget.post.likedByMe != widget.post.likedByMe)) {
        _liked = widget.post.likedByMe;
        _likeCount = widget.post.likeCount;
      }
      if (!_savedBusy && oldWidget.post.savedByMe != widget.post.savedByMe) {
        _saved = widget.post.savedByMe;
      }
    }
  }

  Future<void> _toggleLike() async {
    if (_likeBusy) return;
    final wasLiked = _liked;
    final previousCount = _likeCount;
    final nextCount = previousCount + (wasLiked ? -1 : 1);
    setState(() {
      _likeBusy = true;
      _liked = !wasLiked;
      _likeCount = nextCount < 0 ? 0 : nextCount;
    });
    try {
      if (wasLiked) {
        await _repo.unlikePost(widget.post.id);
      } else {
        await _repo.likePost(widget.post.id);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _liked = wasLiked;
        _likeCount = previousCount;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not update like. Please retry.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  void _openLikers() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PostLikersSheet(
        postId: widget.post.id,
        initialCount: _likeCount,
      ),
    );
  }

  Future<void> _toggleSaved() async {
    if (_savedBusy) return;
    final wasSaved = _saved;
    final nextSaved = !wasSaved;
    setState(() {
      _savedBusy = true;
      _saved = nextSaved;
    });
    try {
      if (nextSaved) {
        await _repo.savePost(widget.post.id);
      } else {
        await _repo.unsavePost(widget.post.id);
      }
      if (!mounted) return;
      widget.onSavedChanged?.call(nextSaved);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              nextSaved
                  ? 'Saved. Open Profile → Saved to view it anytime.'
                  : 'Removed from saved posts.',
            ),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saved = wasSaved);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not update saved posts. Please retry.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _savedBusy = false);
    }
  }

  Future<void> _editPost() async {
    if (_menuBusy) return;
    final result = await showModalBottomSheet<ComposeResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (_) => ComposePostSheet(
        initialBody: _body,
        initialImageUrl: _imageUrl,
        isEditing: true,
      ),
    );
    if (result == null || !mounted || _menuBusy) return;
    setState(() => _menuBusy = true);
    try {
      final newImageUrl = await _repo.updatePost(
        postId: widget.post.id,
        body: result.body,
        imageBytes: result.imageBytes,
        imageExtension: result.imageExtension,
        removeImage: result.removeImage,
      );
      if (!mounted) return;
      final updated = widget.post.copyWith(
        body: result.body,
        imageUrl: newImageUrl ?? _imageUrl,
      );
      setState(() {
        _body = updated.body;
        _imageUrl = updated.imageUrl;
      });
      widget.onUpdated?.call(updated);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Post updated.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not update your post. Please retry.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _menuBusy = false);
    }
  }

  Future<void> _deletePost() async {
    if (_menuBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete post?'),
        content: const Text(
          'This permanently removes your post. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _menuBusy) return;
    setState(() => _menuBusy = true);
    try {
      await _repo.deletePost(widget.post.id);
      if (!mounted) return;
      widget.onDeleted?.call();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Post deleted.')));
    } catch (_) {
      if (!mounted) return;
      setState(() => _menuBusy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not delete your post. Please retry.'),
          ),
        );
    }
  }

  void _openImage() {
    if (_imageUrl.trim().isEmpty) return;
    unawaited(
      openMediaViewer(
        context,
        imageUrl: _imageUrl,
        title: widget.post.authorName,
      ),
    );
  }

  void _share() {
    final text = widget.post.body.isEmpty
        ? '${widget.post.authorName} shared a photo on LoveHub'
        : '${widget.post.authorName} on LoveHub: ${widget.post.body}';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Post copied — ready to share!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final post = widget.post;

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AvatarCircle(
                name: post.authorName,
                imageUrl: post.authorAvatarUrl,
                radius: 23,
                showRing: false,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      post.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _timeAgo(post.createdAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (_isOwner) ...[
                const SizedBox(width: 6),
                if (_menuBusy)
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  PopupMenuButton<String>(
                    tooltip: 'Post options',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      color: AppColors.textSecondary,
                      size: 22,
                    ),
                    color: AppColors.surfaceHigh,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: AppColors.border),
                    ),
                    onSelected: (value) {
                      if (value == 'edit') {
                        unawaited(_editPost());
                      } else if (value == 'delete') {
                        unawaited(_deletePost());
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem<String>(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: AppColors.primaryLight,
                            ),
                            SizedBox(width: 10),
                            Text('Edit post'),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppColors.error,
                            ),
                            SizedBox(width: 10),
                            Text(
                              'Delete post',
                              style: TextStyle(color: AppColors.error),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ] else if (widget.onMessage != null) ...[
                const SizedBox(width: 8),
                GradientButton(
                  label: 'Message',
                  onPressed: widget.onMessage,
                  expand: false,
                  height: 34,
                  radius: 11,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  fontSize: 12,
                ),
              ],
            ],
          ),
          if (_body.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _body,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14.5,
                height: 1.5,
                color: AppColors.textPrimary.withOpacity(0.95),
              ),
            ),
          ],
          if (_imageUrl.isNotEmpty) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _openImage,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Image.network(
                    _imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: AppColors.surfaceHigh,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.textMuted,
                        size: 34,
                      ),
                    ),
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const SkeletonLoader(
                        child: SkeletonBox(
                          width: double.infinity,
                          height: null,
                          radius: 0,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          InkWell(
            onTap: _openLikers,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.favorite_rounded,
                    size: 14,
                    color: _likeCount > 0
                        ? AppColors.primary
                        : AppColors.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '$_likeCount Likes',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: _likeCount > 0
                          ? AppColors.primaryLight
                          : AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 3),
                        Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(vertical: 6),
            color: AppColors.borderSoft.withOpacity(0.8),
          ),
          Row(
            children: [
              _ActionButton(
                icon: _liked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                label: _liked ? 'Liked' : 'Like',
                active: _liked,
                onTap: () => _toggleLike(),
              ),
              const SizedBox(width: 18),
              if (widget.onMessage != null)
                _ActionButton(
                  icon: Icons.mode_comment_outlined,
                  label: 'Reply DM',
                  onTap: widget.onMessage!,
                ),
              const Spacer(),
              _IconAction(
                icon: Icons.share_outlined,
                tooltip: 'Share',
                onTap: _share,
              ),
              const SizedBox(width: 6),
              _IconAction(
                icon: _saved
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                tooltip: _saved ? 'Remove bookmark' : 'Save post',
                active: _saved,
                onTap: _toggleSaved,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _timeAgo(DateTime time) {
    final diff = DateTime.now().difference(time.toLocal());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${time.day}/${time.month}/${time.year}';
  }
}

/// Bottom sheet listing everyone who liked a post.
class _PostLikersSheet extends StatefulWidget {
  const _PostLikersSheet({
    required this.postId,
    required this.initialCount,
  });

  final String postId;
  final int initialCount;

  @override
  State<_PostLikersSheet> createState() => _PostLikersSheetState();
}

class _PostLikersSheetState extends State<_PostLikersSheet> {
  final _repo = FeedRepository();
  List<PostLiker>? _likers;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final likers = await _repo.loadLikers(widget.postId);
      if (!mounted) return;
      setState(() => _likers = likers);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load likes. Please retry.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openProfile(PostLiker liker) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UserProfileScreen(
          userId: liker.id,
          initialName: liker.displayName,
          initialAvatarUrl: liker.avatarUrl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final likers = _likers ?? const <PostLiker>[];
    final maxHeight = MediaQuery.of(context).size.height * 0.68;

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration:       BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.textMuted.withOpacity(0.35),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                      Icon(
                  Icons.favorite_rounded,
                  size: 19,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Liked by',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: AppColors.primary.withOpacity(0.32),
                    ),
                  ),
                  child: Text(
                    '${_loading ? widget.initialCount : likers.length} Likes',
                    style: TextStyle(
                      color: AppColors.chipText,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(child: _buildBody(theme, likers)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, List<PostLiker> likers) {
    if (_loading && _likers == null) {
      return SkeletonLoader(
        child: ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 4,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: const [
                SkeletonCircle(size: 44),
                SizedBox(width: 12),
                SkeletonBox(width: 140, height: 13, radius: 6),
              ],
            ),
          ),
        ),
      );
    }

    if (_error != null && _likers == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (likers.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
                  Icon(
              Icons.favorite_border_rounded,
              size: 34,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 8),
            Text(
              'No likes yet',
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Be the first to like this post.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textMuted,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.only(top: 2, bottom: 6),
      itemCount: likers.length,
      separatorBuilder: (_, __) => Container(
        height: 1,
        color: AppColors.borderSoft.withOpacity(0.7),
      ),
      itemBuilder: (context, index) {
        final liker = likers[index];
        return InkWell(
          onTap: () => _openProfile(liker),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
            child: Row(
              children: [
                AvatarCircle(
                  name: liker.displayName,
                  imageUrl: liker.avatarUrl,
                  radius: 21,
                  showRing: false,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    liker.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                      Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.textSecondary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: color,
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Icon(
            icon,
            size: 20,
            color: active ? AppColors.primary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
