import 'dart:io';

String getTimestamp() {
  final now = DateTime.now();
  final h = now.hour.toString().padLeft(2, '0');
  final m = now.minute.toString().padLeft(2, '0');
  final s = now.second.toString().padLeft(2, '0');
  final ms = now.millisecond.toString().padLeft(3, '0');
  return '[$h:$m:$s.$ms]';
}

String logHeader(String caller) {
  return "[$caller]${getTimestamp()}";
}

void wait(msTime) async {
  await Future.delayed(Duration(milliseconds: msTime), () {});
}

const String _lastClientVersionFile = 'last_client_version.txt';

String _lastClientVersion = '0.0.0';

String get lastClientVersion => _lastClientVersion;

void setLastClientVersion(String v) {
  _lastClientVersion = v;
  try {
    File(_lastClientVersionFile).writeAsStringSync(v);
  } catch (_) {
    // Écriture disque impossible → on garde la valeur en mémoire.
  }
}

/// À appeler une fois au démarrage du relay pour recharger la valeur.
void loadLastClientVersion() {
  try {
    final file = File(_lastClientVersionFile);
    if (file.existsSync()) {
      final content = file.readAsStringSync().trim();
      if (RegExp(r'^\d+\.\d+\.\d+$').hasMatch(content)) {
        _lastClientVersion = content;
      }
    }
  } catch (_) {
    // Fichier illisible → on garde '0.0.0'.
  }
}
