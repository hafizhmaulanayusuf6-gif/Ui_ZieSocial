import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/model/liked_item_model.dart';
import 'package:ziesocial/model/post_model.dart';
import 'package:ziesocial/model/user_profile_model.dart';
import 'package:ziesocial/viewmodel/explore_viewmodel.dart';
import 'package:ziesocial/viewmodel/liked_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/widget/post_card.dart';

class PostDetailView extends StatelessWidget {
  final PostModel initialPost;
  final bool isFromOwnProfileTab;
  final bool checkProfileDeletion;
  final String? heroTag;

  const PostDetailView({
    super.key,
    required this.initialPost,
    this.isFromOwnProfileTab = false,
    this.checkProfileDeletion = true,
    this.heroTag,
  });

  PostModel? _findInList(List<PostModel>? list, int postId) {
    if (list == null) return null;
    for (final item in list) {
      if (item.id == postId) return item;
    }
    return null;
  }

  PostModel? _findInReposts(List<RepostItemModel>? reposts, int postId) {
    if (reposts == null) return null;
    for (final rep in reposts) {
      if (rep.isPost && rep.post!.id == postId) return rep.post;
    }
    return null;
  }

  PostModel? _findInLiked(List<LikedItemModel> items, int postId) {
    for (final item in items) {
      if (item.isPost && item.post!.id == postId) return item.post;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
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
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Postingan',
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body:
          Consumer4<
            ProfileViewModel,
            PostViewModel,
            ExploreViewModel,
            LikedViewModel
          >(
            builder: (context, profileVm, postVm, exploreVm, likedVm, _) {
              final sourceProfile = isFromOwnProfileTab
                  ? profileVm.ownProfile
                  : profileVm.profile;

              final fromProfile = _findInList(
                sourceProfile?.posts,
                initialPost.id,
              );
              final wasDeletedFromProfile =
                  sourceProfile != null &&
                  sourceProfile.id == initialPost.userId &&
                  fromProfile == null;

              if (checkProfileDeletion && wasDeletedFromProfile) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: colors.accent.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            size: 40,
                            color: colors.accent,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Postingan telah dihapus',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Postingan ini sudah tidak tersedia.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.accentButton,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Kembali ke Profil'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              PostModel? fromExplore;
              for (final item in exploreVm.items) {
                if (item.isPost && item.post!.id == initialPost.id) {
                  fromExplore = item.post;
                  break;
                }
              }

              final resolvedPost =
                  fromProfile ??
                  _findInList(postVm.posts, initialPost.id) ??
                  _findInList(postVm.savedPosts, initialPost.id) ??
                  _findInReposts(sourceProfile?.reposts, initialPost.id) ??
                  _findInReposts(
                    profileVm.ownProfile?.reposts,
                    initialPost.id,
                  ) ??
                  _findInLiked(likedVm.items, initialPost.id) ??
                  fromExplore ??
                  initialPost;

              return SingleChildScrollView(
                child: Column(
                  children: [
                    PostCard(
                      key: ValueKey('detail_post_${resolvedPost.id}'),
                      post: resolvedPost,
                      heroTag: heroTag,
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              );
            },
          ),
    );
  }
}
