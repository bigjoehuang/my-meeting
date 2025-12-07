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
    
    // 异步初始化（不阻塞 UI）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeApp();
    });
  }

  /// 初始化应用（异步执行，不阻塞 UI）
  Future<void> _initializeApp() async {
    // 初始化认证服务
    try {
      await ref.read(authNotifierProvider.notifier).initialize();
    } catch (e) {
      // 初始化失败时的错误处理（不影响应用启动）
      debugPrint('认证初始化失败: $e');
    }
    
    // 初始化应用生命周期处理器（监听 Ctrl+C 等信号）
    AppLifecycleHandler.initialize(ref);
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
    
    debugPrint('📱 [应用生命周期] 状态变化: $state');
    
    // 只在应用真正关闭（detached）时清理会议
    // paused: 应用进入后台（锁屏、切换到其他应用等）- 保持连接
    // inactive: 应用处于非活动状态（如来电时）- 保持连接
    // resumed: 应用从后台恢复 - 无需操作
    // detached: 应用即将关闭 - 清理会议
    if (state == AppLifecycleState.detached) {
      debugPrint('🛑 [应用生命周期] 应用即将关闭，开始清理会议...');
      AppLifecycleHandler.handleAppClosing(ref);
    } else if (state == AppLifecycleState.paused) {
      debugPrint('⏸️ [应用生命周期] 应用进入后台（锁屏或切换到其他应用），保持会议连接');
      // 不清理会议，保持连接
    } else if (state == AppLifecycleState.inactive) {
      debugPrint('⏸️ [应用生命周期] 应用处于非活动状态（如来电），保持会议连接');
      // 不清理会议，保持连接
    } else if (state == AppLifecycleState.resumed) {
      debugPrint('▶️ [应用生命周期] 应用从后台恢复，会议连接应该仍然活跃');
      // 应用恢复，无需操作（连接应该仍然活跃）
    }
  }

  @override
  Widget build(BuildContext context) {
    // 根据认证状态显示相应页面
    final authState = ref.watch(authNotifierProvider);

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
