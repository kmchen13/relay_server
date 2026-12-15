library constants;

import 'dart:io' show Platform;

bool _debug = true;
bool get debug => _debug;
void setDebug(bool v) => _debug = v;
const String appName = "Relay_server";
const int noMsgDelaySeconds = 5;
const String version = "3.3.1";

/// Token partagé pour protéger les endpoints /admin.
/// Lu depuis l'environnement système au démarrage du relay.
final String adminToken = Platform.environment['ADMIN_TOKEN'] ?? '';

String lastClientVersion = '0.0.0';

/// Met à jour la version cliente actuelle.
void setLastClientVersion(String v) {
  lastClientVersion = v;
}
