import 'dart:convert';

import 'package:backend/config/database.dart';
import 'package:backend/repositories/admin_repository.dart';
import 'package:backend/services/fidelidade_service.dart';
import 'package:dotenv/dotenv.dart';

/// Repositório do perfil Cliente (`app_cliente_conta`, `cli`, `atd`,
/// `app_status_atendimento` e `app_fidelidade_movimento`).
///
/// Reutiliza `AdminRepository` para catálogo de unidades/serviços e cálculo
/// real de horários livres dos terapeutas (`agendaTerapeutas`).
class ClienteRepository {
  final AdminRepository _adminRepo;

  ClienteRepository({AdminRepository? adminRepo})
      : _adminRepo = adminRepo ?? AdminRepository();

  static const String marcadorRecompensa = '[CLUBE_ROKUZEN_GRATUITA]';

  // ----------------------------------------------------------- autenticação

  /// Autentica um cliente utilizando login e senha (hash PBKDF2-HMAC-SHA256
  /// na tabela satélite `app_cliente_conta`).
  Future<Map<String, dynamic>?> autenticar(String login, String senha) async {
    final loginLimpo = login.trim().toLowerCase();
    if (loginLimpo.isEmpty || senha.isEmpty) return null;

    final conn = await Database.connect();
    try {
      var res = await conn.execute(
        '''
        SELECT cc.cli_ukey, cc.login, cc.senha_hash, cc.foto,
               c.cli_004_c AS nome, c.cli_012_c AS telefone,
               c.cli_001_c AS email, c.cli_017_c AS nascimento
        FROM app_cliente_conta cc
        INNER JOIN cli c ON c.cli_ukey = cc.cli_ukey
        WHERE LOWER(TRIM(cc.login)) = :login
           OR LOWER(TRIM(c.cli_001_c)) = :login
        LIMIT 1
        ''',
        {'login': loginLimpo},
      );

      // Provisionamento automático restrito exclusivamente ao ambiente de
      // demonstração (ALLOW_DEMO_SEED=true no .env): nunca insere contas
      // fictícias no banco real sem autorização.
      final env = DotEnv()..load();
      final permitirDemo =
          (env['ALLOW_DEMO_SEED'] ?? '').trim().toLowerCase() == 'true';
      if (permitirDemo &&
          res.rows.isEmpty &&
          (loginLimpo == 'cliente.maua' ||
              loginLimpo == 'mariana.costa' ||
              loginLimpo == 'mariana.costa@email.com') &&
          senha == 'cliente123') {
        final hashDemo = FidelidadeService.gerarHashSenha('cliente123');
        await conn.execute(
          '''
          INSERT IGNORE INTO cli (cli_ukey, cli_004_c, cli_012_c, cli_001_c, cli_017_c)
          VALUES ('DEMOCLI01', 'Mariana Costa', '(11) 98765-4321', 'mariana.costa@email.com', '1992-05-14 00:00:00')
          ''',
        );
        await conn.execute(
          '''
          INSERT INTO app_cliente_conta (cli_ukey, login, senha_hash, foto)
          VALUES ('DEMOCLI01', 'cliente.maua', :hash, 'avatar:lotus')
          ON DUPLICATE KEY UPDATE
            login = VALUES(login),
            senha_hash = VALUES(senha_hash)
          ''',
          {'hash': hashDemo},
        );
        res = await conn.execute(
          '''
          SELECT cc.cli_ukey, cc.login, cc.senha_hash, cc.foto,
                 c.cli_004_c AS nome, c.cli_012_c AS telefone,
                 c.cli_001_c AS email, c.cli_017_c AS nascimento
          FROM app_cliente_conta cc
          INNER JOIN cli c ON c.cli_ukey = cc.cli_ukey
          WHERE cc.cli_ukey = 'DEMOCLI01'
          LIMIT 1
          ''',
        );
      }

      if (res.rows.isEmpty) return null;
      final row = res.rows.first;
      final hash = row.colByName('senha_hash') ?? '';
      if (!FidelidadeService.verificarSenha(senha, hash)) {
        return null;
      }

      final id = row.colByName('cli_ukey') ?? '';
      if (id.isEmpty) return null;

      final loginConta = row.colByName('login') ?? loginLimpo;
      final token = FidelidadeService.emitirTokenCliente(
        clienteId: id,
        login: loginConta,
      );

      return {
        'id': id,
        'login': loginConta,
        'nome': _texto(row.colByName('nome')) ?? 'Cliente Rokuzen',
        'telefone': _texto(row.colByName('telefone')) ?? '',
        'email': _texto(row.colByName('email')) ?? '',
        'nascimento': _dataOuNulo(row.colByName('nascimento')),
        'foto': _texto(row.colByName('foto')),
        'perfil': 'cliente',
        'token': token,
      };
    } finally {
      await conn.close();
    }
  }

  // ----------------------------------------------------------------- perfil

  Future<Map<String, dynamic>?> buscarPerfil(String clienteId) async {
    final conn = await Database.connect();
    try {
      final res = await conn.execute(
        '''
        SELECT c.cli_ukey, c.cli_004_c AS nome, c.cli_012_c AS telefone,
               c.cli_001_c AS email, c.cli_017_c AS nascimento,
               cc.login, cc.foto
        FROM cli c
        LEFT JOIN app_cliente_conta cc ON cc.cli_ukey = c.cli_ukey
        WHERE c.cli_ukey = :id
        LIMIT 1
        ''',
        {'id': clienteId},
      );
      if (res.rows.isEmpty) return null;
      final row = res.rows.first;
      return {
        'id': row.colByName('cli_ukey'),
        'login': _texto(row.colByName('login')),
        'nome': _texto(row.colByName('nome')) ?? 'Cliente Rokuzen',
        'telefone': _texto(row.colByName('telefone')) ?? '',
        'email': _texto(row.colByName('email')) ?? '',
        'nascimento': _dataOuNulo(row.colByName('nascimento')),
        'foto': _texto(row.colByName('foto')),
        'perfil': 'cliente',
      };
    } finally {
      await conn.close();
    }
  }

  Future<Map<String, dynamic>?> atualizarPerfil({
    required String clienteId,
    required String nome,
    required String telefone,
    String? email,
    String? foto,
    bool atualizarFoto = false,
  }) async {
    final nomeLimpo = nome.trim();
    final telLimpo = telefone.trim();
    if (nomeLimpo.isEmpty || nomeLimpo.length > 100) {
      throw const AdminRecusa('Informe um nome válido.', codigo: 400);
    }
    if (telLimpo.isEmpty || telLimpo.length > 20) {
      throw const AdminRecusa('Informe um telefone válido.', codigo: 400);
    }

    final conn = await Database.connect();
    try {
      await conn.execute(
        '''
        UPDATE cli
        SET cli_004_c = :nome,
            cli_012_c = :telefone,
            cli_001_c = :email
        WHERE cli_ukey = :id
        ''',
        {
          'id': clienteId,
          'nome': nomeLimpo,
          'telefone': telLimpo,
          'email': email?.trim(),
        },
      );

      if (atualizarFoto) {
        await conn.execute(
          '''
          UPDATE app_cliente_conta
          SET foto = :foto,
              atualizado_em = CURRENT_TIMESTAMP
          WHERE cli_ukey = :id
          ''',
          {'id': clienteId, 'foto': foto},
        );
      }
    } finally {
      await conn.close();
    }
    return buscarPerfil(clienteId);
  }

  // ------------------------------------------------ histórico e sessões

  Future<List<Map<String, dynamic>>> listarSessoes({
    required String clienteId,
    required DateTime agora,
  }) async {
    final conn = await Database.connect();
    try {
      await _sincronizarSelosConcluidos(conn, clienteId, agora);

      final res = await conn.execute(
        '''
        SELECT a.atd_ukey, a.und_ukey, a.cli_ukey, a.tpr_ukey, a.usr_ukey,
               a.atd_001_c AS duracao, a.atd_002_c AS inicio, a.atd_003_c AS fim,
               a.atd_004_c AS valor, a.atd_022_c AS obs,
               st.status AS status_salvo, st.iniciado_em AS iniciado_em,
               und.und_001_c AS unidade_nome,
               t.tpr_001_c AS servico_nome,
               COALESCE(NULLIF(TRIM(u.usr_038_c), ''), u.usr_002_c,
                        NULLIF(TRIM(u2.usr_038_c), ''), u2.usr_002_c) AS terapeuta_nome
        FROM atd a
        LEFT JOIN und und ON und.und_ukey = a.und_ukey
        LEFT JOIN tpr t ON t.tpr_ukey = a.tpr_ukey
        LEFT JOIN usr u ON u.usr_ukey = a.usr_ukey
        LEFT JOIN usr u2 ON u.usr_ukey IS NULL AND u2.usr_001_c = a.usr_ukey
        LEFT JOIN app_status_atendimento st ON st.atd_ukey = a.atd_ukey
        WHERE a.cli_ukey = :clienteId
        ORDER BY a.atd_002_c DESC
        ''',
        {'clienteId': clienteId},
      );

      return [
        for (final row in res.rows) _mapearSessao(row, agora),
      ];
    } finally {
      await conn.close();
    }
  }

  // ------------------------------------------------ fidelidade Clube Rokuzen

  Future<ResumoFidelidade> buscarFidelidade({
    required String clienteId,
    required DateTime agora,
  }) async {
    final conn = await Database.connect();
    try {
      await _sincronizarSelosConcluidos(conn, clienteId, agora);
      final movimentos = await _carregarMovimentos(conn, clienteId);
      return FidelidadeService.calcularResumo(movimentos);
    } finally {
      await conn.close();
    }
  }

  /// Sincroniza de forma idempotente todas as sessões pagas concluídas do
  /// cliente na tabela `app_fidelidade_movimento` (chave única `(atd_ukey, tipo)`).
  Future<void> _sincronizarSelosConcluidos(
    ConexaoBanco conn,
    String clienteId,
    DateTime agora,
  ) async {
    final res = await conn.execute(
      '''
      SELECT a.atd_ukey, a.atd_002_c AS inicio, a.atd_003_c AS fim,
             a.atd_001_c AS duracao, a.atd_004_c AS valor, a.atd_022_c AS obs,
             st.status AS status_salvo,
             t.tpr_001_c AS servico_nome,
             und.und_001_c AS unidade_nome
      FROM atd a
      LEFT JOIN app_status_atendimento st ON st.atd_ukey = a.atd_ukey
      LEFT JOIN tpr t ON t.tpr_ukey = a.tpr_ukey
      LEFT JOIN und und ON und.und_ukey = a.und_ukey
      WHERE a.cli_ukey = :clienteId
      ORDER BY a.atd_002_c ASC
      ''',
      {'clienteId': clienteId},
    );

    for (final row in res.rows) {
      final atdId = row.colByName('atd_ukey') ?? '';
      if (atdId.isEmpty) continue;

      final ini = _parseData(row.colByName('inicio'));
      final duracao = int.tryParse(row.colByName('duracao') ?? '') ?? 30;
      var fim = _parseData(row.colByName('fim'));
      if (ini != null && (fim == null || !fim.isAfter(ini))) {
        fim = ini.add(Duration(minutes: duracao));
      }

      final salvo = _texto(row.colByName('status_salvo'));
      final status = salvo ??
          (fim != null && !fim.isAfter(agora) ? 'concluido' : 'confirmado');
      final obs = _texto(row.colByName('obs')) ?? '';
      final valor = double.tryParse(row.colByName('valor') ?? '') ?? 88.0;
      final ehGratuita = obs.contains(marcadorRecompensa) || valor <= 0;

      if (FidelidadeService.sessaoElegivelParaSelo(
        status: status,
        valor: valor,
        ehGratuita: ehGratuita,
      )) {
        final servico = _nomeServico(
          _texto(row.colByName('servico_nome')),
          obs,
        );
        final unidade = _nomeUnidade(row.colByName('unidade_nome'));
        final desc = 'Selo conquistado · $servico ($unidade)';
        await conn.execute(
          '''
          INSERT IGNORE INTO app_fidelidade_movimento
            (cli_ukey, atd_ukey, tipo, selos, descricao)
          VALUES
            (:cli, :atd, 'credito', 1, :desc)
          ''',
          {
            'cli': clienteId,
            'atd': atdId,
            'desc': desc,
          },
        );
      }
    }
  }

  Future<List<MovimentoFidelidade>> _carregarMovimentos(
    ConexaoBanco conn,
    String clienteId,
  ) async {
    final res = await conn.execute(
      '''
      SELECT id, cli_ukey, atd_ukey, tipo, selos, descricao, criado_em
      FROM app_fidelidade_movimento
      WHERE cli_ukey = :cli
      ORDER BY id ASC
      ''',
      {'cli': clienteId},
    );

    return [
      for (final r in res.rows)
        MovimentoFidelidade(
          id: int.tryParse(r.colByName('id') ?? '') ?? 0,
          clienteId: r.colByName('cli_ukey') ?? clienteId,
          atendimentoId: r.colByName('atd_ukey') ?? '',
          tipo: r.colByName('tipo') ?? 'credito',
          selos: int.tryParse(r.colByName('selos') ?? '') ?? 1,
          descricao: _texto(r.colByName('descricao')) ?? 'Movimentação',
          data: _parseData(r.colByName('criado_em')) ?? DateTime.now(),
        ),
    ];
  }

  // ------------------------------------------------ agendamento e resgate

  /// Cria um novo agendamento para o cliente autenticado, reutilizando a
  /// validação real de disponibilidade do `AdminRepository` e consumindo 8
  /// selos caso [usarRecompensa] seja `true`.
  Future<Map<String, dynamic>> agendar({
    required String clienteId,
    required String unidadeId,
    required String servicoId,
    required int duracao,
    required bool comCombo,
    required String terapeutaId,
    required DateTime inicio,
    required DateTime agora,
    required bool usarRecompensa,
  }) async {
    final servico =
        AdminRepository.catalogo.where((s) => s.id == servicoId).firstOrNull;
    if (servico == null) {
      throw const AdminRecusa('Serviço inválido.', codigo: 400);
    }
    final opcao = servico.opcoes.where((o) => o.$1 == duracao).firstOrNull;
    if (opcao == null) {
      throw const AdminRecusa(
        'Duração inválida para este serviço.',
        codigo: 400,
      );
    }
    if (comCombo && !servico.combo) {
      throw const AdminRecusa('Este serviço não tem combo.', codigo: 400);
    }
    if (!inicio.isAfter(agora)) {
      throw const AdminRecusa(
        'Escolha uma data e horário futuros para o agendamento.',
        codigo: 400,
      );
    }

    final conn = await Database.connect();
    try {
      await _sincronizarSelosConcluidos(conn, clienteId, agora);

      if (usarRecompensa) {
        final movimentos = await _carregarMovimentos(conn, clienteId);
        final resumo = FidelidadeService.calcularResumo(movimentos);
        if (!resumo.podeResgatar) {
          throw const AdminRecusa(
            'Saldo de selos insuficiente para resgatar uma sessão gratuita (necessários 8 selos).',
            codigo: 409,
          );
        }
      }

      // Reutiliza o agendamento validado do AdminRepository (que verifica
      // novamente a disponibilidade do terapeuta no horário para evitar conflitos).
      final atendimentoId = await _adminRepo.agendar(
        unidadeId: unidadeId,
        servicoId: servicoId,
        duracao: duracao,
        comCombo: comCombo,
        terapeutaId: terapeutaId,
        pacienteId: clienteId,
        inicio: inicio,
        agora: agora,
      );

      // Garante status inicial 'confirmado' na tabela app_status_atendimento
      await conn.execute(
        '''
        INSERT INTO app_status_atendimento (atd_ukey, usr_ukey, status)
        VALUES (:id, :terapeuta, 'confirmado')
        ON DUPLICATE KEY UPDATE
          status = VALUES(status),
          atualizado_em = CURRENT_TIMESTAMP
        ''',
        {'id': atendimentoId, 'terapeuta': terapeutaId},
      );

      final precoOriginal =
          opcao.$2 + (comCombo ? AdminRepository.combo.preco : 0.0);

      if (usarRecompensa) {
        // Marca o atendimento como gratuito (R$ 0,00) e registra o consumo de 8 selos
        final obsGratuita = [
          if (comCombo) 'Auriculoterapia - Combo',
          marcadorRecompensa,
        ].join(' | ');

        await conn.execute(
          '''
          UPDATE atd
          SET atd_004_c = '0.00',
              atd_022_c = :obs
          WHERE atd_ukey = :id AND cli_ukey = :cli
          ''',
          {
            'id': atendimentoId,
            'cli': clienteId,
            'obs': obsGratuita,
          },
        );

        await conn.execute(
          '''
          INSERT INTO app_fidelidade_movimento
            (cli_ukey, atd_ukey, tipo, selos, descricao)
          VALUES
            (:cli, :atd, 'resgate', -8, :desc)
          ''',
          {
            'cli': clienteId,
            'atd': atendimentoId,
            'desc': 'Resgate de sessão gratuita · ${servico.nome}',
          },
        );

        // Proteção contra resgates simultâneos: após gravar, recalcula o
        // saldo auditável. Se este resgate não foi contabilizado (outro
        // resgate concorrente consumiu os selos), desfaz o agendamento.
        final apos = FidelidadeService.calcularResumo(
          await _carregarMovimentos(conn, clienteId),
        );
        final contabilizado = apos.historico.any(
          (m) => m.atendimentoId == atendimentoId && m.tipo == 'resgate',
        );
        if (!contabilizado) {
          await conn.execute(
            "DELETE FROM app_fidelidade_movimento WHERE atd_ukey = :atd AND tipo = 'resgate'",
            {'atd': atendimentoId},
          );
          await conn.execute(
            '''
            INSERT INTO app_status_atendimento (atd_ukey, usr_ukey, status)
            VALUES (:id, :terapeuta, 'cancelado')
            ON DUPLICATE KEY UPDATE status = VALUES(status)
            ''',
            {'id': atendimentoId, 'terapeuta': terapeutaId},
          );
          throw const AdminRecusa(
            'Saldo de selos insuficiente para resgatar uma sessão gratuita.',
            codigo: 409,
          );
        }
      }

      return {
        'id': atendimentoId,
        'clienteId': clienteId,
        'servicoId': servicoId,
        'servico': servico.nome,
        'duracao': duracao + (comCombo ? AdminRepository.combo.duracao : 0),
        'inicio': inicio.toIso8601String(),
        'valorOriginal': precoOriginal,
        'valorFinal': usarRecompensa ? 0.0 : precoOriginal,
        'usouRecompensa': usarRecompensa,
      };
    } finally {
      await conn.close();
    }
  }

  /// Cancela um agendamento futuro do próprio cliente autenticado.
  /// Se o agendamento utilizou recompensa gratuita, estorna os 8 selos uma única vez.
  Future<void> cancelarSessao({
    required String clienteId,
    required String atendimentoId,
    required DateTime agora,
  }) async {
    final conn = await Database.connect();
    try {
      final res = await conn.execute(
        '''
        SELECT a.atd_ukey, a.cli_ukey, a.usr_ukey, a.atd_002_c AS inicio,
               a.atd_004_c AS valor, a.atd_022_c AS obs,
               st.status AS status_salvo,
               t.tpr_001_c AS servico_nome
        FROM atd a
        LEFT JOIN app_status_atendimento st ON st.atd_ukey = a.atd_ukey
        LEFT JOIN tpr t ON t.tpr_ukey = a.tpr_ukey
        WHERE a.atd_ukey = :id
        LIMIT 1
        ''',
        {'id': atendimentoId},
      );

      if (res.rows.isEmpty) {
        throw const AdminRecusa('Agendamento não encontrado.', codigo: 404);
      }

      final row = res.rows.first;
      final donoId = row.colByName('cli_ukey') ?? '';
      if (donoId != clienteId) {
        throw const AdminRecusa(
          'Você não tem permissão para cancelar agendamentos de outro cliente.',
          codigo: 403,
        );
      }

      final statusAtual = _texto(row.colByName('status_salvo')) ?? 'confirmado';
      if (statusAtual == 'cancelado') {
        throw const AdminRecusa('Este agendamento já foi cancelado.', codigo: 409);
      }
      if (statusAtual == 'concluido' || statusAtual == 'andamento') {
        throw const AdminRecusa(
          'Não é possível cancelar uma sessão em andamento ou já concluída.',
          codigo: 409,
        );
      }

      final inicio = _parseData(row.colByName('inicio'));
      if (inicio != null && !inicio.isAfter(agora)) {
        throw const AdminRecusa(
          'Não é possível cancelar uma sessão cujo horário já passou.',
          codigo: 409,
        );
      }

      await conn.execute(
        '''
        INSERT INTO app_status_atendimento (atd_ukey, usr_ukey, status)
        VALUES (:id, :terapeuta, 'cancelado')
        ON DUPLICATE KEY UPDATE
          status = VALUES(status),
          atualizado_em = CURRENT_TIMESTAMP
        ''',
        {
          'id': atendimentoId,
          'terapeuta': row.colByName('usr_ukey'),
        },
      );

      // Verifica se houve resgate de fidelidade para este agendamento e devolve 8 selos (idempotente)
      final resgate = await conn.execute(
        '''
        SELECT 1 FROM app_fidelidade_movimento
        WHERE cli_ukey = :cli AND atd_ukey = :atd AND tipo = 'resgate'
        LIMIT 1
        ''',
        {'cli': clienteId, 'atd': atendimentoId},
      );
      if (resgate.rows.isNotEmpty) {
        final servico = _nomeServico(
          _texto(row.colByName('servico_nome')),
          _texto(row.colByName('obs')),
        );
        await conn.execute(
          '''
          INSERT IGNORE INTO app_fidelidade_movimento
            (cli_ukey, atd_ukey, tipo, selos, descricao)
          VALUES
            (:cli, :atd, 'estorno', 8, :desc)
          ''',
          {
            'cli': clienteId,
            'atd': atendimentoId,
            'desc': 'Estorno de 8 selos (cancelamento · $servico)',
          },
        );
      }
    } finally {
      await conn.close();
    }
  }

  // ------------------------------------------------------------ mapeamento

  Map<String, dynamic> _mapearSessao(dynamic row, DateTime agora) {
    final ini = _parseData(row.colByName('inicio')) ?? agora;
    final duracao = int.tryParse(row.colByName('duracao') ?? '') ?? 30;
    var fim = _parseData(row.colByName('fim'));
    if (fim == null || !fim.isAfter(ini)) {
      fim = ini.add(Duration(minutes: duracao));
    }

    final salvo = _texto(row.colByName('status_salvo'));
    final status = salvo ?? (!fim.isAfter(agora) ? 'concluido' : 'confirmado');
    final obs = _texto(row.colByName('obs')) ?? '';
    final valor = double.tryParse(row.colByName('valor') ?? '') ?? 88.0;
    final gratuita = obs.contains(marcadorRecompensa) || valor <= 0;
    final comCombo = obs.toLowerCase().contains('auriculoterapia');

    return {
      'id': row.colByName('atd_ukey') ?? '',
      'unidadeId': row.colByName('und_ukey') ?? '1',
      'unidade': _nomeUnidade(row.colByName('unidade_nome')),
      'terapeutaId': row.colByName('usr_ukey') ?? '',
      'terapeuta': _texto(row.colByName('terapeuta_nome')) ?? 'Terapeuta Rokuzen',
      'servico': _nomeServico(_texto(row.colByName('servico_nome')), obs),
      'duracao': duracao,
      'adicionalAuriculo': comCombo ? 10 : 0,
      'inicio': ini.toIso8601String(),
      'fim': fim.toIso8601String(),
      'valor': gratuita ? 0.0 : valor,
      'gratuita': gratuita,
      'status': status,
      'gerouSelo': FidelidadeService.sessaoElegivelParaSelo(
        status: status,
        valor: valor,
        ehGratuita: gratuita,
      ),
    };
  }

  static DateTime? _parseData(String? valor) {
    if (valor == null || valor.trim().isEmpty) return null;
    return DateTime.tryParse(valor.trim().replaceFirst(' ', 'T'));
  }

  static String? _dataOuNulo(String? valor) {
    if (valor == null || valor.length < 10) return null;
    final ano = int.tryParse(valor.substring(0, 4)) ?? 0;
    if (ano <= 1900) return null;
    return valor.substring(0, 10);
  }

  static String _nomeUnidade(String? bruto) {
    final t = _texto(bruto);
    if (t == null) return 'Golden Square';
    return t.replaceAll(' Shopping', '').trim();
  }

  static String _nomeServico(String? servicoBruto, String? obs) {
    final s = (servicoBruto ?? '').toLowerCase();
    final temCombo = (obs ?? '').toLowerCase().contains('auriculoterapia');
    if (s.contains('quick') || s.contains('cadeira')) return 'Quick Massage';
    if (s.contains('reflex')) {
      return temCombo
          ? 'Reflexologia Podal + Auriculoterapia'
          : 'Reflexologia Podal';
    }
    if (s.contains('auricul') || s.contains('aurículo')) {
      return 'Auriculoterapia';
    }
    return 'Maca';
  }

  static String? _texto(String? valor) {
    if (valor == null) return null;
    var texto = valor.trim();
    if (texto.contains('Ã') || texto.contains('Â')) {
      try {
        texto = utf8.decode(latin1.encode(texto)).trim();
      } catch (_) {}
    }
    return texto.isEmpty ? null : texto;
  }
}
