import 'package:json_annotation/json_annotation.dart';

part 'response_model.g.dart';

/// 统一的 API 响应模型
@JsonSerializable(genericArgumentFactories: true)
class ApiResponse<T> {
  final int code;
  final String? message;
  @JsonKey(fromJson: _dataFromJson, toJson: _dataToJson)
  final T? data;

  ApiResponse({
    required this.code,
    this.message,
    this.data,
  });

  factory ApiResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Object? json)? fromJsonT,
  ) =>
      _$ApiResponseFromJson(json, fromJsonT);

  Map<String, dynamic> toJson(Object? Function(T value)? toJsonT) =>
      _$ApiResponseToJson(this, toJsonT);

  /// 从 JSON 中提取 data 字段
  static T? _dataFromJson<T>(Object? json, T Function(Object? json)? fromJsonT) {
    if (json == null) return null;
    if (fromJsonT == null) return json as T?;
    return fromJsonT(json);
  }

  /// 将 data 转换为 JSON
  static Object? _dataToJson<T>(T? value, Object? Function(T value)? toJsonT) {
    if (value == null) return null;
    if (toJsonT == null) return value;
    return toJsonT(value);
  }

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

