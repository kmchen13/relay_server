import 'dart:io';

import '../constants.dart';
import '../utils/json_utils.dart';

/// Handler public pour exposer la version cliente courante.
///
/// Endpoint :
///   GET /lastClientVersion

Future<void> handleClientVersion(HttpRequest req) async {
  print('Handling /lastClientVersion request...');
  if (req.method != 'GET') {
    jsonResponse(
      req.response,
      {
        'status': 'error',
        'message': 'method not allowed',
      },
      statusCode: HttpStatus.methodNotAllowed,
    );
    return; // jsonResponse ferme déjà la réponse
  }

  jsonResponse(
    req.response,
    {
      'last_client_version': lastClientVersion,
    },
  );
  // Pas de req.response.close() ici : jsonResponse s'en charge.
}
