import 'package:facturas_app/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('las sesiones con el servidor antiguo pasan al nuevo', () {
    expect(ApiClient.currentUrl('https://movil.peoplecore.com.co'), 'https://vendora.peoplecore.com.co');
    expect(ApiClient.currentUrl('http://MOVIL.peoplecore.com.co'), 'https://vendora.peoplecore.com.co');
    expect(ApiClient.currentUrl('http://192.168.1.5:8080'), 'http://192.168.1.5:8080');
    expect(ApiClient.defaultServerUrl, 'https://vendora.peoplecore.com.co');
  });
}
