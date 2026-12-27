import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/spinning_refresh_button.dart';
import '../../chat/screens/chat_room_screen.dart';
import '../../feed/utils/feed_repository.dart';
import '../../feed/widgets/feed_skeleton.dart';
import '../../feed/widgets/pagination_footer.dart';
import '../../feed/widgets/post_card.dart';

/// Posts the signed-in user bookmarked from the Feed or from this screen.
class SavedPostsScreen extends StatefulWidget {
  const SavedPostsScreen({super.key});

  @override
  State<SavedPostsScreen> createState() => _SavedPostsScreenState();
}

class _SavedPostsScreenState extends State<SavedPostsScreen> {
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

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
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

  Future<void> _load() async {
    final token = ++_pageToken;
    _loadingMore = false;
    setState(() {
      _loading = true;
      _error = null;
      _loadMoreError = null;
    });
    try {
      final page = await _repo.loadSavedPostsPage();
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
      setState(() => _error = 'Could not load saved posts. Pull to retry.');
      if (_posts != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not refresh saved posts. Please retry.'),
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
      final page = await _repo.loadSavedPostsPage(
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
      setState(
        () => _loadMoreError = 'Could not load more saved posts. Tap to retry.',
      );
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

  void _openChat(FeedPost post) {
    Navigator.of(context)
        .push<void>(
          MaterialPageRoute(
            builder: (_) => ChatRoomScreen(
              otherUserId: post.authorId,
              otherUserName: post.authorName,
              otherUserAvatarUrl: post.authorAvatarUrl,
            ),
          ),
        )
        .then((_) {
      if (mounted) unawaited(_load());
    });
  }

  void _onSavedChanged(FeedPost post, bool saved) {
    if (saved) return;
    setState(() {
      _posts = [
        for (final item in _posts ?? const <FeedPost>[])
          if (item.id != post.id) item,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 12, 4),
                child: Row(
                  children: [
                    HeaderIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                      tooltip: 'Back',
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Row(
                        children: [
                          const GlowHeartMark(size: 30),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Saved Posts',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SpinningRefreshButton(
                      spinning: _loading,
                      onTap: _load,
                      tooltip: 'Refresh saved posts',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.primary,
                  backgroundColor: AppColors.surfaceHigh,
                  child: _buildBody(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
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
            title: 'Could not load saved posts',
            message: _error!,
            actionLabel: 'Retry',
            onAction: _load,
          ),
        ],
      );
    }

    final posts = _posts ?? const <FeedPost>[];
    if (posts.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 70),
          EmptyState(
            icon: Icons.bookmark_border_rounded,
            title: 'No saved posts yet',
            message:
                'Tap the bookmark icon on any post to keep it here for later.',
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
        return PostCard(
          key: ValueKey('saved-${post.id}'),
          post: post,
          onMessage: () => _openChat(post),
          onSavedChanged: (saved) => _onSavedChanged(post, saved),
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
