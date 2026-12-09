import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/user_profile_model.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';

class EditProfileView extends StatefulWidget {
  final UserProfileModel? initialProfile;

  const EditProfileView({super.key, this.initialProfile});

  @override
  State<EditProfileView> createState() => _EditProfileViewState();
}

class _EditProfileViewState extends State<EditProfileView> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _imagePicker = ImagePicker();

  late final TextEditingController _nameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _bioController;

  String _initialAvatarUrl = '';
  String? _pickedAvatarPath;
  bool _removeAvatar = false;

  @override
  void initState() {
    super.initState();
    final profileVm = context.read<ProfileViewModel>();
    final loginUser = context.read<LoginViewModel>().user;
    final profile = widget.initialProfile ?? profileVm.ownProfile;

    final initialName = profile != null
        ? (profile.name.isNotEmpty ? profile.name : profile.username)
        : (loginUser?.name ?? '');
    final initialUsername = profile?.username ?? (loginUser?.username ?? '');
    final initialBio = profile?.bio ?? (loginUser?.bio ?? '');
    final rawAvatar = profile != null
        ? profile.avatarUrl
        : PostModel.resolveImageUrl(loginUser?.avatar ?? '');

    _nameController = TextEditingController(text: initialName);
    _usernameController = TextEditingController(text: initialUsername);
    _bioController = TextEditingController(text: initialBio);
    _initialAvatarUrl = rawAvatar.trim();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ProfileViewModel>().clearUpdateError();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  bool get _hasAnyAvatar =>
      _pickedAvatarPath != null ||
      (!_removeAvatar && _initialAvatarUrl.isNotEmpty);

  Future<void> _pickAvatar(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1080,
        imageQuality: 85,
      );
      if (!mounted || picked == null) return;
      setState(() {
        _pickedAvatarPath = picked.path;
        _removeAvatar = false;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal mengambil foto profil.')),
      );
    }
  }

  Future<void> _showAvatarOptions() async {
    final colors = AppColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final sheetColors = AppColors.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sheetColors.handleBar,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Foto Profil',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: sheetColors.textPrimary,
                    ),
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
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickAvatar(ImageSource.gallery);
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.photo_camera_outlined,
                    color: sheetColors.accent,
                  ),
                  title: Text(
                    'Ambil Foto',
                    style: TextStyle(color: sheetColors.textPrimary),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _pickAvatar(ImageSource.camera);
                  },
                ),
                if (_hasAnyAvatar)
                  ListTile(
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: sheetColors.danger,
                    ),
                    title: Text(
                      'Hapus Foto Profil',
                      style: TextStyle(color: sheetColors.danger),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      setState(() {
                        _pickedAvatarPath = null;
                        _removeAvatar = true;
                      });
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final profileVm = context.read<ProfileViewModel>();
    final loginVm = context.read<LoginViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final updatedUser = await profileVm.updateProfile(
      name: _nameController.text.trim(),
      username: _usernameController.text.trim().toLowerCase(),
      bio: _bioController.text.trim(),
      avatarFilePath: _pickedAvatarPath,
      removeAvatar: _removeAvatar,
    );

    if (!mounted) return;
    if (updatedUser == null) return;

    await loginVm.updateCurrentUser(updatedUser);
    if (!mounted) return;

    messenger.showSnackBar(
      const SnackBar(content: Text('Profil berhasil diperbarui')),
    );
    navigator.pop(true);
  }

  InputDecoration _inputDecoration(
    AppColorPalette colors, {
    required String label,
    required String hint,
    String? prefixText,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      labelStyle: TextStyle(color: colors.textSecondary),
      hintStyle: TextStyle(color: colors.textSecondary.withValues(alpha: 0.7)),
      prefixStyle: TextStyle(
        color: colors.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      filled: true,
      fillColor: colors.surfaceSecondary,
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
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.danger, width: 1.5),
      ),
    );
  }

  Widget _buildAvatarPreview(AppColorPalette colors) {
    ImageProvider? imageProvider;
    if (_pickedAvatarPath != null) {
      imageProvider = FileImage(File(_pickedAvatarPath!));
    } else if (!_removeAvatar && _initialAvatarUrl.isNotEmpty) {
      imageProvider = NetworkImage(_initialAvatarUrl);
    }

    final nameSource = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : _usernameController.text.trim();
    final initialChar = nameSource.isNotEmpty
        ? nameSource[0].toUpperCase()
        : '';

    return Column(
      children: [
        GestureDetector(
          onTap: _showAvatarOptions,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 48,
                backgroundColor: colors.avatarBg,
                backgroundImage: imageProvider,
                child: imageProvider == null
                    ? (initialChar.isNotEmpty
                          ? Text(
                              initialChar,
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                color: colors.accent,
                              ),
                            )
                          : Icon(
                              Icons.person_rounded,
                              size: 42,
                              color: colors.textSecondary,
                            ))
                    : null,
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.accentButton,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.surface, width: 2.5),
                  ),
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _showAvatarOptions,
          child: Text(
            'Ubah Foto Profil',
            style: TextStyle(
              color: colors.accent,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final profileVm = context.watch<ProfileViewModel>();
    final isSaving = profileVm.isUpdatingProfile;
    final updateError = profileVm.updateError;

    return Scaffold(
      backgroundColor: colors.pageBackground,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: colors.textPrimary,
            size: 20,
          ),
          onPressed: isSaving ? null : () => Navigator.pop(context),
        ),
        title: Text(
          'Edit Profil',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: isSaving ? null : _submit,
              style: TextButton.styleFrom(
                minimumSize: const Size(64, 44),
                foregroundColor: colors.accent,
              ),
              child: isSaving
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.accent,
                      ),
                    )
                  : const Text(
                      'Simpan',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: _buildAvatarPreview(colors)),
                const SizedBox(height: 16),
                if (updateError != null && updateError.trim().isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: colors.danger.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colors.danger.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: colors.danger,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            updateError,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.danger,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _nameController,
                  enabled: !isSaving,
                  maxLength: 100,
                  textInputAction: TextInputAction.next,
                  style: TextStyle(color: colors.textPrimary, fontSize: 14.5),
                  onChanged: (_) => setState(() {}),
                  decoration: _inputDecoration(
                    colors,
                    label: 'Nama',
                    hint: 'Masukkan nama lengkap',
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return 'Nama wajib diisi.';
                    }
                    if (trimmed.runes.length > 100) {
                      return 'Nama maksimal 100 karakter.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _usernameController,
                  enabled: !isSaving,
                  maxLength: 50,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.next,
                  style: TextStyle(color: colors.textPrimary, fontSize: 14.5),
                  onChanged: (_) => setState(() {}),
                  decoration: _inputDecoration(
                    colors,
                    label: 'Username',
                    hint: 'username',
                    prefixText: '@',
                  ),
                  validator: (value) {
                    final clean = (value ?? '').trim().toLowerCase();
                    if (!RegExp(r'^[a-z0-9._]{3,50}$').hasMatch(clean)) {
                      return 'Gunakan 3-50 karakter: huruf kecil, angka, titik, atau garis bawah.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _bioController,
                  enabled: !isSaving,
                  maxLines: 4,
                  minLines: 3,
                  maxLength: 500,
                  textInputAction: TextInputAction.newline,
                  style: TextStyle(color: colors.textPrimary, fontSize: 14.5),
                  decoration: _inputDecoration(
                    colors,
                    label: 'Bio',
                    hint: 'Ceritakan sedikit tentang Anda (opsional)',
                  ),
                  validator: (value) {
                    final clean = (value ?? '').trim();
                    if (clean.runes.length > 500) {
                      return 'Bio maksimal 500 karakter.';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
