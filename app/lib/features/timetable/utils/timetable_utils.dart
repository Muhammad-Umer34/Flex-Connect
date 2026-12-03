import 'package:flutter/material.dart';
import 'package:app/theme/app_palette.dart';

Color getDeptColor(String dept) {
  // Sections look like BCS-6B / MDS-1A: drop the degree letter so BCS maps to CS.
  final d = dept.toUpperCase();
  switch (RegExp(r'^[BMP][A-Z]{2}$').hasMatch(d) ? d.substring(1) : d) {
    case 'CS':
      return AppPalette.accentNow;
    case 'SE':
      return AppPalette.success;
    case 'AI':
      return AppPalette.accentNow;
    case 'DS':
      return AppPalette.accentNow;
    case 'CY':
      return AppPalette.danger;
    case 'BA':
      return AppPalette.warning;
    case 'FT':
      return AppPalette.success;
    default:
      return AppPalette.faint;
  }
}

String getDeptFullName(String dept) {
  switch (dept.toUpperCase()) {
    case 'CS':
      return 'Computer Science';
    case 'SE':
      return 'Software Engineering';
    case 'AI':
      return 'Artificial Intelligence';
    case 'DS':
      return 'Data Science';
    case 'CY':
      return 'Cyber Security';
    case 'BA':
      return 'Business Administration';
    case 'FT':
      return 'FinTech';
    default:
      return 'Department of $dept';
  }
}
