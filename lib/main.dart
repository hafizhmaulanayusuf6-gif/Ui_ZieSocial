import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/core/app_theme.dart';
import 'package:ziesocial/core/fcm_service.dart';
import 'package:ziesocial/core/network.dart';
import 'package:ziesocial/viewmodel/call_viewmodel.dart';
import 'package:ziesocial/viewmodel/chat_viewmodel.dart';
import 'package:ziesocial/viewmodel/comment_viewmodel.dart';
import 'package:ziesocial/viewmodel/create_post_viewmodel.dart';
import 'package:ziesocial/viewmodel/explore_viewmodel.dart';
import 'package:ziesocial/viewmodel/liked_viewmodel.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';
import 'package:ziesocial/viewmodel/notification_viewmodel.dart';
import 'package:ziesocial/viewmodel/post_viewmodel.dart';
import 'package:ziesocial/viewmodel/profile_viewmodel.dart';
import 'package:ziesocial/viewmodel/reel_viewmodel.dart';
import 'package:ziesocial/viewmodel/register_viewmodel.dart';
import 'package:ziesocial/viewmodel/search_viewmodel.dart';
import 'package:ziesocial/viewmodel/story_viewmodel.dart';
import 'package:ziesocial/viewmodel/theme_viewmodel.dart';
import 'package:ziesocial/views/login_view.dart';
import 'package:ziesocial/widget/global_call_overlay.dart';

// Bypass validasi sertifikat SSL untuk mode debug di perangkat fisik.
class MyHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
  }
}

// Titik masuk aplikasi: mendaftarkan seluruh ViewModel dan menjalankan inisialisasi FCM.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (kDebugMode) {
    HttpOverrides.global = MyHttpOverrides();
  }
  final apiClient = ApiClient();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LoginViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => RegisterViewmodel(apiClient)),
        ChangeNotifierProvider(create: (_) => CreatePostViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => PostViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => CommentViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => ProfileViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => SearchViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => ChatViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => StoryViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => NotificationViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => ReelViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => CallViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => ExploreViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => LikedViewModel(apiClient)),
        ChangeNotifierProvider(create: (_) => ThemeViewModel()..loadTheme()),
      ],
      child: const ZieSocialApp(),
    ),
  );

  // Inisialisasi Firebase & FCM secara asinkron setelah runApp terpanggil.
  // Menjamin UI halaman Login langsung tampil tanpa terhalang jaringan/Firebase.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    FcmService().init(apiClient).catchError((e) {
      debugPrint('FCM init post-frame error: $e');
    });
  });
}

// Widget root aplikasi untuk konfigurasi tema, navigasi, dan overlay panggilan global.
class ZieSocialApp extends StatelessWidget {
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  const ZieSocialApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeViewModel>(
      builder: (context, themeVm, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'ZieSocial',
          navigatorKey: FcmService.navigatorKey,
          scaffoldMessengerKey: scaffoldMessengerKey,
          builder: (context, child) {
            return GlobalCallOverlay(
              scaffoldMessengerKey: scaffoldMessengerKey,
              child: child ?? const SizedBox.shrink(),
            );
          },
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: themeVm.themeMode,
          home: const LoginView(),
        );
      },
    );
  }
}
