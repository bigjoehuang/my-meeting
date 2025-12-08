import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_app/utils/error_handler.dart';
import 'package:dio/dio.dart';

void main() {
  group('ErrorHandler', () {
    test('应该将 DioException 转换为友好消息', () {
      final dioException = DioException(
        requestOptions: RequestOptions(path: '/test'),
        response: Response(
          requestOptions: RequestOptions(path: '/test'),
          statusCode: 404,
          data: {'message': '资源未找到'},
        ),
      );

      final message = ErrorHandler.getFriendlyMessage(
        dioException,
        '默认错误消息',
      );

      expect(message, isNotEmpty);
      expect(message, isNot(equals('默认错误消息')));
    });

    test('应该处理网络错误', () {
      final dioException = DioException(
        requestOptions: RequestOptions(path: '/test'),
        type: DioExceptionType.connectionTimeout,
      );

      final message = ErrorHandler.getFriendlyMessage(
        dioException,
        '默认错误消息',
      );

      expect(message, isNotEmpty);
    });

    test('应该处理通用异常', () {
      final exception = Exception('测试异常');

      final message = ErrorHandler.getFriendlyMessage(
        exception,
        '默认错误消息',
      );

      expect(message, isNotEmpty);
    });

    test('应该使用默认消息当无法解析错误时', () {
      final unknownError = '未知错误';

      final message = ErrorHandler.getFriendlyMessage(
        unknownError,
        '默认错误消息',
      );

      expect(message, equals('默认错误消息'));
    });
  });
}


