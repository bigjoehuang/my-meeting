import 'package:json_annotation/json_annotation.dart';

part 'response_model.g.dart';

/// 统一的 API 响应模型
@JsonSerializable(genericArgumentFactories: true)
class ApiResponse<T> {
  final int code;
  final String? message;
  final T? data;

  ApiResponse({
    required this.code,
    this.message,
    this.data,
  });

  factory ApiResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Object? json) fromJsonT,
  ) =>
      _$ApiResponseFromJson(json, fromJsonT);

  Map<String, dynamic> toJson(Object? Function(T value) toJsonT) =>
      _$ApiResponseToJson(this, toJsonT);

  /// 检查响应是否成功
  bool get isSuccess => code == 200;

  /// 获取数据，如果失败则抛出异常
  T getDataOrThrow() {
    if (!isSuccess) {
      throw Exception(message ?? '请求失败');
    }
    if (data == null) {
      throw Exception('响应数据为空');
    }
    return data as T;
  }
}

/// 分页响应模型
@JsonSerializable(genericArgumentFactories: true)
class PaginatedResponse<T> {
  final List<T> items;
  final int total;
  final int page;
  final int pageSize;

  PaginatedResponse({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  factory PaginatedResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Object? json) fromJsonT,
  ) =>
      _$PaginatedResponseFromJson(json, fromJsonT);

  Map<String, dynamic> toJson(Object? Function(T value) toJsonT) =>
      _$PaginatedResponseToJson(this, toJsonT);
}

/// 消息列表响应
@JsonSerializable()
class MessagesResponse {
  final List<Map<String, dynamic>> messages;

  MessagesResponse({required this.messages});

  factory MessagesResponse.fromJson(Map<String, dynamic> json) =>
      _$MessagesResponseFromJson(json);

  Map<String, dynamic> toJson() => _$MessagesResponseToJson(this);
}

/// 参与者列表响应
@JsonSerializable()
class ParticipantsResponse {
  final List<Map<String, dynamic>> participants;

  ParticipantsResponse({required this.participants});

  factory ParticipantsResponse.fromJson(Map<String, dynamic> json) =>
      _$ParticipantsResponseFromJson(json);

  Map<String, dynamic> toJson() => _$ParticipantsResponseToJson(this);
}

/// 空响应（用于不需要返回数据的 API）
@JsonSerializable()
class EmptyResponse {
  EmptyResponse();

  factory EmptyResponse.fromJson(Map<String, dynamic> json) =>
      _$EmptyResponseFromJson(json);

  Map<String, dynamic> toJson() => _$EmptyResponseToJson(this);
}

