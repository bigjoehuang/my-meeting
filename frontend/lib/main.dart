import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'services/auth_service.dart';
import 'services/api_service.dart';
import 'services/signaling_service.dart';
import 'services/settings_service.dart';
import 'services/webrtc_service.dart';
import 'providers/auth_provider.dart';
import 'providers/meeting_provider.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'config/api_config.dart';
import 'middleware/global_error_handler.dart';
import 'utils/navigator_key.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 初始化全局错误处理器
  final globalErrorHandler = GlobalErrorHandler();
  
  // 抑制键盘事件警告（这是 Flutter 框架在 macOS 上的已知问题，不影响功能）
  FlutterError.onError = (FlutterErrorDetails details) {
    // 如果是键盘事件警告，忽略它
    final exceptionStr = details.exception.toString();
    if (exceptionStr.contains('KeyDownEvent') ||
        exceptionStr.contains('KeyUpEvent') ||
        exceptionStr.contains('physical key is already pressed') ||
        exceptionStr.contains('physical key is not pressed')) {
      // 这是 Flutter 框架的已知问题，可以安全忽略
      return;
    }
    
    // 使用全局错误处理器处理Flutter错误
    globalErrorHandler.handleError(
      details,
      details.stack,
      context: 'Flutter框架',
      showToUser: false, // Flutter框架错误通常不需要显示给用户
    );
    
    // 其他错误正常处理
    FlutterError.presentError(details);
  };
  
  // 捕获异步错误
  PlatformDispatcher.instance.onError = (error, stack) {
    globalErrorHandler.handleError(
      error,
      stack,
      context: '异步错误',
      showToUser: true,
    );
    return true;
  };

  // 初始化设置服务并加载服务器地址
  final settingsService = SettingsService();
  final serverBaseUrl = await settingsService.getServerBaseUrl();
  ApiConfig.setBaseUrl(serverBaseUrl);

  // 初始化服务
  final authService = AuthService();
  await authService.init();

  final apiService = ApiService(authService);
  final signalingService = SignalingService(authService);
  final webrtcService = WebRTCService(signalingService);

  // 创建 Provider
  final authProvider = AuthProvider(authService, apiService);
  final meetingProvider = MeetingProvider(apiService, signalingService, webrtcService);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: authProvider),
        ChangeNotifierProvider.value(value: meetingProvider),
        Provider.value(value: apiService),
        Provider.value(value: signalingService),
        Provider.value(value: settingsService),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

    return GlobalErrorHandlerWidget(
      child: MaterialApp(
        navigatorKey: navigatorKey, // 设置全局NavigatorKey
        title: '会议应用',
        theme: ThemeData(
          primarySwatch: Colors.blue,
          visualDensity: VisualDensity.adaptivePlatformDensity,
          useMaterial3: true,
        ),
        home: authProvider.isLoggedIn ? const HomeScreen() : const LoginScreen(),
        routes: {
          '/login': (context) => const LoginScreen(),
          '/home': (context) => const HomeScreen(),
        },
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
