import 'dart:io';
import 'dart:convert';
import 'dart:math';

import '../services/messages_repository.dart';
import '../constants.dart';
import '../utils/json_utils.dart';
import '../utils/player_utils.dart';

// ---------------------------------------------------------------------------
// Sessions administrateur
// ---------------------------------------------------------------------------

const String adminCookieName = 'relay_admin_session';

const Duration adminSessionDuration = Duration(hours: 8);

class AdminSession {
  final String csrfToken;
  final DateTime expiresAt;

  AdminSession({
    required this.csrfToken,
    required this.expiresAt,
  });
}

final Map<String, AdminSession> adminSessions = {};

String generateSecureToken() {
  final random = Random.secure();

  final bytes = List<int>.generate(
    32,
    (_) => random.nextInt(256),
  );

  return base64UrlEncode(bytes).replaceAll('=', '');
}

void createAdminSession(HttpResponse response) {
  final sessionId = generateSecureToken();
  final csrfToken = generateSecureToken();

  final expiresAt = DateTime.now().add(adminSessionDuration);

  adminSessions[sessionId] = AdminSession(
    csrfToken: csrfToken,
    expiresAt: expiresAt,
  );

  final cookie = Cookie(adminCookieName, sessionId)
    ..httpOnly = true
    ..secure = true
    ..path = '/admin'
    ..maxAge = adminSessionDuration.inSeconds
    ..expires = expiresAt.toUtc()
    ..sameSite = SameSite.strict;

  response.cookies.add(cookie);
}

AdminSession? getValidAdminSession(HttpRequest req) {
  String? sessionId;

  for (final cookie in req.cookies) {
    if (cookie.name == adminCookieName) {
      sessionId = cookie.value;
      break;
    }
  }

  if (sessionId == null) return null;

  final session = adminSessions[sessionId];

  if (session == null) return null;

  if (DateTime.now().isAfter(session.expiresAt)) {
    adminSessions.remove(sessionId);
    return null;
  }

  return session;
}

void destroyAdminSession(HttpRequest req, HttpResponse response) {
  for (final cookie in req.cookies) {
    if (cookie.name == adminCookieName) {
      adminSessions.remove(cookie.value);
      break;
    }
  }

  response.cookies.add(
    Cookie(adminCookieName, '')
      ..httpOnly = true
      ..secure = true
      ..path = '/admin'
      ..maxAge = 0
      ..expires = DateTime.utc(1970)
      ..sameSite = SameSite.strict,
  );
}

// ---------------------------------------------------------------------------
// Page de connexion
// ---------------------------------------------------------------------------

Future<void> showAdminLogin(HttpResponse response) async {
  response.statusCode = HttpStatus.ok;
  response.headers.contentType = ContentType.html;

  response.write('''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>Admin login</title>
<style>
body {
  background:#000;
  color:#fff;
  font-family:Arial;
  padding:30px;
}
input,button {
  padding:10px;
  font-size:16px;
}
</style>
</head>
<body>

<h2>Administration Relay Server</h2>

<form method="POST" action="/admin/login">
<input
  type="password"
  name="token"
  placeholder="Admin token"
  required
>
<button type="submit">Connexion</button>
</form>

</body>
</html>
''');

  await response.close();
}

// ---------------------------------------------------------------------------
// Traitement des routes administrateur
// ---------------------------------------------------------------------------

Future<void> handleAdmin(
  HttpRequest req,
  PlayersRepository repo,
) async {
  final path = req.uri.path;

  // -------------------------------------------------------------------------
  // GET /admin/login
  // -------------------------------------------------------------------------

  if (path == '/admin/login' && req.method == 'GET') {
    await showAdminLogin(req.response);
    return;
  }

  // -------------------------------------------------------------------------
  // POST /admin/login
  // -------------------------------------------------------------------------

  if (path == '/admin/login' && req.method == 'POST') {
    final content = await utf8.decodeStream(req);
    final formData = Uri.splitQueryString(content);

    final submittedToken = formData['token'] ?? '';

    if (adminToken.isEmpty || submittedToken != adminToken) {
      req.response.statusCode = HttpStatus.forbidden;
      req.response.headers.contentType = ContentType.html;

      req.response.write('''
        <h2>Accès refusé</h2>
        <a href="/admin/login">Réessayer</a>
      ''');

      await req.response.close();
      return;
    }

    createAdminSession(req.response);

    req.response.statusCode = HttpStatus.seeOther;
    req.response.headers.set(
      HttpHeaders.locationHeader,
      '/admin/players',
    );

    await req.response.close();
    return;
  }

  // -------------------------------------------------------------------------
  // POST /admin/logout
  // -------------------------------------------------------------------------

  if (path == '/admin/logout' && req.method == 'POST') {
    final session = getValidAdminSession(req);

    if (session == null) {
      req.response.statusCode = HttpStatus.forbidden;
      await req.response.close();
      return;
    }

    final content = await utf8.decodeStream(req);
    final formData = Uri.splitQueryString(content);

    if (formData['csrf'] != session.csrfToken) {
      req.response.statusCode = HttpStatus.forbidden;
      await req.response.close();
      return;
    }

    destroyAdminSession(req, req.response);

    req.response.statusCode = HttpStatus.seeOther;
    req.response.headers.set(
      HttpHeaders.locationHeader,
      '/admin/login',
    );

    await req.response.close();
    return;
  }

  // -------------------------------------------------------------------------
  // Authentification Bearer ou cookie de session
  // -------------------------------------------------------------------------

  final auth = req.headers.value('authorization');

  final bearerValid = adminToken.isNotEmpty && auth == 'Bearer $adminToken';

  final session = getValidAdminSession(req);

  if (!bearerValid && session == null) {
    if (req.method == 'GET' && path == '/admin/players') {
      req.response.statusCode = HttpStatus.seeOther;
      req.response.headers.set(
        HttpHeaders.locationHeader,
        '/admin/login',
      );

      await req.response.close();
      return;
    }

    jsonResponse(
      req.response,
      {
        'status': 'error',
        'message': 'forbidden',
      },
      statusCode: HttpStatus.forbidden,
    );

    await req.response.close();
    return;
  }

  // -------------------------------------------------------------------------
  // Vérification CSRF
  // -------------------------------------------------------------------------

  Map<String, String> formData = {};

  if (req.method == 'POST' && session != null && !bearerValid) {
    final content = await utf8.decodeStream(req);

    formData = Uri.splitQueryString(content);

    if (formData['csrf'] != session.csrfToken) {
      jsonResponse(
        req.response,
        {
          'status': 'error',
          'message': 'invalid csrf token',
        },
        statusCode: HttpStatus.forbidden,
      );

      await req.response.close();
      return;
    }
  }

  bool refresh = false;

  switch (path) {
    // -----------------------------------------------------------------------
    // POST /admin/toggleDebug
    // -----------------------------------------------------------------------

    case '/admin/toggleDebug' when req.method == 'POST':
      setDebug(!debug);

      if (debug) {
        print("[v$version] 🐞 debug mode enabled");
      } else {
        print("[v$version] 🐞 debug mode disabled");
      }

      refresh = true;
      break;

    // -----------------------------------------------------------------------
    // POST /admin/clear
    // -----------------------------------------------------------------------

    case '/admin/clear' when req.method == 'POST':
      await repo.clear();

      if (debug) {
        print("[v$version] 🧹 messages table cleared");
      }

      refresh = true;
      break;

    // -----------------------------------------------------------------------
    // POST /admin/entryDelete
    // -----------------------------------------------------------------------

    case '/admin/entryDelete' when req.method == 'POST':
      if (bearerValid) {
        final content = await utf8.decodeStream(req);
        formData = Uri.splitQueryString(content);
      }

      final user = formData['user'] ?? '';
      final partner = formData['partner'] ?? '';
      final dateStr = formData['date'] ?? '';

      final date = int.tryParse(dateStr);

      if (user.isEmpty || date == null) {
        jsonResponse(
          req.response,
          {
            'status': 'error',
            'message': 'missing parameters',
          },
          statusCode: HttpStatus.badRequest,
        );

        await req.response.close();
        return;
      }

      await repo.deleteMessage(user, partner, date);

      if (debug) {
        print("[v$version] 🗑 message supprimé $user/$partner/$date");
      }

      refresh = true;
      break;

    // -----------------------------------------------------------------------
    // POST /admin/updateClientVersion
    // -----------------------------------------------------------------------

    case '/admin/updateClientVersion' when req.method == 'POST':
      final content = await utf8.decodeStream(req);

      String? newVersion;

      try {
        final data = jsonDecode(content);

        if (data is Map && data['version'] is String) {
          newVersion = data['version'] as String;
        }
      } catch (_) {
        final updateData = Uri.splitQueryString(content);
        newVersion = updateData['version'];
      }

      if (newVersion == null ||
          !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(newVersion)) {
        jsonResponse(
          req.response,
          {
            'status': 'error',
            'message': 'invalid or missing version',
          },
          statusCode: HttpStatus.badRequest,
        );

        await req.response.close();
        return;
      }

      setLastClientVersion(newVersion);

      if (debug) {
        print("[v$version] ⬆ client version updated to $newVersion");
      }

      jsonResponse(
        req.response,
        {
          'status': 'ok',
          'last_client_version': lastClientVersion,
        },
      );

      await req.response.close();
      return;
  }

  // -------------------------------------------------------------------------
  // Redirection après commande POST
  // -------------------------------------------------------------------------

  if (refresh) {
    req.response.statusCode = HttpStatus.seeOther;

    req.response.headers.set(
      HttpHeaders.locationHeader,
      '/admin/players',
    );

    await req.response.close();
    return;
  }

  // -------------------------------------------------------------------------
  // Affichage GET /admin/players
  // -------------------------------------------------------------------------

  if (req.method == 'GET' && path == '/admin/players') {
    req.response.statusCode = HttpStatus.ok;
    req.response.headers.contentType = ContentType.html;

    req.response.write(
      await showMessagesAsHTML(
        repo,
        session?.csrfToken ?? '',
      ),
    );

    await req.response.close();
    return;
  }

  // -------------------------------------------------------------------------
  // Route inconnue
  // -------------------------------------------------------------------------

  req.response.statusCode = HttpStatus.notFound;
  await req.response.close();
}
