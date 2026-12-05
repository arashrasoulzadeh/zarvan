import 'dart:io';

/// Writes text beside its destination and only replaces the destination after
/// the complete contents have been flushed to disk.
void writeTextAtomically(File target, String contents) {
  target.parent.createSync(recursive: true);
  final temporary = File('${target.path}.tmp');
  try {
    temporary.writeAsStringSync(contents, flush: true);
    temporary.renameSync(target.path);
  } on FileSystemException {
    try {
      if (temporary.existsSync()) temporary.deleteSync();
    } on FileSystemException {
      // Keep the original write error; the temporary file can be removed later.
    }
    rethrow;
  }
}
