import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../../core/widgets/spinning_refresh_button.dart';
import '../../feed/utils/feed_repository.dart';
import '../../feed/widgets/feed_skeleton.dart';
import '../../feed/widgets/post_card.dart';

/// The signed-in user's own posts with Edit and Delete actions.
class MyPostsScreen extends StatefulWidget {
  const MyPostsScreen({super.key});

  @override
  State<MyPostsScreen> createState() => _MyPostsScreenState();
}

class _MyPostsScreenState extends State<MyPostsScreen> {
  final _repo = FeedRepository();
  List<FeedPost>? _posts;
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
      final posts = await _repo.loadMyPosts();
      if (!mounted) return;
      setState(() => _posts = posts);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load your posts. Pull to retry.');
      if (_posts != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not refresh your posts. Please retry.'),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onUpdated(FeedPost updated) {
    if (!mounted) return;
    setState(() {
      _posts = [
        for (final item in _posts ?? const <FeedPost>[])
          if (item.id == updated.id) updated else item,
      ];
    });
  }

  void _onDeleted(String postId) {
    if (!mounted) return;
    setState(() {
      _posts = [
        for (final item in _posts ?? const <FeedPost>[])
          if (item.id != postId) item,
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
                              'My Posts',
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
                      tooltip: 'Refresh posts',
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
            title: 'Could not load your posts',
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
            icon: Icons.dynamic_feed_outlined,
            title: 'No posts yet',
            message: 'Share your first post from the Feed to see it here.',
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      itemCount: posts.length,
      itemBuilder: (context, index) {
        final post = posts[index];
        return PostCard(
          key: ValueKey('my-post-${post.id}'),
          post: post,
          onUpdated: _onUpdated,
          onDeleted: () => _onDeleted(post.id),
        );
      },
    );
  }
}
