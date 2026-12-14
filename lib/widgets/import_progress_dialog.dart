import 'dart:async';

import 'package:flutter/material.dart';

/// Menjalankan tugas impor sambil menampilkan dialog progres yang tidak bisa
/// ditutup, lalu menutupnya otomatis setelah selesai/gagal.
class ImportProgress {
  const ImportProgress._();

  static Future<T> run<T>(
    BuildContext context,
    String label,
    Future<T> Function() work,
  ) async {
    final ready = Completer<BuildContext>();
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        useRootNavigator: true,
        builder: (dialogContext) {
          if (!ready.isCompleted) {
            ready.complete(dialogContext);
          }
          return PopScope(
            canPop: false,
            child: AlertDialog(
              content: Row(
                children: [
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  const SizedBox(width: 18),
                  Expanded(child: Text(label)),
                ],
              ),
            ),
          );
        },
      ),
    );

    final dialogContext = await ready.future;
    try {
      return await work();
    } finally {
      if (dialogContext.mounted) {
        Navigator.of(dialogContext).pop();
      }
    }
  }
}
