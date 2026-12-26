import 'dart:io';

import 'package:path/path.dart' as p;

/// Writes text beside its destination and replaces it after flushing.
/// Each writer owns a unique temporary directory on the destination filesystem.
void writeTextAtomically(File target, String contents) {
  target.parent.createSync(recursive: true);
  final workspace = target.parent.createTempSync('.zarvan-write-');
  try {
    final temporary = File(p.join(workspace.path, 'contents'));
    temporary.writeAsStringSync(contents, flush: true);
    temporary.renameSync(target.path);
  } finally {
    try {
      workspace.deleteSync(recursive: true);
    } on FileSystemException {
      // Preserve the write result if temporary-directory cleanup fails.
    }
  }
}
