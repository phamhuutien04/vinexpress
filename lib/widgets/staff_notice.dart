import 'package:flutter/material.dart';
import 'app_snack_bar.dart';

/// Convenience entry point; all screens share AppSnackBar's presentation.
class StaffNotice {
  static void show(BuildContext context, String message, {bool error = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(AppSnackBar(content: Text(message), error: error));
  }
}
