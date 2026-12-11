import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int? statusCode; // null = network problem (no response)
  const ApiException(this.message, {this.statusCode});

  bool get isAuthError => statusCode == 401 || statusCode == 403;

  @override
  String toString() => message;
}

const _host = 'dummyjson.com';
const _timeout = Duration(seconds: 10);

Uri apiUri(String path, [Map<String, String>? query]) =>
    Uri.https(_host, path, query);

/// One place that does the request, checks the status code and maps every
/// failure to a human-friendly [ApiException].
Future<dynamic> requestJson(
  String method,
  Uri uri, {
  Map<String, dynamic>? body,
  String? token,
}) async {
  try {
    final headers = {
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    final http.Response response;
    if (method == 'POST') {
      response = await http
          .post(uri, headers: headers, body: jsonEncode(body ?? {}))
          .timeout(_timeout);
    } else {
      response = await http.get(uri, headers: headers).timeout(_timeout);
    }

    final code = response.statusCode;
    if (code == 200 || code == 201) return jsonDecode(response.body);

    String? serverMessage;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['message'] is String) {
        serverMessage = decoded['message'] as String;
      }
    } catch (_) {}

    if (code == 400 || code == 422) {
      throw ApiException(
        serverMessage ?? 'Invalid request ($code).',
        statusCode: code,
      );
    }
    if (code == 401 || code == 403) {
      throw ApiException(
        serverMessage ?? 'Access denied ($code). Please log in again.',
        statusCode: code,
      );
    }
    if (code == 404) {
      throw const ApiException('Item does not exist (404).', statusCode: 404);
    }
    if (code >= 500) {
      throw ApiException(
        'Server maintenance, please retry later ($code).',
        statusCode: code,
      );
    }
    throw ApiException('Request failed with status $code.', statusCode: code);
  } on ApiException {
    rethrow;
  } on TimeoutException {
    throw const ApiException('The request timed out. Check your connection.');
  } on FormatException {
    throw const ApiException('The server returned invalid data.');
  } catch (_) {
    throw const ApiException(
      'No internet connection. Check your network and try again.',
    );
  }
}
