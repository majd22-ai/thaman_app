import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/services/server/lan_server_service.dart';

Future<({int statusCode, Map<String, dynamic> json})> _sendRequest({
  required String method,
  required int port,
  required String path,
}) async {
  final client = HttpClient();
  try {
    final uri = Uri(scheme: 'http', host: '127.0.0.1', port: port, path: path);
    final req = await client.openUrl(method, uri);
    final res = await req.close();
    final raw = await utf8.decoder.bind(res).join();
    return (
      statusCode: res.statusCode,
      json: jsonDecode(raw) as Map<String, dynamic>,
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  test('starts on 127.0.0.1:0, serves /api/health, handles 404/405, and stops cleanly', () async {
    final server = LanServerService();
    expect(server.isRunning, isFalse);
    expect(server.port, isNull);

    final port = await server.start(
      address: InternetAddress.loopbackIPv4,
      preferredPort: 0,
    );
    expect(server.isRunning, isTrue);
    expect(port, greaterThan(0));
    expect(server.port, port);

    final health = await _sendRequest(
      method: 'GET',
      port: port,
      path: '/api/health',
    );
    expect(health.statusCode, HttpStatus.ok);
    expect(health.json, {
      'status': 'ok',
      'app': 'thaman',
      'protocol_version': 1,
    });

    final notFound = await _sendRequest(
      method: 'GET',
      port: port,
      path: '/api/unknown',
    );
    expect(notFound.statusCode, HttpStatus.notFound);
    expect(notFound.json['error'], 'not_found');

    final wrongMethod = await _sendRequest(
      method: 'POST',
      port: port,
      path: '/api/health',
    );
    expect(wrongMethod.statusCode, HttpStatus.methodNotAllowed);
    expect(wrongMethod.json['error'], 'method_not_allowed');

    await server.stop();
    await server.stop(); // آمن عند الاستدعاء المتكرر
    expect(server.isRunning, isFalse);
    expect(server.port, isNull);
  });

  test('falls back to the next free port when preferred port is occupied', () async {
    final blocker = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final server = LanServerService();
    try {
      final assigned = await server.start(
        address: InternetAddress.loopbackIPv4,
        preferredPort: blocker.port,
      );
      expect(assigned, isNot(blocker.port));
      expect(assigned, greaterThan(blocker.port));

      final health = await _sendRequest(
        method: 'GET',
        port: assigned,
        path: '/api/health',
      );
      expect(health.statusCode, HttpStatus.ok);
    } finally {
      await server.stop();
      await blocker.close(force: true);
    }
  });

  test('localIPv4Addresses returns a list without loopback addresses', () async {
    final server = LanServerService();
    final ips = await server.localIPv4Addresses();
    expect(ips, isA<List<String>>());
    expect(ips.contains('127.0.0.1'), isFalse);
  });
}
