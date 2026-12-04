import 'package:flutter/material.dart';

class WallColor {
  const WallColor(this.name, this.color);

  final String name;
  final Color color;
}

/// A curated set of interior paint colors, ordered warm to cool.
const wallPalette = <WallColor>[
  WallColor('Chalk', Color(0xFFF1ECE2)),
  WallColor('Linen', Color(0xFFE4D8C4)),
  WallColor('Sand', Color(0xFFD3BA9A)),
  WallColor('Clay', Color(0xFFC96F4A)),
  WallColor('Rust', Color(0xFFB04E32)),
  WallColor('Blush', Color(0xFFD9A79F)),
  WallColor('Sage', Color(0xFFA9B6A1)),
  WallColor('Olive', Color(0xFF7C8F6B)),
  WallColor('Forest', Color(0xFF47594B)),
  WallColor('Teal', Color(0xFF3E6F6B)),
  WallColor('Mist', Color(0xFFAAC5D0)),
  WallColor('Denim', Color(0xFF5C7289)),
  WallColor('Ink', Color(0xFF3A3A3A)),
];

String hexFromColor(Color color) {
  final argb = color.toARGB32();
  return '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

Color contrastOn(Color color) =>
    ThemeData.estimateBrightnessForColor(color) == Brightness.dark
    ? Colors.white
    : const Color(0xFF221F1A);
