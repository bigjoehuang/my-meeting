import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'services/settings_service.dart';
import 'providers/auth/auth_notifier.dart';
import 'utils/app_lifecycle_handler.dart';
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

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    // 注册生命周期观察者
    WidgetsBinding.instance.addObserver(this);
    // 初始化应用生命周期处理器（监听 Ctrl+C 等信号）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppLifecycleHandler.initialize(ref);
    });
  }

  @override
  void dispose() {
    // 移除生命周期观察者
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    
    // 当应用进入 detached 状态（即将关闭）时，清理会议
    if (state == AppLifecycleState.detached ||
        state == AppLifecycleState.paused) {
      AppLifecycleHandler.handleAppClosing(ref);
    }
  }

  @override
  Widget build(BuildContext context) {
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
