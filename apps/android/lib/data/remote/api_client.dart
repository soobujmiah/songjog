import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Base URL of the Songjog platform backend, injected at build time with
/// `--dart-define=SONGJOG_API_BASE_URL=https://...`. Empty means no backend
/// is configured for this build; online features then say so instead of
/// pretending to work.
const String kApiBaseUrl = String.fromEnvironment('SONGJOG_API_BASE_URL');

class ApiResponse {
  const ApiResponse(this.statusCode, this.body);

  final int statusCode;

  /// Decoded JSON (map, list or null).
  final Object? body;

  bool get ok => statusCode >= 200 && statusCode < 300;
}

/// Failure categories the UI can explain without exposing server details.
enum ApiFailureKind { notConfigured, offline, unauthorized, forbidden, notFound, rejected, server }

class ApiException implements Exception {
  const ApiException(this.kind, {this.statusCode, this.code});

  final ApiFailureKind kind;
  final int? statusCode;

  /// Server error key such as `error.lms.course_not_found`, when present.
  final String? code;

  @override
  String toString() => 'ApiException($kind, $statusCode, $code)';
}

/// Raw transport so tests can replace the network.
abstract interface class ApiTransport {
  Future<ApiResponse> send(String method, String path, {Object? body, String? token});
}

class HttpApiTransport implements ApiTransport {
  HttpApiTransport(this.baseUrl, {HttpClient? client, this.timeout = const Duration(seconds: 20)})
      : _client = client ?? HttpClient();

  final String baseUrl;
  final HttpClient _client;
  final Duration timeout;

  @override
  Future<ApiResponse> send(String method, String path, {Object? body, String? token}) async {
    final uri = Uri.parse(baseUrl.endsWith('/') ? '${baseUrl.substring(0, baseUrl.length - 1)}$path' : '$baseUrl$path');
    if (uri.scheme != 'https' && uri.host != 'localhost' && uri.host != '10.0.2.2') {
      // Never send phone numbers, codes or session tokens over plain HTTP.
      throw const ApiException(ApiFailureKind.notConfigured);
    }
    try {
      final request = await _client.openUrl(method, uri).timeout(timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (token != null) request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      Object? decoded;
      if (text.isNotEmpty) {
        try {
          decoded = jsonDecode(text);
        } on FormatException {
          decoded = null;
        }
      }
      return ApiResponse(response.statusCode, decoded);
    } on SocketException {
      throw const ApiException(ApiFailureKind.offline);
    } on TimeoutException {
      throw const ApiException(ApiFailureKind.offline);
    } on HandshakeException {
      throw const ApiException(ApiFailureKind.offline);
    } on HttpException {
      throw const ApiException(ApiFailureKind.offline);
    }
  }
}

/// JSON client with consistent error mapping.
class ApiClient {
  ApiClient(this._transport);

  /// A client for builds without a configured backend: every call reports
  /// [ApiFailureKind.notConfigured].
  ApiClient.unconfigured() : _transport = null;

  factory ApiClient.fromEnvironment() =>
      kApiBaseUrl.isEmpty ? ApiClient.unconfigured() : ApiClient(HttpApiTransport(kApiBaseUrl));

  final ApiTransport? _transport;

  bool get isConfigured => _transport != null;

  Future<Object?> get(String path, {String? token}) => _call('GET', path, token: token);

  Future<Object?> post(String path, {Object? body, String? token}) =>
      _call('POST', path, body: body ?? const <String, Object?>{}, token: token);

  Future<Object?> patch(String path, {Object? body, String? token}) =>
      _call('PATCH', path, body: body ?? const <String, Object?>{}, token: token);

  Future<Object?> put(String path, {Object? body, String? token}) =>
      _call('PUT', path, body: body ?? const <String, Object?>{}, token: token);

  Future<Object?> _call(String method, String path, {Object? body, String? token}) async {
    final transport = _transport;
    if (transport == null) throw const ApiException(ApiFailureKind.notConfigured);
    final response = await transport.send(method, path, body: body, token: token);
    if (response.ok) return response.body;
    final code = _errorCode(response.body);
    switch (response.statusCode) {
      case 401:
        throw ApiException(ApiFailureKind.unauthorized, statusCode: 401, code: code);
      case 403:
        throw ApiException(ApiFailureKind.forbidden, statusCode: 403, code: code);
      case 404:
        throw ApiException(ApiFailureKind.notFound, statusCode: 404, code: code);
      default:
        throw ApiException(
          response.statusCode >= 500 ? ApiFailureKind.server : ApiFailureKind.rejected,
          statusCode: response.statusCode,
          code: code,
        );
    }
  }

  static String? _errorCode(Object? body) {
    if (body is Map) {
      final message = body['message'];
      if (message is String) return message;
      if (message is List && message.isNotEmpty && message.first is String) {
        return message.first as String;
      }
    }
    return null;
  }
}
