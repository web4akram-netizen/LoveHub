import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import '../../profile/screens/user_profile_screen.dart';
import '../utils/chat_repository.dart';
import '../utils/chat_read_store.dart';
import '../widgets/chat_skeletons.dart';
import '../widgets/message_bubble.dart';

enum _LockReason { replyGate }

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.otherUserId,
    required this.otherUserName,
    this.otherUserAvatarUrl = '',
    this.conversationId,
  });

  final String otherUserId;
  final String otherUserName;
  final String otherUserAvatarUrl;
  final String? conversationId;

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _repo = ChatRepository();
  final _readStore = ChatReadStore();
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  String? _conversationId;
  String? _meId;
  List<ChatMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  bool _refreshing = false;
  String? _loadError;
  String? _sendError;
  _LockReason? _lock;
  bool _lastSenderIsMe = false;
  int _unrepliedStreak = 0;
  String? _lastMarkedMessageId;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _meId = Supabase.instance.client.auth.currentUser?.id;
    _conversationId = widget.conversationId;
    _bootstrap();
    // Polling every 5s: schema.sql does not enable realtime for chat tables.
    _poll = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refresh(silent: true),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      var convId = _conversationId;
      convId ??= await _repo.findConversationId(widget.otherUserId);
      if (!mounted) return;
      if (convId == null) {
        setState(() => _loading = false);
        return;
      }
      _conversationId = convId;
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Could not load this chat.';
      });
    }
  }

  Future<void> _refresh({bool silent = false}) async {
    final convId = _conversationId;
    if (convId == null || _refreshing) return;
    _refreshing = true;
    if (!silent) {
      setState(() {
        _loading = _messages.isEmpty;
        _loadError = null;
      });
    }
    try {
      final results = await Future.wait<dynamic>([
        _repo.loadMessages(convId),
        _repo.loadConversationState(convId),
      ]);
      if (!mounted) return;

      final messages = results[0] as List<ChatMessage>;
      final state = results[1] as ConversationState?;
      final lastSenderIsMe = state?.lastSenderId == _meId;
      final streak = state?.unrepliedStreak ?? 0;
      final gateLocked =
          lastSenderIsMe && streak >= ChatRepository.replyGateLimit;

      setState(() {
        _messages = messages;
        _loading = false;
        _loadError = null;
        _lastSenderIsMe = lastSenderIsMe;
        _unrepliedStreak = streak;
        if (gateLocked) {
          _lock = _LockReason.replyGate;
        } else if (_lock == _LockReason.replyGate) {
          // Someone replied (or state reset) -> unlock.
          _lock = null;
        }
      });

      _markReadIfNeeded(convId);
      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _loading = false;
          _loadError = 'Could not load messages.';
        });
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _markReadIfNeeded(String convId) async {
    if (_messages.isEmpty) return;
    final lastId = _messages.last.id;
    if (lastId == _lastMarkedMessageId) return;
    _lastMarkedMessageId = lastId;
    await _readStore.markRead(convId);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  Future<void> _openProfile() async {
    final blocked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => UserProfileScreen(
          userId: widget.otherUserId,
          initialName: widget.otherUserName,
          initialAvatarUrl: widget.otherUserAvatarUrl,
        ),
      ),
    );
    if (blocked == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _sending || _lock != null) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _sendError = null;
    });

    try {
      final result = await _repo.sendMessage(
        recipientId: widget.otherUserId,
        body: text,
      );
      if (!mounted) return;

      if (result.ok) {
        _inputController.clear();
        _conversationId = result.conversationId ?? _conversationId;
        setState(() => _lock = null);
        await _refresh(silent: true);
      } else if (result.isReplyGateLocked) {
        setState(() => _lock = _LockReason.replyGate);
      } else if (result.isBlocked) {
        setState(() => _sendError = 'You cannot message this user.');
      } else if (result.error == 'SELF_MESSAGE') {
        setState(() => _sendError = 'You cannot message yourself.');
      } else if (result.error == 'UNAUTHENTICATED') {
        setState(() => _sendError = 'Session expired. Please log in again.');
      } else {
        setState(() => _sendError = 'Message could not be sent.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _sendError = 'Message could not be sent. Please retry.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: LoveHubBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildHeader(theme),
              Expanded(child: _buildMessages(theme)),
              _buildBottom(theme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 9),
      decoration: BoxDecoration(
        color: AppColors.background.withOpacity(0.35),
        border: Border(
          bottom: BorderSide(color: AppColors.borderSoft.withOpacity(0.9)),
        ),
      ),
      child: Row(
        children: [
          HeaderIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            onTap: () => Navigator.of(context).maybePop(),
            tooltip: 'Back',
          ),
          const SizedBox(width: 2),
          Expanded(
            child: InkWell(
              onTap: _openProfile,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 3,
                ),
                child: Row(
                  children: [
                    AvatarCircle(
                      name: widget.otherUserName,
                      imageUrl: widget.otherUserAvatarUrl,
                      radius: 20,
                      showRing: false,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.otherUserName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Tap to view profile',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessages(ThemeData theme) {
    if (_loading) {
      return const ChatMessagesSkeleton();
    }

    if (_loadError != null && _messages.isEmpty) {
      return Center(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load chat',
          message: _loadError!,
          actionLabel: 'Retry',
          onAction: _refresh,
        ),
      );
    }

    if (_messages.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppGradients.cardElevated,
                  border: Border.all(
                    color: AppColors.primary.withOpacity(0.3),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.16),
                      blurRadius: 26,
                      spreadRadius: -4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.waving_hand_rounded,
                  size: 36,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Say hello to ${widget.otherUserName}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'You can send up to ${ChatRepository.replyGateLimit} messages '
                'before they reply. Once they reply, you can send '
                '${ChatRepository.replyGateLimit} more.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary.withOpacity(0.8),
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final message = _messages[index];
        return MessageBubble(
          message: message,
          isMine: message.senderId == _meId,
        );
      },
    );
  }

  Widget _buildBottom(ThemeData theme) {
    final lock = _lock;

    if (lock != null) {
      const limit = ChatRepository.replyGateLimit;
      final message = 'You reached $limit unreplied messages. '
          'You can continue once ${widget.otherUserName} replies.';

      return SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            gradient: AppGradients.cardElevated,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.primary.withOpacity(0.38),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.16),
                blurRadius: 22,
                offset: const Offset(0, 8),
                spreadRadius: -4,
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary.withOpacity(0.14),
                  border: Border.all(
                    color: AppColors.primary.withOpacity(0.35),
                  ),
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  size: 21,
                  color: AppColors.primaryLight,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.hourglass_bottom_rounded,
                          size: 15,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'Waiting for reply • $limit/$limit sent',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: AppColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary.withOpacity(0.85),
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_lastSenderIsMe && _unrepliedStreak > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: AppColors.warning.withOpacity(0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.hourglass_bottom_rounded,
                      size: 13,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Waiting for reply • $_unrepliedStreak/'
                        '${ChatRepository.replyGateLimit} sent',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.warning,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_sendError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _sendError!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh.withOpacity(0.92),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: TextField(
                      controller: _inputController,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sending ? null : _send(),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 14,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Message ${widget.otherUserName}',
                        hintStyle: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.textMuted.withOpacity(0.85),
                          fontSize: 13.5,
                        ),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _sending ? null : _send,
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: AppGradients.primaryButton,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.4),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                          spreadRadius: -3,
                        ),
                      ],
                    ),
                    child: Center(
                      child: _sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
