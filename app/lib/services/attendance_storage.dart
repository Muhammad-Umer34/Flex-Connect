import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/attendance_models.dart';

class AttendanceStorage {
  static const String attendanceDataKey = 'flex_attendance_data';

  static Future<AttendanceSnapshot?> load([String? semesterId]) async {
    final preferences = await SharedPreferences.getInstance();
    String? storedAttendance;

    if (semesterId != null && semesterId.isNotEmpty) {
      storedAttendance = preferences.getString('${attendanceDataKey}_$semesterId');
      if (storedAttendance == null || storedAttendance.isEmpty) {
        final activeSync = preferences.getString('flex_selected_sync_semester');
        if (activeSync == semesterId) {
          storedAttendance = preferences.getString(attendanceDataKey);
        }
      }
    } else {
      storedAttendance = preferences.getString(attendanceDataKey);
    }

    if (storedAttendance == null || storedAttendance.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(storedAttendance);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return AttendanceSnapshot.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(
    Map<String, dynamic> data, [
    String? semesterId,
    bool isCurrent = false,
  ]) async {
    final preferences = await SharedPreferences.getInstance();
    final jsonStr = jsonEncode(data);

    if (semesterId != null && semesterId.isNotEmpty) {
      await preferences.setString('${attendanceDataKey}_$semesterId', jsonStr);
    }

    if (isCurrent || semesterId == null || semesterId.isEmpty) {
      await preferences.setString(attendanceDataKey, jsonStr);
    }
  }
}
