import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/model/chat_model.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/reel_model.dart';
import 'package:ziesocial/model/user_profile_model.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/search_viewmodel.dart';

class _ShareRecipient {
  final int? conversationId;
  final int targetUserId;
  final String name;
  final String username;
  final String avatarUrl;
  final String? subtitle;

  const _ShareRecipient({
    this.conversationId,
    required this.targetUserId,
    required this.name,
    required this.username,
    required this.avatarUrl,
    this.subtitle,
  });

  String get displayName => name.isNotEmpty ? name : '@$username';

  factory _ShareRecipient.fromConversation(ConversationModel conv) {
    return _ShareRecipient(
      conversationId: conv.conversationId,
      targetUserId: conv.peer.id,
      name: conv.peer.name,
      username: conv.peer.username,
      avatarUrl: PostModel.resolveImageUrl(conv.peer.avatar ?? ''),
      subtitle: conv.lastMessage,
    );
  }

  factory _ShareRecipient.fromUser(UserSummaryModel user) {
    return _ShareRecipient(
      conversationId: null,
      targetUserId: user.id,
      name: user.name,
      username: user.username,
      avatarUrl: PostModel.resolveImageUrl(user.avatarUrl),
    );
  }
}

class SharePostBottomSheet extends StatefulWidget {
  final PostModel? post;
  final ReelModel? reel;
  final int currentUserId;

  const SharePostBottomSheet({
    super.key,
    this.post,
    this.reel,
    required this.currentUserId,
  }) : assert(
         (post != null) != (reel != null),
         'Harus menyertakan tepat satu antara post atau reel.',
       );

  @override
  State<SharePostBottomSheet> createState() => _SharePostBottomSheetState();
}

class _SharePostBottomSheetState extends State<SharePostBottomSheet> {
  bool get _isReel => widget.reel != null;
  String get _targetUsername =>
      widget.reel?.username ?? widget.post?.username ?? 'Pengguna';
  String get _targetCaption =>
      widget.reel?.caption ?? widget.post?.caption ?? '';
  String get _targetImageUrl =>
      widget.reel?.thumbnailUrl ?? widget.post?.imageUrl ?? '';

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  _ShareRecipient? _selectedRecipient;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ChatViewModel>().fetchConversations(
        userId: widget.currentUserId,
      );
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    context.read<SearchViewModel>().onKeywordChanged(
      value,
      viewerId: widget.currentUserId,
    );
  }

  void _clearSearchInput() {
    _searchController.clear();
    setState(() {});
    context.read<SearchViewModel>().clearSearch();
  }

  Future<void> _handleSend() async {
    final recipient = _selectedRecipient;
    if (recipient == null) return;

    final note = _noteController.text.trim();
    if (note.runes.length > ChatViewModel.maxMessageLength) {
      setState(() {
        _submitError =
            'Catatan terlalu panjang (maksimal ${ChatViewModel.maxMessageLength} karakter).';
      });
      return;
    }

    final chatVm = context.read<ChatViewModel>();
    if (chatVm.isSharingPost || chatVm.isSending) return;

    setState(() {
      _submitError = null;
    });

    final sentConversation = _isReel
        ? await chatVm.shareReelToChat(
            senderId: widget.currentUserId,
            reelId: widget.reel!.id,
            conversationId: recipient.conversationId,
            targetUserId: recipient.targetUserId,
            note: note,
          )
        : await chatVm.sharePostToChat(
            senderId: widget.currentUserId,
            postId: widget.post!.id,
            conversationId: recipient.conversationId,
            targetUserId: recipient.targetUserId,
            note: note,
          );

    if (!mounted) return;

    if (sentConversation != null) {
      Navigator.pop(context, sentConversation);
    } else {
      setState(() {
        _submitError =
            chatVm.messagesError ??
            (_isReel
                ? 'Gagal membagikan reel.'
                : 'Gagal membagikan postingan.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxHeight = MediaQuery.of(context).size.height * 0.78;

    return Consumer<ChatViewModel>(
      builder: (context, chatVm, _) {
        final isBusy = chatVm.isSharingPost || chatVm.isSending;

        return PopScope(
          canPop: !isBusy,
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Container(
              constraints: BoxConstraints(maxHeight: maxHeight),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.handleBar,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                      child: Row(
                        children: [
                          if (_selectedRecipient != null)
                            IconButton(
                              onPressed: isBusy
                                  ? null
                                  : () {
                                      setState(() {
                                        _selectedRecipient = null;
                                        _submitError = null;
                                      });
                                    },
                              icon: Icon(
                                Icons.arrow_back_rounded,
                                size: 20,
                                color: colors.textPrimary,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              tooltip: 'Pilih penerima lain',
                            ),
                          Expanded(
                            child: Text(
                              _selectedRecipient == null
                                  ? (_isReel
                                        ? 'Bagikan Reel'
                                        : 'Bagikan Postingan')
                                  : (_isReel
                                        ? 'Kirim Reel'
                                        : 'Kirim Postingan'),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: isBusy
                                ? null
                                : () => Navigator.pop(context),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: colors.textSecondary,
                            ),
                            tooltip: 'Tutup',
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: colors.dividerSubtle),
                    if (_selectedRecipient == null)
                      Flexible(child: _buildRecipientPicker(colors, chatVm))
                    else
                      Flexible(
                        child: _buildConfirmAndNoteStep(
                          colors: colors,
                          recipient: _selectedRecipient!,
                          isBusy: isBusy,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRecipientPicker(AppColorPalette colors, ChatViewModel chatVm) {
    final query = _searchController.text.trim();
    final lowerQuery = query.toLowerCase();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Search bar menggunakan SearchViewModel yang sudah tersedia
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Container(
            decoration: BoxDecoration(
              color: colors.surfaceSecondary,
              borderRadius: BorderRadius.circular(24),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: TextField(
              controller: _searchController,
              style: TextStyle(color: colors.textPrimary, fontSize: 14),
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                icon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: colors.textSecondary,
                ),
                hintText: 'Cari percakapan atau pengguna...',
                hintStyle: TextStyle(
                  fontSize: 13.5,
                  color: colors.textSecondary,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                suffixIcon: query.isNotEmpty
                    ? IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                        onPressed: _clearSearchInput,
                      )
                    : null,
              ),
            ),
          ),
        ),
        Flexible(
          child: Consumer<SearchViewModel>(
            builder: (context, searchVm, _) {
              if (query.isEmpty) {
                return _buildConversationsList(colors, chatVm);
              }

              // Filter percakapan lokal + hasil pencarian akun
              final matchedConversations = chatVm.conversations.where((conv) {
                final name = conv.peer.name.toLowerCase();
                final username = conv.peer.username.toLowerCase();
                return name.contains(lowerQuery) ||
                    username.contains(lowerQuery);
              }).toList();

              final existingPeerIds = matchedConversations
                  .map((c) => c.peer.id)
                  .toSet();

              final filteredSearchUsers = searchVm.results.where((u) {
                return u.id != widget.currentUserId &&
                    !existingPeerIds.contains(u.id);
              }).toList();

              if (searchVm.isLoading &&
                  matchedConversations.isEmpty &&
                  filteredSearchUsers.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Center(
                    child: CircularProgressIndicator(color: colors.accent),
                  ),
                );
              }

              if (searchVm.errorMessage != null &&
                  matchedConversations.isEmpty &&
                  filteredSearchUsers.isEmpty) {
                return _buildStateMessage(
                  colors: colors,
                  icon: Icons.error_outline_rounded,
                  iconColor: Colors.redAccent,
                  title: 'Gagal mencari pengguna',
                  subtitle: searchVm.errorMessage!,
                  actionLabel: 'Coba Lagi',
                  onAction: () => searchVm.onKeywordChanged(
                    query,
                    viewerId: widget.currentUserId,
                  ),
                );
              }

              if (matchedConversations.isEmpty && filteredSearchUsers.isEmpty) {
                return _buildStateMessage(
                  colors: colors,
                  icon: Icons.person_search_rounded,
                  title: 'Pengguna tidak ditemukan',
                  subtitle: 'Coba kata kunci nama atau username lain.',
                );
              }

              return ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  if (matchedConversations.isNotEmpty) ...[
                    _buildSectionLabel(colors, 'Percakapan'),
                    ...matchedConversations.map(
                      (conv) => _buildRecipientTile(
                        colors,
                        _ShareRecipient.fromConversation(conv),
                      ),
                    ),
                  ],
                  if (filteredSearchUsers.isNotEmpty) ...[
                    _buildSectionLabel(colors, 'Pengguna'),
                    ...filteredSearchUsers.map(
                      (user) => _buildRecipientTile(
                        colors,
                        _ShareRecipient.fromUser(user),
                      ),
                    ),
                  ],
                  if (searchVm.isLoading)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.accent,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildConversationsList(AppColorPalette colors, ChatViewModel chatVm) {
    if (chatVm.isLoadingConversations && chatVm.conversations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(child: CircularProgressIndicator(color: colors.accent)),
      );
    }

    if (chatVm.conversationsError != null && chatVm.conversations.isEmpty) {
      return _buildStateMessage(
        colors: colors,
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
        title: 'Gagal memuat percakapan',
        subtitle: chatVm.conversationsError!,
        actionLabel: 'Coba Lagi',
        onAction: () => chatVm.fetchConversations(userId: widget.currentUserId),
      );
    }

    if (chatVm.conversations.isEmpty) {
      return _buildStateMessage(
        colors: colors,
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Belum ada percakapan',
        subtitle: 'Cari nama atau username di atas untuk memilih penerima.',
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: chatVm.conversations.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _buildSectionLabel(colors, 'Percakapan Terbaru');
        }
        final conv = chatVm.conversations[index - 1];
        return _buildRecipientTile(
          colors,
          _ShareRecipient.fromConversation(conv),
        );
      },
    );
  }

  Widget _buildSectionLabel(AppColorPalette colors, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: colors.textSecondary,
        ),
      ),
    );
  }

  Widget _buildRecipientTile(
    AppColorPalette colors,
    _ShareRecipient recipient,
  ) {
    final initial = recipient.displayName.isNotEmpty
        ? recipient.displayName
              .replaceFirst('@', '')
              .substring(0, 1)
              .toUpperCase()
        : '?';

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: CircleAvatar(
        radius: 21,
        backgroundColor: colors.avatarBg,
        backgroundImage: recipient.avatarUrl.isNotEmpty
            ? NetworkImage(recipient.avatarUrl)
            : null,
        child: recipient.avatarUrl.isEmpty
            ? Text(
                initial,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: colors.accent,
                  fontSize: 15,
                ),
              )
            : null,
      ),
      title: Text(
        recipient.displayName,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: colors.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '@${recipient.username}',
        style: TextStyle(fontSize: 12.5, color: colors.textSecondary),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: colors.textSecondary,
        size: 20,
      ),
      onTap: () {
        FocusScope.of(context).unfocus();
        setState(() {
          _selectedRecipient = recipient;
          _submitError = null;
        });
      },
    );
  }

  Widget _buildConfirmAndNoteStep({
    required AppColorPalette colors,
    required _ShareRecipient recipient,
    required bool isBusy,
  }) {
    final initial = recipient.displayName.isNotEmpty
        ? recipient.displayName
              .replaceFirst('@', '')
              .substring(0, 1)
              .toUpperCase()
        : '?';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Penerima terpilih
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surfaceSecondary,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: colors.avatarBg,
                  backgroundImage: recipient.avatarUrl.isNotEmpty
                      ? NetworkImage(recipient.avatarUrl)
                      : null,
                  child: recipient.avatarUrl.isEmpty
                      ? Text(
                          initial,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.accent,
                            fontSize: 14,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        recipient.displayName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '@${recipient.username}',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: isBusy
                      ? null
                      : () {
                          setState(() {
                            _selectedRecipient = null;
                            _submitError = null;
                          });
                        },
                  child: const Text('Ganti'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Preview ringkas konten yang akan dibagikan
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surfaceSecondary,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_targetImageUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      _targetImageUrl,
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 56,
                        height: 56,
                        color: colors.avatarBg,
                        alignment: Alignment.center,
                        child: Icon(
                          _isReel
                              ? Icons.movie_creation_outlined
                              : Icons.image_not_supported_outlined,
                          size: 20,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: _isReel
                          ? const Color(0xFF1F2937)
                          : colors.avatarBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _isReel
                          ? Icons.play_circle_outline_rounded
                          : Icons.article_outlined,
                      size: 24,
                      color: _isReel ? Colors.white : colors.textSecondary,
                    ),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '@$_targetUsername',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _targetCaption.trim().isNotEmpty
                            ? _targetCaption.trim()
                            : (_isReel
                                  ? 'Reel tanpa caption'
                                  : 'Postingan tanpa caption'),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: _targetCaption.trim().isNotEmpty
                              ? colors.textBody
                              : colors.textSecondary,
                          fontStyle: _targetCaption.trim().isNotEmpty
                              ? FontStyle.normal
                              : FontStyle.italic,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Catatan opsional (boleh kosong, maks 2000 karakter)
          TextField(
            controller: _noteController,
            enabled: !isBusy,
            minLines: 1,
            maxLines: 3,
            maxLength: ChatViewModel.maxMessageLength,
            style: TextStyle(color: colors.textPrimary, fontSize: 13.5),
            onChanged: (_) {
              if (_submitError != null) {
                setState(() => _submitError = null);
              }
            },
            decoration: InputDecoration(
              hintText: 'Tambahkan catatan (opsional)...',
              hintStyle: TextStyle(fontSize: 13.5, color: colors.textSecondary),
              errorText: _submitError,
              filled: true,
              fillColor: colors.surfaceSecondary,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.accent, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Tombol Batal & Kirim
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: isBusy ? null : () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accentButton,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: isBusy ? null : _handleSend,
                  child: isBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Kirim'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStateMessage({
    required AppColorPalette colors,
    required IconData icon,
    Color? iconColor,
    required String title,
    required String subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: iconColor ?? colors.textSecondary),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: colors.textSecondary),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.accentButton,
                foregroundColor: Colors.white,
              ),
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ],
      ),
    );
  }
}
