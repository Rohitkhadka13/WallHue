import 'package:ai_home_decor/core/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hexFromColor formats opaque colors for the render API', () {
    expect(hexFromColor(const Color(0xFFC96F4A)), '#C96F4A');
    expect(hexFromColor(const Color(0x80FFFFFF)), '#FFFFFF');
    expect(hexFromColor(const Color(0xFF000000)), '#000000');
  });

  test('the curated palette has unique, readable entries', () {
    expect(wallPalette.length, greaterThanOrEqualTo(10));
    expect(
      wallPalette.map((entry) => entry.name).toSet().length,
      wallPalette.length,
    );
    for (final entry in wallPalette) {
      expect(entry.name, isNotEmpty);
    }
  });
}
