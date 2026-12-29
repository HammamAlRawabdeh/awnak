import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.code);
  final String code;
  @override
  String toString() => 'ApiException($code)';
}

/// Talks to the Awnak server.
class Api {
  Api(this.baseUrl, {this.token, http.Client? client}) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  String? token;

  Future<Map<String, dynamic>> request(String method, String path, [Map<String, dynamic>? body]) async {
    final res = await _send(method, path, body);
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } on Object {
      throw const ApiException('server_error');
    }
    if (res.statusCode != 200) throw ApiException(data['error'] as String? ?? 'server_error');
    return data;
  }

  Future<Uint8List> download(String path) async {
    final res = await _send('GET', path);
    if (res.statusCode != 200) throw const ApiException('server_error');
    return res.bodyBytes;
  }

  Future<http.Response> _send(String method, String path, [Map<String, dynamic>? body]) async {
    try {
      final req = http.Request(method, Uri.parse('$baseUrl/api$path'))..headers['content-type'] = 'application/json';
      if (token != null) req.headers['authorization'] = 'Bearer $token';
      if (body != null) req.body = jsonEncode(body);
      return await _client.send(req).then(http.Response.fromStream).timeout(const Duration(seconds: 15));
    } on Exception {
      throw const ApiException('network');
    }
  }
}
