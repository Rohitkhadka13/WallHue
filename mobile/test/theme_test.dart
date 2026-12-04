import 'package:ai_home_decor/core/theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Regression: the style overrides used to drop the ink color, so headings
  // and the account email rendered white on light surfaces.
  test('app text styles keep the ink color', () {
    final theme = buildAppTheme();

    expect(theme.textTheme.headlineMedium?.color, ink);
    expect(theme.textTheme.titleLarge?.color, ink);
    expect(theme.textTheme.titleMedium?.color, ink);
    expect(theme.textTheme.bodyMedium?.color, ink);
    expect(theme.textTheme.labelLarge?.color, ink);
  });
}
