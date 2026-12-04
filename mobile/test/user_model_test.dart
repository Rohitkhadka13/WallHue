import 'package:ai_home_decor/models/user_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('displayName turns an email into a readable account label', () {
    const user = UserDetailsResponse(email: 'jane.doe@example.com');

    expect(user.displayName, 'Jane Doe');
  });

  test('displayName ignores numeric smoke-test suffixes', () {
    const user = UserDetailsResponse(
      email: 'wallhue.smoke.1795690274@example.com',
    );

    expect(user.displayName, 'Wallhue Smoke');
  });

  test('displayName never renders an empty identity', () {
    const user = UserDetailsResponse();

    expect(user.displayName, 'Your Wallhue account');
  });
}
