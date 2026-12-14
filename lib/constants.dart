library constants;

bool _debug = true;
bool get debug => _debug;
void setDebug(bool v) => _debug = v;
const String appName = "Relay_server";
const int noMsgDelaySeconds = 5;
const String version = "3.3.0";
String lastClientVersion = '0.0.0';

/// Met à jour la version cliente actuelle.
void setLastClientVersion(String v) {
  lastClientVersion = v;
}
