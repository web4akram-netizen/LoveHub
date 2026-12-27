import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/spinning_refresh_button.dart';
import '../../notifications/widgets/notification_bell_button.dart';
import '../../profile/utils/profile_repository.dart';
import '../utils/feed_repository.dart';
import '../widgets/compose_post_sheet.dart';
import '../widgets/feed_skeleton.dart';
import '../widgets/pagination_footer.dart';
import '../widgets/post_card.dart';

/// Called when the user wants to open a DM from a post.
typedef FeedMessageHandler = void Function(
  String userId,
  String userName,
  String userAvatarUrl,
);

class FeedScreen extends StatefulWidget {
  const FeedScreen({
    super.key,
    this.onMessageUser,
    this.onOpenNotifications,
    this.unreadNotifications = 0,
  });

  final FeedMessageHandler? onMessageUser;
  final VoidCallback? onOpenNotifications;
  final int unreadNotifications;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final _repo = FeedRepository();
  final _scrollController = ScrollController();
  List<FeedPost>? _posts;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _loadMoreError;
  DateTime? _nextBeforeCreatedAt;
  String? _nextBeforeId;
  int _pageToken = 0;
  String? _error;
  bool _posting = false;
  String _myName = '';
  String _myAvatarUrl = '';

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
    _loadMe();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_loadMoreError != null) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 320) {
      unawaited(_loadMore());
    }
  }

  void _scheduleFillCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (!_hasMore || _loading || _loadingMore || _loadMoreError != null) {
        return;
      }
      final position = _scrollController.position;
      if (position.pixels >= position.maxScrollExtent - 320) {
        unawaited(_loadMore());
      }
    });
  }

  Future<void> _loadMe() async {
    try {
      final profile = await ProfileRepository().loadMyProfile();
      if (!mounted) return;
      setState(() {
        _myName = profile.displayName;
        _myAvatarUrl = profile.avatarUrl;
      });
    } catch (_) {
      // Composer works fine without the optional avatar preview.
    }
  }

  Future<void> _load() async {
    final token = ++_pageToken;
    _loadingMore = false;
    setState(() {
      _loading = true;
      _error = null;
      _loadMoreError = null;
    });
    try {
      final page = await _repo.loadPage();
      if (!mounted || token != _pageToken) return;
      setState(() {
        _posts = page.posts;
        _hasMore = page.hasMore;
        _nextBeforeCreatedAt = page.nextBeforeCreatedAt;
        _nextBeforeId = page.nextBeforeId;
      });
      _scheduleFillCheck();
    } catch (_) {
      if (!mounted || token != _pageToken) return;
      setState(() => _error = 'Could not load the feed. Pull to retry.');
      if (_posts != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not refresh the feed. Please retry.'),
            ),
          );
      }
    } finally {
      if (mounted && token == _pageToken) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final cursorCreatedAt = _nextBeforeCreatedAt;
    final cursorId = _nextBeforeId;
    if (cursorCreatedAt == null || cursorId == null) return;
    final token = _pageToken;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final page = await _repo.loadPage(
        beforeCreatedAt: cursorCreatedAt,
        beforeId: cursorId,
      );
      if (!mounted || token != _pageToken) return;
      setState(() {
        final existing = {
          for (final post in _posts ?? const <FeedPost>[]) post.id,
        };
        final additions = [
          for (final post in page.posts)
            if (!existing.contains(post.id)) post,
        ];
        _posts = [...?_posts, ...additions];
        _hasMore = page.hasMore;
        _nextBeforeCreatedAt = page.nextBeforeCreatedAt;
        _nextBeforeId = page.nextBeforeId;
      });
      _scheduleFillCheck();
    } catch (_) {
      if (!mounted || token != _pageToken) return;
      setState(() => _loadMoreError = 'Could not load more posts. Tap to retry.');
    } finally {
      if (mounted && token == _pageToken) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _retryLoadMore() {
    setState(() => _loadMoreError = null);
    unawaited(_loadMore());
  }

  Future<void> _compose() async {
    final result = await showModalBottomSheet<ComposeResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (_) => const ComposePostSheet(),
    );
    if (result == null || _posting) return;

    setState(() => _posting = true);
    try {
      await _repo.createPost(
        body: result.body,
        imageBytes: result.imageBytes,
        imageExtension: result.imageExtension,
      );
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not publish your post.')),
      );
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final posts = _posts ?? const <FeedPost>[];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              BrandHeader(
                title: 'LoveHub',
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                actions: [
                  if (widget.onOpenNotifications != null)
                    NotificationBellButton(
                      unreadCount: widget.unreadNotifications,
                      onTap: widget.onOpenNotifications!,
                    ),
                  SpinningRefreshButton(
                    spinning: _loading,
                    onTap: _load,
                    tooltip: 'Refresh feed',
                  ),
                ],
              ),
              _buildComposer(context),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.primary,
                  backgroundColor: AppColors.surfaceHigh,
                  child: _buildBody(context, posts),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposer(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        radius: 20,
        onTap: _posting ? null : _compose,
        child: Row(
          children: [
            AvatarCircle(
              name: _myName,
              imageUrl: _myAvatarUrl,
              radius: 21,
              showRing: false,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                'Share a thought or photo…',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 13.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SoftIconButton(
              icon: Icons.image_outlined,
              onTap: _posting ? null : _compose,
              size: 36,
              iconSize: 18,
              color: AppColors.accent,
            ),
            const SizedBox(width: 8),
            GradientButton(
              label: _posting ? 'Posting' : 'Post',
              onPressed: _posting ? null : _compose,
              expand: false,
              height: 36,
              radius: 11,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              fontSize: 12.5,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, List<FeedPost> posts) {
    if (_loading && _posts == null) {
      return const FeedSkeletonList();
    }

    if (_error != null && _posts == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 70),
          EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'Connection hiccup',
            message: _error!,
            actionLabel: 'Retry',
            onAction: _load,
          ),
        ],
      );
    }

    if (posts.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 60),
          EmptyState(
            icon: Icons.dynamic_feed_outlined,
            title: 'No posts yet',
            message: 'Be the first to share something with the community.',
            actionLabel: 'Create your first post',
            onAction: _posting ? null : _compose,
          ),
        ],
      );
    }

    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      itemCount: posts.length + 1,
      itemBuilder: (context, index) {
        if (index == posts.length) {
          return FeedPaginationFooter(
            loading: _loadingMore,
            error: _loadMoreError,
            hasMore: _hasMore,
            onRetry: _retryLoadMore,
          );
        }
        final post = posts[index];
        final handler = widget.onMessageUser;
        return PostCard(
          key: ValueKey(post.id),
          post: post,
          onMessage: handler == null
              ? null
              : () => handler(
                    post.authorId,
                    post.authorName,
                    post.authorAvatarUrl,
                  ),
          onUpdated: (updated) {
            if (!mounted) return;
            setState(() {
              _posts = [
                for (final item in _posts ?? const <FeedPost>[])
                  if (item.id == updated.id) updated else item,
              ];
            });
          },
          onDeleted: () {
            if (!mounted) return;
            setState(() {
              _posts = [
                for (final item in _posts ?? const <FeedPost>[])
                  if (item.id != post.id) item,
              ];
            });
          },
        );
      },
    );
  }
}
