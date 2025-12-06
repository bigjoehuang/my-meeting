import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'services/settings_service.dart';
import 'providers/auth/auth_notifier.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'config/api_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 抑制键盘事件警告（这是 Flutter 框架在 macOS 上的已知问题，不影响功能）
  FlutterError.onError = (FlutterErrorDetails details) {
    // 如果是键盘事件警告，忽略它
    if (details.exception.toString().contains('KeyDownEvent') ||
        details.exception.toString().contains('physical key is already pressed')) {
      // 这是 Flutter 框架的已知问题，可以安全忽略
      return;
    }
    // 其他错误正常处理
    FlutterError.presentError(details);
  };

  // 初始化设置服务并加载服务器地址
  final settingsService = SettingsService();
  final serverBaseUrl = await settingsService.getServerBaseUrl();
  ApiConfig.setBaseUrl(serverBaseUrl);

  runApp(
    const ProviderScope(
      child: MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 初始化认证状态（只在首次构建时）
    final authState = ref.watch(authNotifierProvider);
    
    // 异步初始化 AuthService（不阻塞 UI）
    ref.read(authNotifierProvider.notifier).initialize().catchError((e) {
      // 初始化失败时的错误处理
    });

    return MaterialApp(
      title: '会议应用',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        useMaterial3: true,
      ),
      home: authState.isLoggedIn ? const HomeScreen() : const LoginScreen(),
      routes: {
        '/login': (context) => const LoginScreen(),
        '/home': (context) => const HomeScreen(),
      },
      debugShowCheckedModeBanner: false,
    );
  }
}
