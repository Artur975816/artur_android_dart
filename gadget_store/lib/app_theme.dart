import 'package:flutter/material.dart';

ThemeData buildAppTheme(Brightness brightness) => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: Colors.deepPurple,
    brightness: brightness,
  ),
);
