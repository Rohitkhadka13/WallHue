import 'package:ai_home_decor/network/api_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiConfig.normalize', () {
    test('adds a scheme when the user types host:port', () {
      expect(
        ApiConfig.normalize('192.168.1.20:8000'),
        'http://192.168.1.20:8000',
      );
    });

    test('trims whitespace and a trailing slash', () {
      expect(
        ApiConfig.normalize(' http://192.168.1.20:8000/ '),
        'http://192.168.1.20:8000',
      );
    });

    test('accepts https without an explicit port', () {
      expect(
        ApiConfig.normalize('https://decor.example.com'),
        'https://decor.example.com',
      );
    });

    test('preserves IPv6 addresses', () {
      expect(ApiConfig.normalize('http://[::1]:8000'), 'http://[::1]:8000');
    });

    test('rejects empty, unsupported, and path-bearing addresses', () {
      expect(() => ApiConfig.normalize(''), throwsFormatException);
      expect(
        () => ApiConfig.normalize('ftp://host:8000'),
        throwsFormatException,
      );
      expect(
        () => ApiConfig.normalize('http://host:8000/api'),
        throwsFormatException,
      );
    });
  });
}
