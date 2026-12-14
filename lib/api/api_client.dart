import 'package:dio/dio.dart';
import 'package:darb/api/api_config.dart';
import 'tokon_storag.dart';
import 'package:darb/app_settings.dart';

/// An error already translated to a message the user can read.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.fieldErrors = const <String, String>{},
    this.unauthorized = false,
  });

  final String message;
  final int? statusCode;

  /// Validation messages by field name (HTTP 400).
  final Map<String, String> fieldErrors;

  /// True when a protected request was rejected.
  final bool unauthorized;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient._() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: ApiConfig.connectTimeout,
        receiveTimeout: ApiConfig.receiveTimeout,
        sendTimeout: ApiConfig.receiveTimeout,
        headers: <String, dynamic>{
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(InterceptorsWrapper(onRequest: _onRequest));
  }

  static final ApiClient instance = ApiClient._();

  late final Dio _dio;

  /// Called when a protected request returns 401.
  void Function()? onSessionExpired;

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.headers['Accept-Language'] = AppSettings.instance.language.code;

    if (options.extra['auth'] == true) {
      final String? token = await TokenStorage.instance.read();

      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }

    handler.next(options);
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    bool auth = false,
    Duration? receiveTimeout,
  }) {
    return _send(
      'GET',
      path,
      query: query,
      auth: auth,
      receiveTimeout: receiveTimeout,
    );
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Object? body,
    bool auth = false,
  }) {
    return _send('POST', path, body: body, auth: auth);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    bool auth = false,
    Duration? receiveTimeout,
  }) async {
    try {
      final Response<dynamic> response = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: Options(
          method: method,
          extra: <String, dynamic>{'auth': auth},
          receiveTimeout: receiveTimeout,
        ),
      );

      final Object? data = response.data;

      if (data is Map<String, dynamic>) {
        return data;
      }

      throw const ApiException('Unexpected response from the server.');
    } on DioException catch (e) {
      throw await _map(e, auth: auth);
    }
  }

  Future<ApiException> _map(DioException e, {required bool auth}) async {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiException('The server took too long to respond.');

      case DioExceptionType.connectionError:
        return const ApiException(
          'Cannot reach the server. Check your connection.',
        );

      case DioExceptionType.badResponse:
        break;

      case DioExceptionType.cancel:
        return const ApiException('The request was cancelled.');

      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return const ApiException('Something went wrong. Please try again.');
    }

    final int status = e.response?.statusCode ?? 0;
    final Object? body = e.response?.data;

    final String? serverMessage = _messageOf(body);
    final Map<String, String> fields = _fieldErrors(body);

    switch (status) {
      case 400:
        return ApiException(
          serverMessage ??
              (fields.isNotEmpty
                  ? fields.values.first
                  : 'Please check the information you entered.'),
          statusCode: status,
          fieldErrors: fields,
        );

      case 401:
        if (auth) {
          await TokenStorage.instance.clear();
          onSessionExpired?.call();
        }

        return ApiException(
          serverMessage ?? 'Please sign in again.',
          statusCode: status,
          unauthorized: auth,
        );

      case 404:
        return ApiException(serverMessage ?? 'Not found.', statusCode: status);

      case 409:
        return ApiException(
          'This email is already registered.',
          statusCode: status,
        );

      default:
        if (status >= 500) {
          return ApiException(
            'Server error. Please try again later.',
            statusCode: status,
          );
        }

        return ApiException(
          serverMessage ?? 'Something went wrong. Please try again.',
          statusCode: status,
        );
    }
  }

  static String? _messageOf(Object? body) {
    if (body is Map) {
      final Object? message = body['message'] ?? body['error'];

      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }

      final Object? errors = body['errors'];

      if (errors is List) {
        final List<String> texts = errors.whereType<String>().toList();

        if (texts.isNotEmpty) {
          return texts.join('\n');
        }
      }
    }

    return null;
  }

  /// Accepts {field: "msg"}, {field: ["msg"]},
  /// and [{field, message}].
  static Map<String, String> _fieldErrors(Object? body) {
    final Map<String, String> result = <String, String>{};

    if (body is! Map) return result;

    final Object? errors = body['errors'];

    if (errors is Map) {
      errors.forEach((Object? key, Object? value) {
        final String text = value is List
            ? value.whereType<String>().join(' ')
            : '${value ?? ''}';

        if (text.trim().isNotEmpty) {
          result['$key'] = text.trim();
        }
      });
    } else if (errors is List) {
      for (final Object? item in errors) {
        if (item is Map) {
          final Object? field = item['field'] ?? item['param'] ?? item['path'];

          final Object? message = item['message'] ?? item['msg'];

          if (field != null && message != null) {
            result['$field'] = '$message';
          }
        }
      }
    }

    return result;
  }
}
