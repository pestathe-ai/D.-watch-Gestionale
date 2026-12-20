import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'store.dart';
import 'theme.dart';

/// Foto dei pezzi: file piccoli (circa 50 KB) nella memoria privata dell'app.
/// Non entrano nel backup JSON. Il nome file è `<idOrologio>_<timestamp>.jpg`:
/// il timestamp cambia a ogni sostituzione, così l'immagine si aggiorna subito.
class PhotoStore {
  Directory? _dir;
  final Map<String, File> _files = {};

  Future<void> init() async {
    try {
      final base = await getApplicationDocumentsDirectory();
      _dir = Directory('${base.path}/photos');
      await _dir!.create(recursive: true);
      _files.clear();
      for (final f in _dir!.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        final i = name.indexOf('_');
        if (i > 0) _files[name.substring(0, i)] = f;
      }
    } catch (_) {
      _dir = null;
    }
  }

  bool get available => _dir != null;

  File? fileFor(String watchId) => _files[watchId];

  bool has(String watchId) => _files.containsKey(watchId);

  int get count => _files.length;

  int get bytes {
    var n = 0;
    for (final f in _files.values) {
      try {
        n += f.lengthSync();
      } catch (_) {}
    }
    return n;
  }

  /// Salva la foto scelta (già ridotta dal selettore) al posto di quella vecchia.
  Future<void> save(String watchId, String sourcePath) async {
    final dir = _dir;
    if (dir == null) return;
    final src = File(sourcePath);
    final dest = File('${dir.path}/${watchId}_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await src.copy(dest.path);
    await remove(watchId);
    _files[watchId] = dest;
    try {
      await src.delete();
    } catch (_) {}
  }

  Future<void> remove(String watchId) async {
    final f = _files.remove(watchId);
    if (f == null) return;
    try {
      await f.delete();
    } catch (_) {}
  }

  /// Elimina le foto dei pezzi indicati. Restituisce quante ne ha tolte.
  Future<int> removeMany(Iterable<String> ids) async {
    var n = 0;
    for (final id in ids.toList()) {
      if (has(id)) {
        await remove(id);
        n++;
      }
    }
    return n;
  }

  /// All'avvio: toglie le foto dei pezzi eliminati e quelle dei pezzi venduti da oltre un anno.
  Future<void> cleanup(Db db) async {
    if (!available) return;
    final cutoff = DateTime.now().subtract(const Duration(days: 365)).toIso8601String().substring(0, 10);
    final byId = {for (final w in db.watches) w.id: w};
    final drop = <String>[];
    for (final id in _files.keys) {
      final w = byId[id];
      if (w == null) {
        drop.add(id);
      } else if (w.isSold && (w.saleDate ?? '9999').compareTo(cutoff) < 0) {
        drop.add(id);
      }
    }
    await removeMany(drop);
  }
}

String fmtBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  return '${(b / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
}

/// Miniatura rotonda del pezzo; se non c'è la foto mostra [fallback].
class WatchThumb extends StatelessWidget {
  final Watch watch;
  final Widget fallback;
  final double size;
  const WatchThumb({super.key, required this.watch, required this.fallback, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final f = app.photos.fileFor(watch.id);
    if (f == null) return fallback;
    return Semantics(
      button: true,
      label: 'Foto di ${watch.name}',
      child: GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InteractiveViewer(child: Image.file(f, fit: BoxFit.contain)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(watch.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: context.tk.border)),
        child: ClipOval(
          child: Image.file(
            f,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: (size * 3).round(),
            errorBuilder: (_, __, ___) => fallback,
          ),
        ),
      ),
    ),
    );
  }
}
