import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Utilitário de segurança e regras puras do perfil Cliente e Clube Rokuzen:
/// - Hash de senha com sal aleatório e iterações HMAC-SHA256 (`pbkdf2_sha256$...`);
/// - Emissão e verificação de token assinado (`HMAC-SHA256`) para autorização
///   das rotas `/cliente/*` (nunca confia em IDs crus enviados pelo frontend);
/// - Motor puro e idempotente de cálculo de selos e recompensas do Clube Rokuzen.
abstract final class FidelidadeService {
  static const int selosPorRecompensa = 8;
  static const int _iteracoesHash = 10000;
  static const String _segredoPadrao =
      'rokuzen_connect_clube_token_secret_2026_imt';

  static String get _segredoAtivo {
    final envSecret = Platform.environment['TOKEN_SECRET']?.trim();
    return (envSecret != null && envSecret.length >= 16)
        ? envSecret
        : _segredoPadrao;
  }

  // =========================================================================
  // 1. HASH DE SENHAS (PBKDF2-HMAC-SHA256 COM SAL)
  // =========================================================================

  static String gerarHashSenha(String senha, {String? salFixo}) {
    final sal = salFixo ?? _gerarSalAleatorio();
    final hash = _derivarChave(senha, sal, _iteracoesHash);
    return 'pbkdf2_sha256\$$_iteracoesHash\$$sal\$$hash';
  }

  static bool verificarSenha(String senhaInformada, String hashArmazenado) {
    if (senhaInformada.isEmpty || hashArmazenado.isEmpty) return false;
    final partes = hashArmazenado.split('\$');
    if (partes.length != 4 || partes[0] != 'pbkdf2_sha256') {
      return false;
    }
    final iteracoes = int.tryParse(partes[1]) ?? _iteracoesHash;
    final sal = partes[2];
    final esperado = partes[3];
    final calculado = _derivarChave(senhaInformada, sal, iteracoes);
    return _comparacaoTempoConstante(calculado, esperado);
  }

  static String _gerarSalAleatorio() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String _derivarChave(String senha, String sal, int iteracoes) {
    final hmac = Hmac(sha256, utf8.encode(senha));
    List<int> bloco = hmac.convert(utf8.encode('$sal:1')).bytes;
    List<int> resultado = List<int>.from(bloco);
    for (int i = 1; i < iteracoes; i++) {
      bloco = hmac.convert(bloco).bytes;
      for (int j = 0; j < resultado.length; j++) {
        resultado[j] ^= bloco[j];
      }
    }
    return base64UrlEncode(resultado).replaceAll('=', '');
  }

  static bool _comparacaoTempoConstante(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  // =========================================================================
  // 2. TOKEN DE SESSÃO ASSINADO (HMAC-SHA256) PARA AUTORIZAÇÃO DO CLIENTE
  // =========================================================================

  static String emitirTokenCliente({
    required String clienteId,
    required String login,
    DateTime? agora,
    String? segredo,
  }) {
    final chave = segredo ?? _segredoAtivo;
    final exp = (agora ?? DateTime.now())
        .add(const Duration(hours: 24))
        .millisecondsSinceEpoch;
    final payloadJson = jsonEncode({
      'sub': clienteId,
      'login': login,
      'perfil': 'cliente',
      'exp': exp,
    });
    final payloadB64 =
        base64UrlEncode(utf8.encode(payloadJson)).replaceAll('=', '');
    final assinatura = _assinar(payloadB64, chave);
    return '$payloadB64.$assinatura';
  }

  /// Valida a assinatura e expiração do token e devolve o `cli_ukey` (`sub`)
  /// autenticado, ou `null` se o token for inválido/forjado/expirado.
  static String? validarTokenCliente(
    String? tokenOuHeader, {
    DateTime? agora,
    String? segredo,
  }) {
    final chave = segredo ?? _segredoAtivo;
    if (tokenOuHeader == null || tokenOuHeader.trim().isEmpty) return null;
    var token = tokenOuHeader.trim();
    if (token.toLowerCase().startsWith('bearer ')) {
      token = token.substring(7).trim();
    }
    final partes = token.split('.');
    if (partes.length != 2) return null;

    final payloadB64 = partes[0];
    final assinaturaRecebida = partes[1];
    final assinaturaEsperada = _assinar(payloadB64, chave);
    if (!_comparacaoTempoConstante(assinaturaRecebida, assinaturaEsperada)) {
      return null;
    }

    try {
      final normalizado = base64Url.normalize(payloadB64);
      final mapa = jsonDecode(utf8.decode(base64Url.decode(normalizado)));
      if (mapa is! Map<String, dynamic>) return null;
      if (mapa['perfil'] != 'cliente') return null;
      final sub = mapa['sub'];
      final exp = mapa['exp'];
      if (sub is! String || sub.isEmpty || exp is! int) return null;
      final ref = (agora ?? DateTime.now()).millisecondsSinceEpoch;
      if (ref > exp) return null;
      return sub;
    } catch (_) {
      return null;
    }
  }

  static String _assinar(String conteudo, String segredo) {
    final hmac = Hmac(sha256, utf8.encode(segredo));
    final digest = hmac.convert(utf8.encode(conteudo));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  // =========================================================================
  // 3. REGRAS DE NEGÓCIO DO CLUBE ROKUZEN (8 SELOS = 1 SESSÃO GRATUITA)
  // =========================================================================

  /// Avalia se uma sessão é elegível para gerar 1 selo de fidelidade:
  /// - status deve ser `concluido`;
  /// - não pode ser sessão gratuita (`ehGratuita == false` e `valor > 0`).
  static bool sessaoElegivelParaSelo({
    required String status,
    required double valor,
    required bool ehGratuita,
  }) {
    if (ehGratuita) return false;
    if (valor <= 0) return false;
    return status.trim().toLowerCase() == 'concluido';
  }

  /// Calcula o resumo completo do Clube Rokuzen a partir da lista de
  /// movimentações auditáveis (`credito`, `resgate`, `estorno`).
  ///
  /// Regras garantidas:
  /// - Uma mesma sessão (`atd_ukey`) nunca gera mais de um crédito (`+1`);
  /// - Um mesmo agendamento gratuito (`atd_ukey`) só pode ter um resgate (`-8`)
  ///   e no máximo um estorno (`+8`) caso tenha sido resgatado anteriormente;
  /// - Selos excedentes são preservados (ex.: 10 selos -> 1 recompensa + 2 no cartão atual).
  static ResumoFidelidade calcularResumo(
    List<MovimentoFidelidade> movimentos,
  ) {
    final creditosRegistrados = <String>{};
    final resgatesAtivos = <String>{};
    final estornosRegistrados = <String>{};
    final auditados = <MovimentoFidelidade>[];

    var saldoTotal = 0;
    var totalConquistados = 0;
    var totalResgatados = 0;

    for (final m in movimentos) {
      final atd = m.atendimentoId.trim();
      if (atd.isEmpty) continue;

      if (m.tipo == 'credito') {
        if (creditosRegistrados.contains(atd)) continue; // Idempotência
        creditosRegistrados.add(atd);
        saldoTotal += 1;
        totalConquistados += 1;
        auditados.add(m);
      } else if (m.tipo == 'resgate') {
        if (resgatesAtivos.contains(atd)) continue;
        if (saldoTotal < selosPorRecompensa) continue;
        resgatesAtivos.add(atd);
        saldoTotal -= selosPorRecompensa;
        totalResgatados += 1;
        auditados.add(m);
      } else if (m.tipo == 'estorno') {
        if (!resgatesAtivos.contains(atd)) continue;
        if (estornosRegistrados.contains(atd)) continue; // Devolve uma única vez
        estornosRegistrados.add(atd);
        saldoTotal += selosPorRecompensa;
        if (totalResgatados > 0) totalResgatados -= 1;
        auditados.add(m);
      }
    }

    if (saldoTotal < 0) saldoTotal = 0;

    final recompensasDisponiveis = saldoTotal ~/ selosPorRecompensa;
    final selosExcedentes = saldoTotal % selosPorRecompensa;
    // Se o cliente tem pelo menos 1 recompensa disponível e 0 excedentes (ex.: 8 ou 16 selos),
    // o cartão atual mostra 8/8 preenchidos para celebrar a conquista!
    // Se ele tem 10 selos (1 recompensa + 2 excedentes), o cartão atual mostra 8/8 ou 2/8
    // distinguindo recompensas disponíveis, saldo total e progresso do cartão.
    final selosNoCartao =
        (recompensasDisponiveis > 0 && selosExcedentes == 0)
            ? selosPorRecompensa
            : selosExcedentes;
    final faltamParaProxima =
        selosNoCartao == selosPorRecompensa
            ? 0
            : (selosPorRecompensa - selosNoCartao);
    final progressoPercentual =
        ((selosNoCartao / selosPorRecompensa) * 100).round();

    final String mensagem;
    if (recompensasDisponiveis > 0) {
      mensagem = recompensasDisponiveis == 1
          ? (selosExcedentes > 0
              ? 'Parabéns! Você tem 1 sessão gratuita disponível e +$selosExcedentes selo${selosExcedentes == 1 ? '' : 's'} no novo cartão.'
              : 'Parabéns! Você conquistou uma sessão gratuita.')
          : 'Parabéns! Você possui $recompensasDisponiveis sessões gratuitas disponíveis para resgate.';
    } else if (selosNoCartao == 0) {
      mensagem = 'Comece sua jornada de bem-estar.';
    } else if (selosNoCartao == 7) {
      mensagem = 'Você está a uma sessão da sua recompensa!';
    } else {
      mensagem =
          'Faltam apenas $faltamParaProxima selos para sua sessão gratuita!';
    }

    return ResumoFidelidade(
      saldoTotal: saldoTotal,
      selosNoCartao: selosNoCartao,
      selosExcedentes: selosExcedentes,
      metaSelos: selosPorRecompensa,
      faltamParaProxima: faltamParaProxima,
      recompensasDisponiveis: recompensasDisponiveis,
      progressoPercentual: progressoPercentual,
      totalSelosConquistados: totalConquistados,
      totalRecompensasUsadas: totalResgatados,
      mensagem: mensagem,
      historico: auditados.reversed.toList(),
    );
  }
}

class MovimentoFidelidade {
  const MovimentoFidelidade({
    required this.id,
    required this.clienteId,
    required this.atendimentoId,
    required this.tipo,
    required this.selos,
    required this.descricao,
    required this.data,
  });

  final int id;
  final String clienteId;
  final String atendimentoId;
  /// `credito` (+1), `resgate` (-8) ou `estorno` (+8).
  final String tipo;
  final int selos;
  final String descricao;
  final DateTime data;

  Map<String, Object?> paraJson() => {
        'id': id,
        'clienteId': clienteId,
        'atendimentoId': atendimentoId,
        'tipo': tipo,
        'selos': selos,
        'descricao': descricao,
        'data': data.toIso8601String(),
      };
}

class ResumoFidelidade {
  const ResumoFidelidade({
    required this.saldoTotal,
    required this.selosNoCartao,
    required this.selosExcedentes,
    required this.metaSelos,
    required this.faltamParaProxima,
    required this.recompensasDisponiveis,
    required this.progressoPercentual,
    required this.totalSelosConquistados,
    required this.totalRecompensasUsadas,
    required this.mensagem,
    required this.historico,
  });

  final int saldoTotal;
  final int selosNoCartao;
  final int selosExcedentes;
  final int metaSelos;
  final int faltamParaProxima;
  final int recompensasDisponiveis;
  final int progressoPercentual;
  final int totalSelosConquistados;
  final int totalRecompensasUsadas;
  final String mensagem;
  final List<MovimentoFidelidade> historico;

  bool get podeResgatar => recompensasDisponiveis > 0;

  Map<String, Object?> paraJson() => {
        'saldoTotal': saldoTotal,
        'selosNoCartao': selosNoCartao,
        'selosExcedentes': selosExcedentes,
        'metaSelos': metaSelos,
        'faltamParaProxima': faltamParaProxima,
        'recompensasDisponiveis': recompensasDisponiveis,
        'progressoPercentual': progressoPercentual,
        'totalSelosConquistados': totalSelosConquistados,
        'totalRecompensasUsadas': totalRecompensasUsadas,
        'podeResgatar': podeResgatar,
        'mensagem': mensagem,
        'historico': [for (final h in historico) h.paraJson()],
      };
}
