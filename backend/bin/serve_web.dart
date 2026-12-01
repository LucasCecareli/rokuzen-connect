import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_static/shelf_static.dart';

/// Servidor estático leve para servir o bundle Web/PWA (`../build/web`) na
/// rede Wi-Fi local (iPhone Safari, Android Chrome e Desktop).
Future<void> main(List<String> args) async {
  final host = Platform.environment['WEB_HOST'] ?? '0.0.0.0';
  final port = int.tryParse(Platform.environment['WEB_PORT'] ?? '') ?? 8090;
  final dir = Directory('../build/web');

  if (!dir.existsSync()) {
    stderr.writeln(
      'Erro: pasta build/web não encontrada. Execute "flutter build web --release" na raiz do projeto.',
    );
    exit(1);
  }

  final handler = createStaticHandler(
    dir.path,
    defaultDocument: 'index.html',
  );

  final server = await shelf_io.serve(handler, host, port);
  print(
    'Rokuzen Connect Web/PWA servindo build/web em '
    'http://${server.address.host}:${server.port}',
  );
}
