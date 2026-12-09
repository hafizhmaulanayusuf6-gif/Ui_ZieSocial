import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/core/constants.dart';
import 'package:ziesocial/core/pusher_service.dart';
import 'package:ziesocial/model/chat_model.dart';
import 'package:ziesocial/viewmodel/call_viewmodel.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';
import 'package:ziesocial/views/post_detail_view.dart';
import 'package:ziesocial/views/reels_view.dart';
import 'package:ziesocial/widget/chat_media_bubbles.dart';
import 'package:ziesocial/widget/motion_widgets.dart';
import 'package:ziesocial/widget/shared_post_preview_card.dart';
import 'package:ziesocial/widget/shared_reel_preview_card.dart';

class ChatDetailView extends StatefulWidget {
  final int conversationId;
  final PeerModel peer;

  const ChatDetailView({
    super.key,
    required this.conversationId,
    required this.peer,
  });

  @override
  State<ChatDetailView> createState() => _ChatDetailViewState();
}

class _ChatDetailViewState extends State<ChatDetailView>
    with WidgetsBindingObserver {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final PusherService _pusherService = PusherService();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final ValueNotifier<int?> _activeAudioMessageId = ValueNotifier<int?>(null);

  int _currentUserId = 0;
  ChatViewModel? _chatViewModel;
  CallViewModel? _callViewModel;
  bool _wasInCall = false;
  ChatMessageModel? _replyingTo;
  int? _openingPostMessageId;
  int? _openingReelMessageId;
  bool _hasDraftText = false;
  bool _isRecordingAudio = false;
  bool _isStoppingRecording = false;
  int _recordingSeconds = 0;
  String? _recordingFilePath;
  Timer? _recordingTimer;
  bool _hasInitializedHistory = false;
  final Set<int> _seenMessageIds = {};
  final Set<int> _animatedNewMessageIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _textController.addListener(_onTextChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final callVm = context.read<CallViewModel>();
      _callViewModel = callVm;
      _wasInCall = callVm.hasActiveCall;
      callVm.addListener(_onCallStateChanged);
      final user = context.read<LoginViewModel>().user;
      final uid = int.tryParse(user?.id ?? '0') ?? 0;
      _currentUserId = uid;

      if (uid > 0) {
        final chatVm = context.read<ChatViewModel>();
        _chatViewModel = chatVm;
        chatVm.setActiveConversation(widget.conversationId);
        chatVm.initRealtime(currentUserId: uid);

        _pusherService.init(currentUserId: uid);
        _pusherService.subscribeToConversation(widget.conversationId, (
          message,
        ) {
          if (mounted) {
            context.read<ChatViewModel>().onMessageReceived(message);
            _scrollToBottom(force: false);
          }
        });

        chatVm
            .fetchMessages(conversationId: widget.conversationId, userId: uid)
            .then((_) {
              if (!mounted) return;
              _seenMessageIds.addAll(chatVm.messages.map((m) => m.id));
              _hasInitializedHistory = true;
              final lastId = chatVm.messages.isNotEmpty
                  ? chatVm.messages.last.id
                  : null;
              chatVm.markConversationAsRead(
                conversationId: widget.conversationId,
                lastReadMessageId: lastId,
              );
              _scrollToBottom(force: true);
            });
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (_currentUserId > 0 && mounted) {
        context.read<ChatViewModel>().stopTypingImmediately(
          conversationId: widget.conversationId,
          userId: _currentUserId,
        );
      }
      if (_isRecordingAudio) {
        unawaited(_cancelVoiceRecording());
      }
    }
  }

  void _onCallStateChanged() {
    final inCall = _callViewModel?.hasActiveCall ?? false;
    if (inCall == _wasInCall) return;
    _wasInCall = inCall;
    if (!inCall || !mounted) return;
    if (_activeAudioMessageId.value != null) {
      _activeAudioMessageId.value = null;
    }
    if (_isRecordingAudio) {
      unawaited(_cancelVoiceRecording());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _callViewModel?.removeListener(_onCallStateChanged);
    _recordingTimer?.cancel();
    _recordingTimer = null;
    unawaited(_cleanupRecorderOnDispose());
    _activeAudioMessageId.dispose();
    if (_currentUserId > 0) {
      try {
        _chatViewModel?.stopTypingImmediately(
          conversationId: widget.conversationId,
          userId: _currentUserId,
        );
      } catch (_) {}
    }
    _chatViewModel?.setActiveConversation(null);
    _pusherService.unregisterMessageListener(widget.conversationId);
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = _textController.text.trim().isNotEmpty;
    if (hasText != _hasDraftText && mounted) {
      setState(() {
        _hasDraftText = hasText;
      });
    }
  }

  Future<void> _cleanupRecorderOnDispose() async {
    final leftoverPath = _recordingFilePath;
    _recordingFilePath = null;
    try {
      if (_isRecordingAudio) {
        await _audioRecorder.stop();
      }
    } catch (_) {}
    try {
      await _audioRecorder.dispose();
    } catch (_) {}
    if (leftoverPath != null && leftoverPath.isNotEmpty) {
      try {
        final f = File(leftoverPath);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  bool get _isNearBottom {
    if (!_scrollController.hasClients) return true;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.offset;
    return (maxScroll - currentScroll) <= 150;
  }

  void _scrollToBottom({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      if (force || _isNearBottom) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _handleSend() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _currentUserId < 1) return;

    final chatVm = context.read<ChatViewModel>();
    chatVm.stopTypingImmediately(
      conversationId: widget.conversationId,
      userId: _currentUserId,
    );

    final targetReply = _replyingTo;
    _textController.clear();
    if (_replyingTo != null) {
      setState(() {
        _replyingTo = null;
      });
    }

    final success = await chatVm.sendMessage(
      conversationId: widget.conversationId,
      senderId: _currentUserId,
      message: text,
      replyToMessageId: targetReply?.id,
    );

    if (success) {
      _scrollToBottom(force: true);
    } else if (mounted && chatVm.messagesError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(chatVm.messagesError!)));
    }
  }

  Future<void> _openImageSourcePicker(Color primaryColor) async {
    if (_currentUserId < 1 || _isRecordingAudio) return;
    final chatVm = context.read<ChatViewModel>();
    if (chatVm.isUploadingMedia || chatVm.isSending) return;

    final colors = AppColors.of(context);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        final sheetColors = AppColors.of(sheetContext);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: sheetColors.handleBar,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: Icon(
                  Icons.photo_library_outlined,
                  color: sheetColors.accent,
                ),
                title: Text(
                  'Pilih dari Galeri',
                  style: TextStyle(color: sheetColors.textPrimary),
                ),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
              ListTile(
                leading: Icon(
                  Icons.camera_alt_outlined,
                  color: sheetColors.accent,
                ),
                title: Text(
                  'Ambil Foto dengan Kamera',
                  style: TextStyle(color: sheetColors.textPrimary),
                ),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (source == null || !mounted) return;

    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (picked == null || !mounted) return;

      final file = File(picked.path);
      if (!await file.exists()) return;

      final fileSize = await file.length();
      if (fileSize > ChatViewModel.maxMediaBytes) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ukuran gambar maksimal 5 MB.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
        return;
      }

      if (!mounted) return;
      await _showImagePreviewSheet(file, primaryColor);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memilih gambar: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _showImagePreviewSheet(
    File imageFile,
    Color primaryColor,
  ) async {
    final colors = AppColors.of(context);
    final captionController = TextEditingController();
    final caption = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final sheetColors = AppColors.of(sheetContext);
        final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: sheetColors.handleBar,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Pratinjau Foto',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: sheetColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      color: sheetColors.surfaceSecondary,
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: Image.file(imageFile, fit: BoxFit.contain),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: captionController,
                    maxLines: 3,
                    minLines: 1,
                    maxLength: ChatViewModel.maxMessageLength,
                    style: TextStyle(
                      color: sheetColors.textPrimary,
                      fontSize: 14,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Tambahkan keterangan (opsional)...',
                      hintStyle: TextStyle(color: sheetColors.textSecondary),
                      filled: true,
                      fillColor: sheetColors.surfaceSecondary,
                      counterText: '',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text('Batal'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => Navigator.pop(
                            sheetContext,
                            captionController.text.trim(),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: const Text('Kirim'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    captionController.dispose();

    if (caption == null || !mounted || _currentUserId < 1) return;

    final chatVm = context.read<ChatViewModel>();
    final targetReply = _replyingTo;
    if (_replyingTo != null) {
      setState(() => _replyingTo = null);
    }

    final ok = await chatVm.sendMediaMessage(
      conversationId: widget.conversationId,
      senderId: _currentUserId,
      filePath: imageFile.path,
      mediaType: ChatMessageModel.typeImage,
      caption: caption,
      replyToMessageId: targetReply?.id,
    );

    if (ok) {
      _scrollToBottom(force: true);
    } else if (mounted && chatVm.messagesError != null) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(chatVm.messagesError!),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _startVoiceRecording() async {
    if (_currentUserId < 1 || _isRecordingAudio || _isStoppingRecording) return;

    final chatVm = context.read<ChatViewModel>();
    if (chatVm.isUploadingMedia || chatVm.isSending) return;

    final callVm = context.read<CallViewModel>();
    if (callVm.uiState != CallUiState.idle) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tidak dapat merekam pesan suara saat panggilan aktif.',
          ),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }

    try {
      final micStatus = await Permission.microphone.request();
      final allowed = micStatus.isGranted || micStatus.isLimited;
      if (!allowed) {
        if (!mounted) return;
        final isPermanent =
            micStatus.isPermanentlyDenied || micStatus.isRestricted;
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isPermanent
                  ? 'Izin mikrofon ditolak permanen. Aktifkan di Pengaturan aplikasi.'
                  : 'Izin mikrofon diperlukan untuk merekam pesan suara.',
            ),
            backgroundColor: const Color(0xFFDC2626),
            action: isPermanent
                ? SnackBarAction(
                    label: 'Pengaturan',
                    textColor: Colors.white,
                    onPressed: () {
                      openAppSettings();
                    },
                  )
                : null,
          ),
        );
        return;
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memeriksa izin mikrofon: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    if (!mounted) return;
    _activeAudioMessageId.value = null;
    chatVm.stopTypingImmediately(
      conversationId: widget.conversationId,
      userId: _currentUserId,
    );

    try {
      final tempDir = await getTemporaryDirectory();
      final filePath =
          '${tempDir.path}/vn_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 22050,
        ),
        path: filePath,
      );

      if (!mounted) {
        await _audioRecorder.stop();
        final f = File(filePath);
        if (await f.exists()) await f.delete();
        return;
      }

      _recordingTimer?.cancel();
      setState(() {
        _isRecordingAudio = true;
        _recordingSeconds = 0;
        _recordingFilePath = filePath;
      });

      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isRecordingAudio) return;
        setState(() => _recordingSeconds++);
        if (_recordingSeconds >= 180) {
          unawaited(_sendVoiceRecording());
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isRecordingAudio = false;
        _recordingSeconds = 0;
        _recordingFilePath = null;
      });
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memulai rekaman suara: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _cancelVoiceRecording() async {
    _recordingTimer?.cancel();
    _recordingTimer = null;

    final targetPath = _recordingFilePath;
    if (mounted) {
      setState(() {
        _isRecordingAudio = false;
        _isStoppingRecording = false;
        _recordingSeconds = 0;
        _recordingFilePath = null;
      });
    } else {
      _isRecordingAudio = false;
      _isStoppingRecording = false;
      _recordingSeconds = 0;
      _recordingFilePath = null;
    }

    String? stoppedPath;
    try {
      stoppedPath = await _audioRecorder.stop();
    } catch (_) {}

    final pathToDelete = stoppedPath ?? targetPath;
    if (pathToDelete != null && pathToDelete.isNotEmpty) {
      try {
        final f = File(pathToDelete);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  Future<void> _sendVoiceRecording() async {
    if (!_isRecordingAudio || _isStoppingRecording) return;

    _recordingTimer?.cancel();
    _recordingTimer = null;

    final durationSec = _recordingSeconds;
    final fallbackPath = _recordingFilePath;

    setState(() => _isStoppingRecording = true);

    String? stoppedPath;
    try {
      stoppedPath = await _audioRecorder.stop();
    } catch (e) {
      debugPrint('AudioRecorder stop error: $e');
    }

    final finalPath = (stoppedPath != null && stoppedPath.trim().isNotEmpty)
        ? stoppedPath.trim()
        : (fallbackPath ?? '');

    if (mounted) {
      setState(() {
        _isRecordingAudio = false;
        _isStoppingRecording = false;
        _recordingSeconds = 0;
        _recordingFilePath = null;
      });
    }

    if (finalPath.isEmpty || durationSec < 1) {
      if (finalPath.isNotEmpty) {
        try {
          final f = File(finalPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Rekaman terlalu singkat.'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    if (!mounted) {
      try {
        final f = File(finalPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
      return;
    }

    final chatVm = context.read<ChatViewModel>();
    final targetReply = _replyingTo;
    if (_replyingTo != null) {
      setState(() => _replyingTo = null);
    }

    try {
      final ok = await chatVm.sendMediaMessage(
        conversationId: widget.conversationId,
        senderId: _currentUserId,
        filePath: finalPath,
        mediaType: ChatMessageModel.typeAudio,
        mediaDurationSec: durationSec,
        replyToMessageId: targetReply?.id,
      );

      if (ok) {
        _scrollToBottom(force: true);
      } else if (mounted && chatVm.messagesError != null) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(chatVm.messagesError!),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      try {
        final f = File(finalPath);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  String _formatRecordingClock(int totalSec) {
    final safe = totalSec < 0 ? 0 : totalSec;
    final mins = (safe ~/ 60).toString().padLeft(2, '0');
    final secs = (safe % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _setReplyTarget(ChatMessageModel message) {
    if (message.isDeletedForEveryone) return;
    setState(() {
      _replyingTo = message;
    });
    _focusNode.requestFocus();
  }

  Future<void> _copyMessageText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Pesan disalin.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openSharedPost(ChatMessageModel message) async {
    final sharedPost = message.sharedPost;
    if (sharedPost == null || !sharedPost.canOpen) return;
    if (_openingPostMessageId != null) return;

    setState(() {
      _openingPostMessageId = message.id;
    });

    final chatVm = context.read<ChatViewModel>();
    final post = await chatVm.fetchPostDetail(
      postId: sharedPost.id!,
      userId: _currentUserId,
    );

    if (!mounted) return;
    setState(() {
      _openingPostMessageId = null;
    });

    if (post != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              PostDetailView(initialPost: post, checkProfileDeletion: false),
        ),
      );
    } else {
      final error = chatVm.messagesError ?? 'Postingan tidak tersedia.';
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _openSharedReel(ChatMessageModel message) async {
    final sharedReel = message.sharedReel;
    if (sharedReel == null || !sharedReel.canOpen) return;
    if (_openingReelMessageId != null) return;

    setState(() {
      _openingReelMessageId = message.id;
    });

    final reelVm = context.read<ReelViewModel>();
    final reel = await reelVm.fetchReelDetail(
      sharedReel.id!,
      userId: _currentUserId,
    );

    if (!mounted) return;
    setState(() {
      _openingReelMessageId = null;
    });

    if (reel != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ReelsView(initialReel: reel)),
      );
    } else {
      final error = reelVm.errorMessage ?? 'Reel tidak tersedia.';
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _startCall(String callType) async {
    debugPrint(
      '[Call] ChatDetailView tap $callType (conv=${widget.conversationId}, peer=${widget.peer.id})',
    );

    final messenger = ScaffoldMessenger.of(context);
    try {
      final callVm = context.read<CallViewModel>();
      if (callVm.uiState != CallUiState.idle) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Panggilan lain sedang berlangsung.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
        return;
      }

      final loginUid =
          int.tryParse(context.read<LoginViewModel>().user?.id ?? '') ?? 0;
      final effectiveUserId = _currentUserId > 0 ? _currentUserId : loginUid;

      if (_activeAudioMessageId.value != null) {
        _activeAudioMessageId.value = null;
      }
      if (_isRecordingAudio) {
        await _cancelVoiceRecording();
        if (!mounted) return;
      }

      final peerName = widget.peer.name.isNotEmpty
          ? widget.peer.name
          : widget.peer.username;

      final started = await callVm.startCall(
        conversationId: widget.conversationId,
        callType: callType,
        peerId: widget.peer.id,
        peerName: peerName,
        peerAvatar: widget.peer.avatar,
        currentUserId: effectiveUserId > 0 ? effectiveUserId : null,
      );

      if (!started && mounted) {
        final rawError = callVm.errorMessage?.trim() ?? '';
        callVm.clearError();
        final error = rawError.isNotEmpty
            ? rawError
            : 'Tidak dapat memulai panggilan saat ini.';
        final needsSettings = error.toLowerCase().contains('pengaturan');

        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: const Color(0xFFDC2626),
            action: needsSettings
                ? SnackBarAction(
                    label: 'Pengaturan',
                    textColor: Colors.white,
                    onPressed: () {
                      openAppSettings();
                    },
                  )
                : null,
          ),
        );
      }
    } catch (e) {
      debugPrint('[Call] _startCall unexpected error: $e');
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Gagal memulai panggilan: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  void _showMessageActionsSheet(ChatMessageModel msg, Color primaryColor) {
    if (_currentUserId < 1) return;
    HapticFeedback.mediumImpact();

    final isMe = msg.senderId == _currentUserId;
    final isDeleted = msg.isDeletedForEveryone;
    final isCallLog = msg.isCallLog;
    final canReply = !isDeleted && !isCallLog;
    final canCopy =
        !isDeleted &&
        !isCallLog &&
        !msg.isAudio &&
        msg.message.trim().isNotEmpty;
    final canEdit =
        isMe &&
        !isDeleted &&
        !isCallLog &&
        msg.messageType == ChatMessageModel.typeText;
    final canDeleteForEveryone = isMe && !isDeleted && !isCallLog;

    final colors = AppColors.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        final sheetColors = AppColors.of(sheetContext);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.55,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: sheetColors.handleBar,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        msg.conversationPreviewText,
                        style: TextStyle(
                          fontSize: 13,
                          color: sheetColors.textSecondary,
                          fontStyle: isDeleted
                              ? FontStyle.italic
                              : FontStyle.normal,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  Divider(height: 1, color: sheetColors.dividerSubtle),
                  if (canReply)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.reply_rounded,
                        color: sheetColors.accent,
                      ),
                      title: Text(
                        'Balas',
                        style: TextStyle(color: sheetColors.textPrimary),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _setReplyTarget(msg);
                      },
                    ),
                  if (canCopy)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.copy_rounded,
                        color: sheetColors.textBody,
                      ),
                      title: Text(
                        'Salin',
                        style: TextStyle(color: sheetColors.textPrimary),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _copyMessageText(msg.message);
                      },
                    ),
                  if (canEdit)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.edit_outlined,
                        color: sheetColors.accent,
                      ),
                      title: Text(
                        'Edit',
                        style: TextStyle(color: sheetColors.textPrimary),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _showEditMessageDialog(msg, primaryColor);
                      },
                    ),
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: sheetColors.textBody,
                    ),
                    title: Text(
                      'Hapus untuk saya',
                      style: TextStyle(color: sheetColors.textPrimary),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _showDeleteConfirmationDialog(
                        msg,
                        deleteFor: ChatViewModel.deleteForMe,
                      );
                    },
                  ),
                  if (canDeleteForEveryone)
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.delete_forever_outlined,
                        color: Colors.redAccent,
                      ),
                      title: const Text(
                        'Hapus untuk semua orang',
                        style: TextStyle(color: Colors.redAccent),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _showDeleteConfirmationDialog(
                          msg,
                          deleteFor: ChatViewModel.deleteForEveryone,
                        );
                      },
                    ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showEditMessageDialog(
    ChatMessageModel msg,
    Color primaryColor,
  ) async {
    if (msg.senderId != _currentUserId ||
        msg.isDeletedForEveryone ||
        msg.messageType != ChatMessageModel.typeText) {
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return _EditMessageDialog(
          initialText: msg.message,
          primaryColor: primaryColor,
          onSubmit: (newText) async {
            final chatVm = context.read<ChatViewModel>();
            final success = await chatVm.editMessage(
              messageId: msg.id,
              newMessage: newText,
              userId: _currentUserId,
            );
            if (success) return null;
            return chatVm.messagesError ?? 'Gagal memperbarui pesan.';
          },
        );
      },
    );
  }

  Future<void> _showDeleteConfirmationDialog(
    ChatMessageModel msg, {
    required String deleteFor,
  }) async {
    final isEveryone = deleteFor == ChatViewModel.deleteForEveryone;
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (builderContext, setDialogState) {
            return PopScope(
              canPop: !isSubmitting,
              child: AlertDialog(
                title: Text(
                  isEveryone
                      ? 'Hapus untuk semua orang?'
                      : 'Hapus pesan untuk Anda?',
                ),
                content: Text(
                  isEveryone
                      ? 'Pesan ini akan dihapus untuk seluruh peserta dalam percakapan ini dan tidak dapat dikembalikan.'
                      : 'Pesan ini hanya akan dihapus dari tampilan Anda dan tetap terlihat oleh lawan bicara.',
                ),
                actions: [
                  TextButton(
                    onPressed: isSubmitting
                        ? null
                        : () => Navigator.pop(dialogContext),
                    child: const Text('Batal'),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isEveryone
                          ? Colors.redAccent
                          : AppColors.of(builderContext).chatAccent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            setDialogState(() => isSubmitting = true);

                            final chatVm = context.read<ChatViewModel>();
                            final success = await chatVm.deleteMessage(
                              messageId: msg.id,
                              deleteFor: deleteFor,
                              userId: _currentUserId,
                            );

                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                            if (!mounted) return;

                            if (success) {
                              if (_replyingTo?.id == msg.id) {
                                setState(() {
                                  _replyingTo = null;
                                });
                              }
                            } else {
                              final error =
                                  chatVm.messagesError ??
                                  'Gagal menghapus pesan.';
                              ScaffoldMessenger.of(
                                context,
                              ).hideCurrentSnackBar();
                              ScaffoldMessenger.of(
                                context,
                              ).showSnackBar(SnackBar(content: Text(error)));
                            }
                          },
                    child: isSubmitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(isEveryone ? 'Hapus untuk semua' : 'Hapus'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _formatTime(String raw) {
    if (raw.isEmpty) return '';
    try {
      final dt = DateTime.parse(raw);
      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    } catch (_) {
      return raw.length >= 16 ? raw.substring(11, 16) : raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final primaryColor = colors.chatAccent;
    final headerAccent = colors.accent;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && _currentUserId > 0) {
          try {
            context.read<ChatViewModel>().stopTypingImmediately(
              conversationId: widget.conversationId,
              userId: _currentUserId,
            );
          } catch (_) {}
        }
      },
      child: Scaffold(
        backgroundColor: colors.pageBackground,
        appBar: AppBar(
          backgroundColor: colors.surface,
          elevation: 1,
          titleSpacing: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: colors.textPrimary),
            onPressed: () {
              if (_currentUserId > 0) {
                context.read<ChatViewModel>().stopTypingImmediately(
                  conversationId: widget.conversationId,
                  userId: _currentUserId,
                );
              }
              context.read<ChatViewModel>().clearMessages();
              Navigator.pop(context);
            },
          ),
          title: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: colors.avatarBg,
                backgroundImage:
                    widget.peer.avatar != null && widget.peer.avatar!.isNotEmpty
                    ? NetworkImage(
                        '${ApiConstants.serverRoot}/${widget.peer.avatar}',
                      )
                    : null,
                child: widget.peer.avatar == null || widget.peer.avatar!.isEmpty
                    ? Text(
                        widget.peer.name.isNotEmpty
                            ? widget.peer.name[0].toUpperCase()
                            : (widget.peer.username.isNotEmpty
                                  ? widget.peer.username[0].toUpperCase()
                                  : '?'),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: headerAccent,
                          fontSize: 16,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.peer.name.isNotEmpty
                          ? widget.peer.name
                          : widget.peer.username,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Consumer<ChatViewModel>(
                      builder: (context, vm, _) {
                        final isTyping = vm.isPeerTyping(
                          widget.conversationId,
                          widget.peer.id,
                        );
                        if (isTyping) {
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Sedang mengetik',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: headerAccent,
                                  fontStyle: FontStyle.italic,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(width: 5),
                              AnimatedTypingDots(
                                color: headerAccent,
                                dotSize: 3.5,
                                spacing: 2.0,
                              ),
                            ],
                          );
                        }

                        final isOnline = vm.isPeerOnline(
                          widget.conversationId,
                          widget.peer.id,
                        );
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: isOnline
                                    ? const Color(0xFF10B981)
                                    : colors.textSecondary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isOnline ? 'Online' : 'Offline',
                              style: TextStyle(
                                fontSize: 12,
                                color: isOnline
                                    ? const Color(0xFF10B981)
                                    : colors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            Selector<CallViewModel, bool>(
              selector: (_, vm) => vm.uiState == CallUiState.idle,
              builder: (context, isIdle, _) {
                final disabledColor = colors.textSecondary.withValues(
                  alpha: 0.4,
                );
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Panggilan Suara',
                      onPressed: isIdle ? () => _startCall('audio') : null,
                      icon: Icon(
                        Icons.call_outlined,
                        color: isIdle ? headerAccent : disabledColor,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Panggilan Video',
                      onPressed: isIdle ? () => _startCall('video') : null,
                      icon: Icon(
                        Icons.videocam_outlined,
                        color: isIdle ? headerAccent : disabledColor,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: Consumer<ChatViewModel>(
                builder: (context, vm, _) {
                  if (vm.isLoadingMessages && vm.messages.isEmpty) {
                    return Center(
                      child: CircularProgressIndicator(color: headerAccent),
                    );
                  }

                  if (vm.messagesError != null && vm.messages.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline,
                              size: 44,
                              color: Colors.redAccent,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              vm.messagesError!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.textSecondary),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: () {
                                vm.fetchMessages(
                                  conversationId: widget.conversationId,
                                  userId: _currentUserId,
                                );
                              },
                              child: const Text('Coba Lagi'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (vm.messages.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 48,
                            color: colors.textSecondary.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Mulai percakapan dengan @${widget.peer.username}',
                            style: TextStyle(color: colors.textSecondary),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    itemCount: vm.messages.length,
                    itemBuilder: (context, index) {
                      final msg = vm.messages[index];
                      final isMe = msg.senderId == _currentUserId;
                      final isNewBottomMsg =
                          _hasInitializedHistory &&
                          msg.id > 0 &&
                          !_seenMessageIds.contains(msg.id);
                      if (isNewBottomMsg) {
                        _seenMessageIds.add(msg.id);
                        _animatedNewMessageIds.add(msg.id);
                      }
                      final shouldAnimate = _animatedNewMessageIds.contains(
                        msg.id,
                      );

                      final bubble = _SwipeToReplyBubble(
                        key: ValueKey('msg_${msg.id}_$index'),
                        accentColor: headerAccent,
                        enabled: !msg.isDeletedForEveryone && !msg.isCallLog,
                        onReplyTriggered: () => _setReplyTarget(msg),
                        child: _buildMessageBubble(
                          colors,
                          msg,
                          isMe,
                          primaryColor,
                        ),
                      );

                      if (!shouldAnimate) return bubble;
                      return FadeSlideIn(
                        key: ValueKey('fade_${msg.id}'),
                        duration: const Duration(milliseconds: 180),
                        child: bubble,
                      );
                    },
                  );
                },
              ),
            ),
            // Indikator Progres Upload Media
            Selector<ChatViewModel, (bool, double)>(
              selector: (_, vm) =>
                  (vm.isUploadingMedia, vm.mediaUploadProgress),
              builder: (context, state, _) {
                final isUploading = state.$1;
                final progress = state.$2;
                if (!isUploading) return const SizedBox.shrink();
                final pct = (progress * 100).round().clamp(0, 100);
                return Container(
                  color: colors.surface,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Mengirim media...',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: headerAccent,
                            ),
                          ),
                          Text(
                            '$pct%',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress > 0 ? progress : null,
                          minHeight: 3.5,
                          color: headerAccent,
                          backgroundColor: colors.border,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            // Bar Preview Balasan (ketika user melakukan swipe-to-reply)
            if (_replyingTo != null)
              _buildReplyPreviewBar(colors, headerAccent),
            // Input Bar / Bar Rekaman Voice Note
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(top: BorderSide(color: colors.dividerSubtle)),
              ),
              child: SafeArea(
                top: false,
                child: _isRecordingAudio
                    ? Row(
                        children: [
                          IconButton(
                            tooltip: 'Batalkan rekaman',
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            onPressed: _isStoppingRecording
                                ? null
                                : _cancelVoiceRecording,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const VoiceRecordPulseBar(),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Merekam ${_formatRecordingClock(_recordingSeconds)} / 03:00',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Kirim pesan suara',
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              shape: const CircleBorder(),
                            ),
                            icon: _isStoppingRecording
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded, size: 20),
                            onPressed: _isStoppingRecording
                                ? null
                                : _sendVoiceRecording,
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Consumer<ChatViewModel>(
                            builder: (context, vm, _) {
                              final busy = vm.isUploadingMedia || vm.isSending;
                              return IconButton(
                                tooltip: 'Kirim foto',
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                onPressed: busy
                                    ? null
                                    : () =>
                                          _openImageSourcePicker(primaryColor),
                                icon: Icon(
                                  Icons.add_photo_alternate_outlined,
                                  color: busy
                                      ? colors.textSecondary.withValues(
                                          alpha: 0.4,
                                        )
                                      : headerAccent,
                                  size: 24,
                                ),
                              );
                            },
                          ),
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                color: colors.surfaceSecondary,
                                borderRadius: BorderRadius.circular(24),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: TextField(
                                controller: _textController,
                                focusNode: _focusNode,
                                minLines: 1,
                                maxLines: 4,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontSize: 14.5,
                                ),
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _handleSend(),
                                onChanged: (text) {
                                  if (_currentUserId > 0) {
                                    context.read<ChatViewModel>().onUserTyping(
                                      conversationId: widget.conversationId,
                                      userId: _currentUserId,
                                      currentText: text,
                                    );
                                  }
                                },
                                decoration: InputDecoration(
                                  hintText: 'Ketik pesan...',
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  hintStyle: TextStyle(
                                    fontSize: 14,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Consumer<ChatViewModel>(
                            builder: (context, vm, _) {
                              final busy = vm.isSending || vm.isUploadingMedia;
                              return IconButton(
                                tooltip: _hasDraftText
                                    ? 'Kirim pesan'
                                    : 'Rekam pesan suara',
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                style: IconButton.styleFrom(
                                  backgroundColor: primaryColor,
                                  foregroundColor: Colors.white,
                                  shape: const CircleBorder(),
                                ),
                                icon: busy
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Icon(
                                        _hasDraftText
                                            ? Icons.send_rounded
                                            : Icons.mic_none_rounded,
                                        size: 20,
                                      ),
                                onPressed: busy
                                    ? null
                                    : (_hasDraftText
                                          ? _handleSend
                                          : _startVoiceRecording),
                              );
                            },
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(
    AppColorPalette colors,
    ChatMessageModel msg,
    bool isMe,
    Color primaryColor,
  ) {
    final isDeleted = msg.isDeletedForEveryone;
    if (!isDeleted && msg.isCallLog) {
      return _buildCallLogBubble(colors, msg, isMe);
    }
    final bubbleColor = isDeleted
        ? (isMe ? primaryColor.withValues(alpha: 0.72) : colors.surface)
        : (isMe ? primaryColor : colors.peerBubbleBg);
    final metaColor = isMe
        ? Colors.white.withValues(alpha: 0.72)
        : colors.textSecondary;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _showMessageActionsSheet(msg, primaryColor),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMe ? 16 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 16),
            ),
            border: !isMe && colors.isDark
                ? Border.all(color: colors.border, width: 0.8)
                : null,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: colors.isDark ? 0.16 : 0.04,
                ),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: isMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (isDeleted)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.block_rounded,
                      size: 14,
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.8)
                          : colors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        ChatMessageModel.deletedPlaceholder,
                        style: TextStyle(
                          color: isMe
                              ? Colors.white.withValues(alpha: 0.88)
                              : colors.textSecondary,
                          fontSize: 13.5,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  ],
                )
              else ...[
                // Preview Pesan Asli jika ini adalah pesan balasan (Reply)
                if (msg.replyMessage != null) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isMe
                          ? Colors.black.withValues(alpha: 0.15)
                          : colors.peerInnerBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                        left: BorderSide(
                          color: isMe ? Colors.white : colors.accent,
                          width: 3.5,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          msg.replyMessage!.senderId == _currentUserId
                              ? 'Anda'
                              : (msg.replyMessage!.senderName.isNotEmpty
                                    ? msg.replyMessage!.senderName
                                    : widget.peer.name),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isMe ? Colors.white : colors.accent,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          msg.replyMessage!.message,
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: msg.replyMessage!.isDeleted
                                ? FontStyle.italic
                                : FontStyle.normal,
                            color: isMe
                                ? Colors.white.withValues(alpha: 0.85)
                                : (msg.replyMessage!.isDeleted
                                      ? colors.textSecondary
                                      : colors.textPrimary),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
                // Preview Shared Post jika tipe pesan shared_post
                if (msg.isSharedPost) ...[
                  SharedPostPreviewCard(
                    sharedPost: msg.sharedPost,
                    isMe: isMe,
                    accentColor: primaryColor,
                    isLoading: _openingPostMessageId == msg.id,
                    onTap: msg.sharedPost?.canOpen == true
                        ? () => _openSharedPost(msg)
                        : null,
                  ),
                  if (msg.message.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        msg.message,
                        style: TextStyle(
                          color: isMe ? Colors.white : colors.textPrimary,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ],
                ] else if (msg.isSharedReel) ...[
                  SharedReelPreviewCard(
                    sharedReel: msg.sharedReel,
                    isMe: isMe,
                    accentColor: primaryColor,
                    isLoading: _openingReelMessageId == msg.id,
                    onTap: msg.sharedReel?.canOpen == true
                        ? () => _openSharedReel(msg)
                        : null,
                  ),
                  if (msg.message.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        msg.message,
                        style: TextStyle(
                          color: isMe ? Colors.white : colors.textPrimary,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ],
                ] else if (msg.isImage) ...[
                  ChatImageBubble(
                    messageId: msg.id,
                    imageUrl: msg.mediaUrl,
                    caption: msg.message,
                    isMe: isMe,
                    accentColor: primaryColor,
                    authToken: context.read<LoginViewModel>().token,
                  ),
                ] else if (msg.isAudio) ...[
                  ChatAudioBubble(
                    messageId: msg.id,
                    audioUrl: msg.mediaUrl,
                    durationSec: msg.mediaDurationSec ?? 0,
                    isMe: isMe,
                    accentColor: primaryColor,
                    activeAudioMessageId: _activeAudioMessageId,
                    authToken: context.read<LoginViewModel>().token,
                  ),
                ] else ...[
                  Text(
                    msg.message,
                    style: TextStyle(
                      color: isMe ? Colors.white : colors.textPrimary,
                      fontSize: 14.5,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isDeleted && msg.isEdited) ...[
                    Text(
                      'diedit',
                      style: TextStyle(
                        fontSize: 10,
                        fontStyle: FontStyle.italic,
                        color: metaColor,
                      ),
                    ),
                    Text(
                      ' · ',
                      style: TextStyle(fontSize: 10, color: metaColor),
                    ),
                  ],
                  Text(
                    _formatTime(msg.createdAt),
                    style: TextStyle(fontSize: 10, color: metaColor),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCallLogBubble(
    AppColorPalette colors,
    ChatMessageModel msg,
    bool isMe,
  ) {
    final callLog = msg.callLog;
    final status = callLog?.status ?? 'ended';
    final isVideo =
        callLog?.isVideo ?? msg.message.toLowerCase().contains('video');
    final isMissedOrRejected = status == 'missed' || status == 'rejected';
    final iconColor = isMissedOrRejected ? colors.danger : colors.accent;
    final iconData = isMissedOrRejected
        ? Icons.call_missed_rounded
        : (isVideo ? Icons.videocam_rounded : Icons.call_rounded);

    final summaryText =
        callLog?.summaryText ??
        (msg.message.trim().isNotEmpty
            ? msg.message.trim()
            : ChatMessageModel.callLogFallbackPreview);
    final directionLabel = isMe ? 'Panggilan keluar' : 'Panggilan masuk';

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _showMessageActionsSheet(msg, colors.chatAccent),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isMissedOrRejected ? colors.dangerBorder : colors.border,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: colors.isDark ? 0.14 : 0.03,
                ),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(iconData, color: iconColor, size: 19),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      summaryText,
                      style: TextStyle(
                        color: isMissedOrRejected
                            ? colors.danger
                            : colors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$directionLabel · ${_formatTime(msg.createdAt)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReplyPreviewBar(AppColorPalette colors, Color accentColor) {
    if (_replyingTo == null) return const SizedBox.shrink();
    final isMyMessage = _replyingTo!.senderId == _currentUserId;
    final senderName = isMyMessage
        ? 'Anda'
        : (widget.peer.name.isNotEmpty
              ? widget.peer.name
              : widget.peer.username);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceSecondary,
        border: Border(
          top: BorderSide(color: colors.border),
          bottom: BorderSide(color: colors.border),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 3.5,
            height: 36,
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Icon(Icons.reply_rounded, color: accentColor, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Membalas $senderName',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  _replyingTo!.conversationPreviewText,
                  style: TextStyle(fontSize: 12, color: colors.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: colors.textSecondary,
            ),
            onPressed: () {
              setState(() {
                _replyingTo = null;
              });
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            tooltip: 'Batalkan reply',
          ),
        ],
      ),
    );
  }
}

class _EditMessageDialog extends StatefulWidget {
  final String initialText;
  final Color primaryColor;
  final Future<String?> Function(String newText) onSubmit;

  const _EditMessageDialog({
    required this.initialText,
    required this.primaryColor,
    required this.onSubmit,
  });

  @override
  State<_EditMessageDialog> createState() => _EditMessageDialogState();
}

class _EditMessageDialogState extends State<_EditMessageDialog> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: _controller.text.length),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _errorText = 'Pesan tidak boleh kosong.';
      });
      return;
    }
    if (trimmed.runes.length > ChatViewModel.maxMessageLength) {
      setState(() {
        _errorText =
            'Pesan terlalu panjang (maksimal ${ChatViewModel.maxMessageLength} karakter).';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    final errorMessage = await widget.onSubmit(trimmed);
    if (!mounted) return;

    if (errorMessage == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _isSaving = false;
        _errorText = errorMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        title: const Text('Edit Pesan'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: double.maxFinite,
            child: TextField(
              controller: _controller,
              autofocus: true,
              enabled: !_isSaving,
              minLines: 1,
              maxLines: 5,
              maxLength: ChatViewModel.maxMessageLength,
              onChanged: (_) {
                if (_errorText != null) {
                  setState(() => _errorText = null);
                }
              },
              decoration: InputDecoration(
                hintText: 'Tulis pesan...',
                errorText: _errorText,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.primaryColor,
              foregroundColor: Colors.white,
            ),
            onPressed: _isSaving ? null : _handleSave,
            child: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}

class _SwipeToReplyBubble extends StatefulWidget {
  final Widget child;
  final VoidCallback onReplyTriggered;
  final Color accentColor;
  final bool enabled;

  const _SwipeToReplyBubble({
    super.key,
    required this.child,
    required this.onReplyTriggered,
    required this.accentColor,
    this.enabled = true,
  });

  @override
  State<_SwipeToReplyBubble> createState() => _SwipeToReplyBubbleState();
}

class _SwipeToReplyBubbleState extends State<_SwipeToReplyBubble>
    with SingleTickerProviderStateMixin {
  static const double _maxTranslation = 65.0;
  static const double _replyThreshold = 48.0;

  late final AnimationController _returnController;
  late final CurvedAnimation _returnCurve;

  double _rawDragOffset = 0.0;
  double _currentOffset = 0.0;
  double _returnStartOffset = 0.0;
  bool _hasTriggeredInCurrentGesture = false;

  @override
  void initState() {
    super.initState();
    _returnController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _returnCurve = CurvedAnimation(
      parent: _returnController,
      curve: Curves.easeOutCubic,
    );
    _returnController.addListener(() {
      if (!mounted) return;
      setState(() {
        _currentOffset = _returnStartOffset * (1.0 - _returnCurve.value);
      });
    });
  }

  @override
  void dispose() {
    _returnCurve.dispose();
    _returnController.dispose();
    super.dispose();
  }

  double _applyResistance(double rawDrag) {
    if (rawDrag <= 0) return 0.0;
    const linearZone = 40.0;
    const linearFactor = 0.85;
    if (rawDrag <= linearZone) {
      return rawDrag * linearFactor;
    }
    const base = linearZone * linearFactor;
    const remaining = _maxTranslation - base;
    final extra = rawDrag - linearZone;
    return base + remaining * (extra / (extra + 45.0));
  }

  void _handleDragStart(DragStartDetails details) {
    _returnController.stop();
    _rawDragOffset = 0.0;
    _hasTriggeredInCurrentGesture = false;
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0.0;
    if (delta == 0.0) return;

    _rawDragOffset = (_rawDragOffset + delta).clamp(0.0, double.infinity);
    final nextOffset = _applyResistance(_rawDragOffset);

    if (nextOffset != _currentOffset) {
      setState(() {
        _currentOffset = nextOffset;
      });
    }
  }

  void _handleDragEnd(DragEndDetails details) {
    if (_currentOffset >= _replyThreshold && !_hasTriggeredInCurrentGesture) {
      _hasTriggeredInCurrentGesture = true;
      widget.onReplyTriggered();
    }
    _animateBack();
  }

  void _handleDragCancel() {
    _hasTriggeredInCurrentGesture = false;
    _animateBack();
  }

  void _animateBack() {
    if (!mounted) return;
    _rawDragOffset = 0.0;
    if (_currentOffset == 0.0) return;

    _returnStartOffset = _currentOffset;
    _returnController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_currentOffset / _replyThreshold).clamp(0.0, 1.0);
    final isThresholdReached = _currentOffset >= _replyThreshold;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: widget.enabled ? _handleDragStart : null,
      onHorizontalDragUpdate: widget.enabled ? _handleDragUpdate : null,
      onHorizontalDragEnd: widget.enabled ? _handleDragEnd : null,
      onHorizontalDragCancel: widget.enabled ? _handleDragCancel : null,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_currentOffset > 0.5)
            Positioned(
              left: 4,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: isThresholdReached ? 1.05 : (0.6 + 0.4 * progress),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: widget.accentColor.withValues(
                        alpha: isThresholdReached ? 0.22 : 0.12,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.reply_rounded,
                      color: widget.accentColor,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_currentOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
