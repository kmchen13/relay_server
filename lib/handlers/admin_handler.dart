import 'dart:io';
import 'dart:convert';

import '../services/messages_repository.dart';
import '../constants.dart';
import '../utils/json_utils.dart';
import '../utils/player_utils.dart';

Future<void> handleAdmin(
  HttpRequest req,
  PlayersRepository repo,
) async {
  // ---------------------------------------------------------------------------
  // Vérification du token pour TOUTES les routes /admin/*
  // ---------------------------------------------------------------------------
  final auth = req.headers.value('authorization');
  if (adminToken.isEmpty || auth != 'Bearer $adminToken') {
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

  bool refresh = false;

  switch (req.uri.path) {
    case '/admin/toggleDebug' when req.method == 'POST':
      setDebug(!debug);

      if (debug) {
        print("[v$version] 🐞 debug mode enabled");
      } else {
        print("[v$version] 🐞 debug mode disabled");
      }

      refresh = true;
      break;

    case '/admin/clear' when req.method == 'POST':
      await repo.clear();

      if (debug) {
        print("[v$version] 🧹 messages table cleared");
      }

      refresh = true;
      break;

    case '/admin/entryDelete' when req.method == 'POST':
      final content = await utf8.decodeStream(req);
      final formData = Uri.splitQueryString(content);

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
        return;
      }

      await repo.deleteMessage(user, partner, date);

      if (debug) {
        print("[v$version] 🗑 message supprimé $user/$partner/$date");
      }

      refresh = true;
      break;

    // -------------------------------------------------------------------------
    // GET /admin/lastClientVersion
    // -------------------------------------------------------------------------
    case '/admin/lastClientVersion' when req.method == 'GET':
      jsonResponse(
        req.response,
        {
          'last_client_version': lastClientVersion,
        },
      );
      await req.response.close();
      return;

    // -------------------------------------------------------------------------
    // POST /admin/updateClientVersion
    // -------------------------------------------------------------------------
    case '/admin/updateClientVersion' when req.method == 'POST':
      final content = await utf8.decodeStream(req);

      String? newVersion;

      try {
        final data = jsonDecode(content);
        if (data is Map && data['version'] is String) {
          newVersion = data['version'] as String;
        }
      } catch (_) {
        final formData = Uri.splitQueryString(content);
        newVersion = formData['version'];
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

  // traitement commun des POST admin
  if (refresh) {
    req.response.statusCode = HttpStatus.seeOther;

    req.response.headers.set(
      HttpHeaders.locationHeader,
      '/admin/players',
    );

    await req.response.close();
    return;
  }

  // affichage normal GET /admin/players
  req.response.statusCode = HttpStatus.ok;
  req.response.headers.contentType = ContentType.html;
  req.response.write(await showMessagesAsHTML(repo));
  await req.response.close();
}
