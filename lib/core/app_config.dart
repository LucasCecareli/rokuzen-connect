import 'package:flutter/foundation.dart';

/// Configurações gerais do app.
abstract final class AppConfig {
  /// Ativa o modo de demonstração offline:
  ///  - pode ser habilitado em tempo de execução/compilação com `--dart-define=DEMO_MODE=true`;
  ///  - funciona 100% em memória (sem depender de internet ou do banco na nuvem);
  ///  - contempla os 3 perfis (Terapeuta, Administrador e Cliente/Mariana Costa com 7 sessões
  ///    pagas concluídas + 8ª sessão pronta para finalizar no programa de fidelidade).
  static const bool modoDemonstracao =
      bool.fromEnvironment('DEMO_MODE', defaultValue: false);

  /// Data da apresentação usada no modo de demonstração (`--dart-define=DEMO_DATE=2026-12-01`).
  static const String _dataDemoDefinida =
      String.fromEnvironment('DEMO_DATE', defaultValue: '2026-12-01');

  /// Horário da apresentação usado no modo de demonstração (`--dart-define=DEMO_TIME=09:00`).
  static const String _horaDemoDefinida =
      String.fromEnvironment('DEMO_TIME', defaultValue: '09:00');

  /// Data e hora usadas como "agora" no modo de demonstração.
  static DateTime get agoraDemonstracao {
    final d = DateTime.tryParse(_dataDemoDefinida) ?? DateTime(2026, 12, 1);
    final partes = _horaDemoDefinida.split(':');
    final h = partes.length == 2 ? (int.tryParse(partes[0]) ?? 9) : 9;
    final m = partes.length == 2 ? (int.tryParse(partes[1]) ?? 0) : 0;
    return DateTime(d.year, d.month, d.day, h, m);
  }

  /// Tempo simulado de carregamento (mostra os skeletons das telas).
  static const Duration atrasoSimulado = Duration(milliseconds: 250);

  /// URL completa do backend passada via `--dart-define=API_URL=http://192.168.0.10:8081`.
  static const String _apiUrlDefinida = String.fromEnvironment('API_URL');

  /// Host do backend passado via `--dart-define=API_HOST=192.168.0.10`.
  static const String _apiHostDefinido = String.fromEnvironment('API_HOST');

  /// Porta do backend (padrão 8081), configurável via `--dart-define=API_PORT=8081`.
  static const int apiPort = int.fromEnvironment('API_PORT', defaultValue: 8081);

  /// Endereço base da API para todas as plataformas (Web/PWA, Android, iOS, Desktop).
  ///
  /// Ordem de resolução:
  /// 1. `--dart-define=API_URL=...` (permite apontar celular físico ou build para qualquer IP/URL);
  /// 2. `--dart-define=API_HOST=...` (monta `http://<API_HOST>:<API_PORT>`);
  /// 3. Web / PWA (Android, iPhone, Desktop): usa o mesmo host da página aberta (`Uri.base.host`);
  /// 4. Emulador Android: `http://10.0.2.2:<API_PORT>`;
  /// 5. Windows, macOS, Linux e Simulador iOS: `http://127.0.0.1:<API_PORT>`.
  static String get apiBaseUrl {
    final urlCustom = _apiUrlDefinida.trim();
    if (urlCustom.isNotEmpty) {
      return urlCustom.endsWith('/')
          ? urlCustom.substring(0, urlCustom.length - 1)
          : urlCustom;
    }

    final hostCustom = _apiHostDefinido.trim();
    if (hostCustom.isNotEmpty) {
      return 'http://$hostCustom:$apiPort';
    }

    if (kIsWeb) {
      final host = Uri.base.host.isEmpty ? '127.0.0.1' : Uri.base.host;
      // Em localhost/127.0.0.1 ou rede local (HTTP), o backend Shelf escuta em HTTP na porta apiPort.
      // Em produção HTTPS (caso API_URL não seja passada), preserva HTTPS se não for loopback.
      final ehLoopback = host == 'localhost' || host == '127.0.0.1';
      final scheme = (!ehLoopback && Uri.base.scheme == 'https') ? 'https' : 'http';
      return '$scheme://$host:$apiPort';
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:$apiPort';
    }

    return 'http://127.0.0.1:$apiPort';
  }
}

/// Data e hora atuais do app (respeita o modo de demonstração).
/// Relógio injetável (somente testes): fixa o `agora()` do app.
DateTime? agoraSobrescrito;

DateTime agora() =>
    agoraSobrescrito ??
    (AppConfig.modoDemonstracao ? AppConfig.agoraDemonstracao : DateTime.now());
