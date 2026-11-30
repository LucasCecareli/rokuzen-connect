import 'dart:io';

import 'package:backend/config/database.dart';
import 'package:backend/config/migracoes.dart';
import 'package:backend/services/fidelidade_service.dart';
import 'package:dotenv/dotenv.dart';

/// Script reutilizável de preparação e restauração do cenário de apresentação
/// do Rokuzen Connect (contemplando os perfis Cliente, Terapeuta e Administrador).
///
/// Uso:
///   dart run bin/preparar_apresentacao.dart [opções]
///
/// Opções:
///   --data=AAAA-MM-DD     Data da apresentação (padrão: 2026-12-01)
///   --hora=HH:MM          Horário de referência da apresentação (padrão: 09:00)
///   --reset               Apenas remove os dados fictícios de demonstração ([DEMO_IMT_2026])
///   --dry-run             Exibe o plano de dados que seria aplicado sem tocar no banco
///   --confirmar-demo      Confirma a execução no banco de demonstração isolado (exige ALLOW_DEMO_SEED=true no .env)
Future<void> main(List<String> args) async {
  var dataStr = '2026-12-01';
  var horaStr = '09:00';
  var apenasReset = false;
  var dryRun = false;
  var confirmado = false;

  for (final arg in args) {
    if (arg.startsWith('--data=')) {
      dataStr = arg.substring('--data='.length).trim();
    } else if (arg.startsWith('--hora=')) {
      horaStr = arg.substring('--hora='.length).trim();
    } else if (arg == '--reset') {
      apenasReset = true;
    } else if (arg == '--dry-run') {
      dryRun = true;
    } else if (arg == '--confirmar-demo') {
      confirmado = true;
    } else if (arg == '--help' || arg == '-h') {
      _imprimirAjuda();
      return;
    }
  }

  final dataBase = DateTime.tryParse(dataStr);
  final partesHora = horaStr.split(':');
  final horaRef = partesHora.length == 2 ? int.tryParse(partesHora[0]) : null;
  final minRef = partesHora.length == 2 ? int.tryParse(partesHora[1]) : null;

  if (dataBase == null ||
      horaRef == null ||
      minRef == null ||
      horaRef < 0 ||
      horaRef > 23 ||
      minRef < 0 ||
      minRef > 59) {
    stderr.writeln(
      'Erro: Parâmetros inválidos. Use --data=AAAA-MM-DD e --hora=HH:MM (ex.: --data=2026-12-01 --hora=09:00).',
    );
    exitCode = 1;
    return;
  }

  final momentoApresentacao = DateTime(
    dataBase.year,
    dataBase.month,
    dataBase.day,
    horaRef,
    minRef,
  );

  final cenario = _construirCenario(momentoApresentacao);

  _imprimirResumoCenario(
    momentoApresentacao: momentoApresentacao,
    cenario: cenario,
    apenasReset: apenasReset,
    dryRun: dryRun,
  );

  if (dryRun) {
    stdout.writeln(
      '\n[DRY-RUN] Nenhuma conexão ou alteração foi realizada no banco de dados.',
    );
    return;
  }

  final env = DotEnv()..load();
  final allowDemoSeed =
      (env['ALLOW_DEMO_SEED'] ?? '').toLowerCase() == 'true' ||
          Platform.environment['ALLOW_DEMO_SEED']?.toLowerCase() == 'true';
  final dbHost = (env['DB_HOST'] ?? '').toLowerCase();
  final ehBancoNuvemReal = dbHost.contains('tidbcloud.com') && !allowDemoSeed;

  if (!confirmado || ehBancoNuvemReal || !allowDemoSeed) {
    stdout.writeln(
      '\n[BLOQUEIO DE SEGURANÇA — PROTEÇÃO DO BANCO REAL]',
    );
    stdout.writeln(
      'O script bloqueou a escrita para proteger o banco real ($dbHost).',
    );
    stdout.writeln(
      'Para executar apenas em um banco de demonstração isolado, defina ALLOW_DEMO_SEED=true no .env '
      'do ambiente de testes e passe a flag --confirmar-demo (ou use --dry-run para simular).',
    );
    return;
  }

  await Migracoes.garantirTabelas();
  final conn = await Database.connect();
  try {
    await _limparDadosDemo(conn);
    if (apenasReset) {
      stdout.writeln(
        '\n[OK] Dados fictícios de demonstração ([DEMO_IMT_2026]) removidos com sucesso.',
      );
      return;
    }

    await _aplicarCenario(conn, momentoApresentacao, cenario);
    stdout.writeln(
      '\n[OK] Cenário de apresentação preparado com sucesso para '
      '${_fmtDataHora(momentoApresentacao)}!',
    );
  } finally {
    await conn.close();
  }
  exit(0);
}

const String _marcadorDemo = '[DEMO_IMT_2026]';

class _PacienteDemo {
  const _PacienteDemo({
    required this.id,
    required this.nome,
    required this.telefone,
    required this.email,
    required this.nascimento,
  });

  final String id;
  final String nome;
  final String telefone;
  final String email;
  final String nascimento;
}

class _TerapeutaDemo {
  const _TerapeutaDemo({
    required this.id,
    required this.login,
    required this.nome,
    required this.apelido,
    required this.email,
    required this.unidadeId,
    required this.avatar,
    required this.inicioMin,
    required this.fimMin,
  });

  final String id;
  final String login;
  final String nome;
  final String apelido;
  final String email;
  final String unidadeId;
  final String avatar;
  final int inicioMin;
  final int fimMin;
}

class _SessaoDemo {
  const _SessaoDemo({
    required this.id,
    required this.terapeutaId,
    required this.pacienteId,
    required this.unidadeId,
    required this.palavraServico,
    required this.inicio,
    required this.duracaoMin,
    required this.valor,
    required this.status,
    this.comComboAuriculo = false,
    this.iniciadoEm,
    this.notaDemo = '',
  });

  final String id;
  final String terapeutaId;
  final String pacienteId;
  final String unidadeId;
  final String palavraServico;
  final DateTime inicio;
  final int duracaoMin;
  final double valor;
  final String status;
  final bool comComboAuriculo;
  final DateTime? iniciadoEm;
  final String notaDemo;

  DateTime get fim => inicio.add(Duration(minutes: duracaoMin));
}

class _DisponibilidadeDemo {
  const _DisponibilidadeDemo({
    required this.terapeutaId,
    required this.data,
    required this.inicioMin,
    required this.fimMin,
    this.clienteReservado,
  });

  final String terapeutaId;
  final DateTime data;
  final int inicioMin;
  final int fimMin;
  final String? clienteReservado;
}

class _CenarioApresentacao {
  const _CenarioApresentacao({
    required this.terapeutas,
    required this.pacientes,
    required this.sessoes,
    required this.disponibilidades,
  });

  final List<_TerapeutaDemo> terapeutas;
  final List<_PacienteDemo> pacientes;
  final List<_SessaoDemo> sessoes;
  final List<_DisponibilidadeDemo> disponibilidades;
}

_CenarioApresentacao _construirCenario(DateTime momento) {
  final diaApresentacao = DateTime(momento.year, momento.month, momento.day);
  final inicioSemana = diaApresentacao.subtract(
    Duration(days: diaApresentacao.weekday - 1),
  );

  // Horários do dia da apresentação (sem sobreposição e dentro da escala 08:00-18:00):
  // - 08:00 - 08:30 : Carlos Eduardo Silva (Quick Massage 30 min -> concluído)
  // - 09:00 - 09:50 (ou horaRef) : 8ª sessão da Mariana Costa EM ANDAMENTO (iniciada 15 min antes de momento ou às 08:45/09:00)
  // - 10:15 - 11:00 : Fernanda Oliveira (Maca 45 min -> confirmado)
  // - 11:30 - 12:30 : Roberto Almeida (Maca 60 min -> confirmado)
  // - 14:00 - 14:40 : Juliana Mendes (Reflexologia Podal 40 min -> confirmado)
  // - 15:30 - 16:30 : Lucas Ferreira (Maca 60 min -> confirmado)
  // - 17:00 - 17:30 : Patrícia Santos (Quick Massage 30 min -> cancelado)
  final inicioOitavaMariana = DateTime(
    diaApresentacao.year,
    diaApresentacao.month,
    diaApresentacao.day,
    momento.hour,
    momento.minute,
  );
  final iniciadoEmMariana =
      inicioOitavaMariana.subtract(const Duration(minutes: 15));

  const terapeutas = [
    _TerapeutaDemo(
      id: 'MAUATESTE',
      login: 'mauateste',
      nome: 'Terapeuta Teste Maua',
      apelido: 'Mauá',
      email: 'maua.teste@rokuzen.com.br',
      unidadeId: '1', // Golden Square
      avatar: 'avatar:leaf',
      inicioMin: 8 * 60,
      fimMin: 18 * 60,
    ),
    _TerapeutaDemo(
      id: 'DEMOCAMILA',
      login: 'camila.demo',
      nome: 'Camila Santos',
      apelido: 'Camila',
      email: 'camila.demo@rokuzen.com.br',
      unidadeId: '2', // Grand Plaza
      avatar: 'avatar:lotus',
      inicioMin: 9 * 60,
      fimMin: 18 * 60,
    ),
    _TerapeutaDemo(
      id: 'DEMOHENRIQUE',
      login: 'henrique.demo',
      nome: 'Henrique Lima',
      apelido: 'Henrique',
      email: 'henrique.demo@rokuzen.com.br',
      unidadeId: '3', // Mooca Plaza
      avatar: 'avatar:zen',
      inicioMin: 9 * 60,
      fimMin: 18 * 60,
    ),
  ];

  const pacientes = [
    _PacienteDemo(
      id: 'DEMOCLI01',
      nome: 'Mariana Costa',
      telefone: '(11) 98765-4321',
      email: 'mariana.costa@email.com',
      nascimento: '1992-05-14',
    ),
    _PacienteDemo(
      id: 'DEMOCLI02',
      nome: 'Carlos Eduardo Silva',
      telefone: '(11) 97654-3210',
      email: 'carlos.silva@email.com',
      nascimento: '1986-09-22',
    ),
    _PacienteDemo(
      id: 'DEMOCLI03',
      nome: 'Fernanda Oliveira',
      telefone: '(11) 96543-2109',
      email: 'fernanda.oli@email.com',
      nascimento: '1995-02-18',
    ),
    _PacienteDemo(
      id: 'DEMOCLI04',
      nome: 'Roberto Almeida',
      telefone: '(11) 95432-1098',
      email: 'roberto.almeida@email.com',
      nascimento: '1981-11-03',
    ),
    _PacienteDemo(
      id: 'DEMOCLI05',
      nome: 'Juliana Mendes',
      telefone: '(11) 94321-0987',
      email: 'juliana.mendes@email.com',
      nascimento: '1998-07-29',
    ),
    _PacienteDemo(
      id: 'DEMOCLI06',
      nome: 'Lucas Ferreira',
      telefone: '(11) 93210-9876',
      email: 'lucas.ferreira@email.com',
      nascimento: '1990-03-10',
    ),
    _PacienteDemo(
      id: 'DEMOCLI07',
      nome: 'Patrícia Santos',
      telefone: '(11) 92109-8765',
      email: 'patricia.santos@email.com',
      nascimento: '1988-12-05',
    ),
  ];

  DateTime dt(DateTime d, int h, int m) =>
      DateTime(d.year, d.month, d.day, h, m);

  final sessoes = <_SessaoDemo>[
    // =========================================================================
    // HISTÓRICO DE FIDELIDADE DA MARIANA COSTA (DEMOCLI01):
    // 7 sessões pagas concluídas + 8ª sessão EM ANDAMENTO às 09:00 de 01/12/2026
    // =========================================================================
    _SessaoDemo(
      id: 'DEMOATD_MC01',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI01',
      unidadeId: '1',
      palavraServico: 'quick',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 42)), 10, 0),
      duracaoMin: 30,
      valor: 88.0,
      status: 'concluido',
      notaDemo: 'Fidelidade 1/8 paga',
    ),
    _SessaoDemo(
      id: 'DEMOATD_MC02',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI01',
      unidadeId: '1',
      palavraServico: 'maca',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 35)), 11, 0),
      duracaoMin: 60,
      valor: 208.0,
      status: 'concluido',
      notaDemo: 'Fidelidade 2/8 paga',
    ),
    _SessaoDemo(
      id: 'DEMOATD_MC03',
      terapeutaId: 'DEMOCAMILA',
      pacienteId: 'DEMOCLI01',
      unidadeId: '2',
      palavraServico: 'reflex',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 28)), 15, 0),
      duracaoMin: 50,
      valor: 175.0,
      status: 'concluido',
      comComboAuriculo: true,
      notaDemo: 'Fidelidade 3/8 paga',
    ),
    _SessaoDemo(
      id: 'DEMOATD_MC04',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI01',
      unidadeId: '1',
      palavraServico: 'maca',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 21)), 14, 0),
      duracaoMin: 45,
      valor: 170.0,
      status: 'concluido',
      notaDemo: 'Fidelidade 4/8 paga',
    ),
    _SessaoDemo(
      id: 'DEMOATD_MC05',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI01',
      unidadeId: '1',
      palavraServico: 'quick',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 14)), 10, 30),
      duracaoMin: 30,
      valor: 88.0,
      status: 'concluido',
      notaDemo: 'Fidelidade 5/8 paga',
    ),
    _SessaoDemo(
      id: 'DEMOATD_MC06',
      terapeutaId: 'DEMOHENRIQUE',
      pacienteId: 'DEMOCLI01',
      unidadeId: '3',
      palavraServico: 'reflex',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 7)), 16, 0),
      duracaoMin: 40,
      valor: 125.0,
      status: 'concluido',
      notaDemo: 'Fidelidade 6/8 paga',
    ),
    // 7ª sessão paga concluída da Mariana Costa (3 dias antes da apresentação)
    _SessaoDemo(
      id: 'DEMOATD_MC07',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI01',
      unidadeId: '1',
      palavraServico: 'quick',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 3)), 11, 0),
      duracaoMin: 30,
      valor: 88.0,
      status: 'concluido',
      notaDemo: 'Fidelidade 7/8 paga',
    ),
    // 8ª sessão da Mariana Costa EM ANDAMENTO às 09:00 de 01/12/2026
    // (pronta para o Terapeuta finalizar ao vivo e liberar o 8º selo!)
    _SessaoDemo(
      id: 'DEMOATD_MC08',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI01',
      unidadeId: '1',
      palavraServico: 'reflex',
      inicio: inicioOitavaMariana,
      duracaoMin: 50,
      valor: 175.0,
      status: 'andamento',
      comComboAuriculo: true,
      iniciadoEm: iniciadoEmMariana,
      notaDemo: 'Fidelidade 8/8 em andamento às 09:00',
    ),

    // =========================================================================
    // HISTÓRICOS ANTERIORES DOS DEMAIS PACIENTES
    // =========================================================================
    _SessaoDemo(
      id: 'DEMOATD_H01',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI02',
      unidadeId: '1',
      palavraServico: 'maca',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 12)), 11, 0),
      duracaoMin: 45,
      valor: 170.0,
      status: 'concluido',
    ),
    _SessaoDemo(
      id: 'DEMOATD_H02',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI03',
      unidadeId: '1',
      palavraServico: 'reflex',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 10)), 14, 0),
      duracaoMin: 40,
      valor: 125.0,
      status: 'concluido',
    ),
    _SessaoDemo(
      id: 'DEMOATD_H03',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI04',
      unidadeId: '1',
      palavraServico: 'maca',
      inicio: dt(diaApresentacao.subtract(const Duration(days: 6)), 15, 0),
      duracaoMin: 60,
      valor: 208.0,
      status: 'concluido',
    ),

    // =========================================================================
    // AGENDA DO DIA DA APRESENTAÇÃO (01/12/2026) — SEM CONFLITOS DE HORÁRIO
    // =========================================================================
    _SessaoDemo(
      id: 'DEMOATD_D01',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI02',
      unidadeId: '1',
      palavraServico: 'quick',
      inicio: dt(diaApresentacao, 8, 0),
      duracaoMin: 30,
      valor: 88.0,
      status: 'concluido',
    ),
    _SessaoDemo(
      id: 'DEMOATD_D02',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI03',
      unidadeId: '1',
      palavraServico: 'maca',
      inicio: dt(diaApresentacao, 10, 15),
      duracaoMin: 45,
      valor: 170.0,
      status: 'confirmado',
    ),
    _SessaoDemo(
      id: 'DEMOATD_D03',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI04',
      unidadeId: '1',
      palavraServico: 'maca',
      inicio: dt(diaApresentacao, 11, 30),
      duracaoMin: 60,
      valor: 208.0,
      status: 'confirmado',
    ),
    _SessaoDemo(
      id: 'DEMOATD_D04',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI05',
      unidadeId: '1',
      palavraServico: 'reflex',
      inicio: dt(diaApresentacao, 14, 0),
      duracaoMin: 40,
      valor: 125.0,
      status: 'confirmado',
    ),
    _SessaoDemo(
      id: 'DEMOATD_D05',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI06',
      unidadeId: '1',
      palavraServico: 'maca',
      inicio: dt(diaApresentacao, 15, 30),
      duracaoMin: 60,
      valor: 208.0,
      status: 'confirmado',
    ),
    _SessaoDemo(
      id: 'DEMOATD_D06',
      terapeutaId: 'MAUATESTE',
      pacienteId: 'DEMOCLI07',
      unidadeId: '1',
      palavraServico: 'quick',
      inicio: dt(diaApresentacao, 17, 0),
      duracaoMin: 30,
      valor: 88.0,
      status: 'cancelado',
    ),
    // Sessões em outras unidades no dia da apresentação (visíveis no Painel Admin)
    _SessaoDemo(
      id: 'DEMOATD_ADM01',
      terapeutaId: 'DEMOCAMILA',
      pacienteId: 'DEMOCLI05',
      unidadeId: '2', // Grand Plaza
      palavraServico: 'reflex',
      inicio: dt(diaApresentacao, 11, 0),
      duracaoMin: 40,
      valor: 125.0,
      status: 'confirmado',
    ),
    _SessaoDemo(
      id: 'DEMOATD_ADM02',
      terapeutaId: 'DEMOHENRIQUE',
      pacienteId: 'DEMOCLI06',
      unidadeId: '3', // Mooca Plaza
      palavraServico: 'maca',
      inicio: dt(diaApresentacao, 15, 30),
      duracaoMin: 60,
      valor: 208.0,
      status: 'confirmado',
    ),

    // =========================================================================
    // DEMAIS DIAS DA SEMANA DA APRESENTAÇÃO (SEGUNDA A SÁBADO)
    // =========================================================================
    for (int offset = 0; offset < 6; offset++)
      if (inicioSemana.add(Duration(days: offset)) != diaApresentacao) ...[
        _SessaoDemo(
          id: 'DEMOATD_W${offset}_1',
          terapeutaId: 'MAUATESTE',
          pacienteId: 'DEMOCLI02',
          unidadeId: '1',
          palavraServico: 'quick',
          inicio: dt(inicioSemana.add(Duration(days: offset)), 10, 0),
          duracaoMin: 30,
          valor: 88.0,
          status:
              inicioSemana.add(Duration(days: offset)).isBefore(diaApresentacao)
                  ? 'concluido'
                  : 'confirmado',
        ),
        _SessaoDemo(
          id: 'DEMOATD_W${offset}_2',
          terapeutaId: 'MAUATESTE',
          pacienteId: 'DEMOCLI03',
          unidadeId: '1',
          palavraServico: 'maca',
          inicio: dt(inicioSemana.add(Duration(days: offset)), 14, 0),
          duracaoMin: 60,
          valor: 208.0,
          status:
              inicioSemana.add(Duration(days: offset)).isBefore(diaApresentacao)
                  ? 'faltou'
                  : 'confirmado',
        ),
      ],
  ];

  final disponibilidades = <_DisponibilidadeDemo>[
    _DisponibilidadeDemo(
      terapeutaId: 'MAUATESTE',
      data: diaApresentacao,
      inicioMin: 18 * 60 + 30,
      fimMin: 19 * 60 + 30,
      clienteReservado: 'Mariana Costa',
    ),
    _DisponibilidadeDemo(
      terapeutaId: 'MAUATESTE',
      data: diaApresentacao,
      inicioMin: 19 * 60 + 30,
      fimMin: 21 * 60,
    ),
    _DisponibilidadeDemo(
      terapeutaId: 'MAUATESTE',
      data: diaApresentacao.add(const Duration(days: 2)),
      inicioMin: 18 * 60 + 30,
      fimMin: 20 * 60 + 30,
    ),
    _DisponibilidadeDemo(
      terapeutaId: 'MAUATESTE',
      data: diaApresentacao.add(const Duration(days: 4)),
      inicioMin: 18 * 60 + 30,
      fimMin: 20 * 60,
      clienteReservado: 'Carlos Eduardo Silva',
    ),
  ];

  return _CenarioApresentacao(
    terapeutas: terapeutas,
    pacientes: pacientes,
    sessoes: sessoes,
    disponibilidades: disponibilidades,
  );
}

Future<void> _limparDadosDemo(ConexaoBanco conn) async {
  await conn.execute(
    "DELETE FROM app_fidelidade_movimento WHERE cli_ukey LIKE 'DEMOCLI%' OR atd_ukey LIKE 'DEMOATD_%'",
  );
  await conn.execute(
    "DELETE FROM app_cliente_conta WHERE cli_ukey LIKE 'DEMOCLI%'",
  );
  await conn.execute(
    "DELETE FROM app_status_atendimento WHERE atd_ukey LIKE 'DEMOATD_%'",
  );
  await conn.execute(
    "DELETE FROM atd WHERE atd_ukey LIKE 'DEMOATD_%' OR atd_022_c LIKE '%$_marcadorDemo%'",
  );
  await conn.execute(
    "DELETE FROM app_disponibilidade WHERE usr_ukey IN ('MAUATESTE', 'DEMOCAMILA', 'DEMOHENRIQUE')",
  );
  await conn.execute(
    "DELETE FROM app_paciente_terapeuta WHERE cli_ukey LIKE 'DEMOCLI%'",
  );
  await conn.execute(
    "DELETE FROM cli WHERE cli_ukey LIKE 'DEMOCLI%'",
  );
  await conn.execute(
    "DELETE FROM usrXund WHERE usr_ukey IN ('DEMOCAMILA', 'DEMOHENRIQUE')",
  );
  await conn.execute(
    "DELETE FROM app_escala WHERE usr_ukey IN ('DEMOCAMILA', 'DEMOHENRIQUE')",
  );
  await conn.execute(
    "DELETE FROM app_perfil WHERE usr_ukey IN ('DEMOCAMILA', 'DEMOHENRIQUE')",
  );
  await conn.execute(
    "DELETE FROM usr WHERE usr_ukey IN ('DEMOCAMILA', 'DEMOHENRIQUE')",
  );
}

Future<void> _aplicarCenario(
  ConexaoBanco conn,
  DateTime momentoApresentacao,
  _CenarioApresentacao cenario,
) async {
  final mapaTerapeutaIds = <String, String>{};
  for (final t in cenario.terapeutas) {
    final existe = await conn.execute(
      'SELECT usr_ukey FROM usr WHERE usr_ukey = :id OR usr_001_c = :login LIMIT 1',
      {'id': t.id, 'login': t.login},
    );
    final usrUkey = existe.rows.isNotEmpty
        ? (existe.rows.first.colByName('usr_ukey') ?? t.id)
        : t.id;
    mapaTerapeutaIds[t.id] = usrUkey;

    if (existe.rows.isEmpty) {
      await conn.execute(
        '''
        INSERT INTO usr
          (usr_ukey, usr_001_c, usr_002_c, usr_003_c, usr_010_c, usr_019_c, usr_038_c)
        VALUES
          (:id, :login, :nome, 'demo123', '3', :email, :apelido)
        ''',
        {
          'id': usrUkey,
          'login': t.login,
          'nome': t.nome,
          'email': t.email,
          'apelido': t.apelido,
        },
      );
    }

    final vinculo = await conn.execute(
      'SELECT 1 FROM usrXund WHERE usr_ukey = :id AND und_ukey = :und LIMIT 1',
      {'id': usrUkey, 'und': t.unidadeId},
    );
    if (vinculo.rows.isEmpty) {
      await conn.execute(
        'INSERT INTO usrXund (usr_ukey, und_ukey) VALUES (:id, :und)',
        {'id': usrUkey, 'und': t.unidadeId},
      );
    }

    await conn.execute(
      '''
      INSERT INTO app_escala (usr_ukey, dias, inicio, fim)
      VALUES (:id, '1,2,3,4,5,6', :ini, :fim)
      ON DUPLICATE KEY UPDATE
        dias = VALUES(dias),
        inicio = VALUES(inicio),
        fim = VALUES(fim)
      ''',
      {'id': usrUkey, 'ini': t.inicioMin, 'fim': t.fimMin},
    );

    await conn.execute(
      '''
      INSERT INTO app_perfil (usr_ukey, foto)
      VALUES (:id, :foto)
      ON DUPLICATE KEY UPDATE
        foto = VALUES(foto),
        atualizado_em = CURRENT_TIMESTAMP
      ''',
      {'id': usrUkey, 'foto': t.avatar},
    );
  }

  final idMauaReal = mapaTerapeutaIds['MAUATESTE'] ?? 'MAUATESTE';

  for (final p in cenario.pacientes) {
    await conn.execute(
      '''
      INSERT INTO cli (cli_ukey, cli_004_c, cli_012_c, cli_001_c, cli_017_c)
      VALUES (:id, :nome, :tel, :email, :nasc)
      ON DUPLICATE KEY UPDATE
        cli_004_c = VALUES(cli_004_c),
        cli_012_c = VALUES(cli_012_c),
        cli_001_c = VALUES(cli_001_c),
        cli_017_c = VALUES(cli_017_c)
      ''',
      {
        'id': p.id,
        'nome': p.nome,
        'tel': p.telefone,
        'email': p.email,
        'nasc': '${p.nascimento} 00:00:00',
      },
    );

    await conn.execute(
      '''
      INSERT IGNORE INTO app_paciente_terapeuta (cli_ukey, usr_ukey)
      VALUES (:cli, :usr)
      ''',
      {'cli': p.id, 'usr': idMauaReal},
    );
  }

  // Conta de login do Perfil Cliente para Mariana Costa (DEMOCLI01 — login: cliente.maua)
  final hashMariana = FidelidadeService.gerarHashSenha('cliente123');
  await conn.execute(
    '''
    INSERT INTO app_cliente_conta (cli_ukey, login, senha_hash, foto)
    VALUES ('DEMOCLI01', 'cliente.maua', :hash, 'avatar:lotus')
    ON DUPLICATE KEY UPDATE
      login = VALUES(login),
      senha_hash = VALUES(senha_hash),
      foto = VALUES(foto),
      atualizado_em = CURRENT_TIMESTAMP
    ''',
    {'hash': hashMariana},
  );

  for (final s in cenario.sessoes) {
    final usrReal = mapaTerapeutaIds[s.terapeutaId] ?? s.terapeutaId;
    final tprUkey = await _buscarTprDaUnidade(
      conn,
      unidadeId: s.unidadeId,
      palavra: s.palavraServico,
    );
    final obs = [
      if (s.comComboAuriculo) 'Auriculoterapia - Combo',
      if (s.notaDemo.isNotEmpty) s.notaDemo,
      _marcadorDemo,
    ].join(' | ');

    await conn.execute(
      '''
      INSERT INTO atd
        (atd_ukey, und_ukey, cli_ukey, tpr_ukey, usr_ukey,
         atd_001_c, atd_002_c, atd_003_c, atd_004_c, atd_022_c, atd_030_c)
      VALUES
        (:id, :und, :cli, :tpr, :usr,
         :dur, :ini, :fim, :val, :obs, 'N')
      ''',
      {
        'id': s.id,
        'und': s.unidadeId,
        'cli': s.pacienteId,
        'tpr': tprUkey,
        'usr': usrReal,
        'dur': s.duracaoMin,
        'ini': _fmtSql(s.inicio),
        'fim': _fmtSql(s.fim),
        'val': s.valor.toStringAsFixed(2),
        'obs': obs,
      },
    );

    await conn.execute(
      '''
      INSERT INTO app_status_atendimento
        (atd_ukey, usr_ukey, status, iniciado_em)
      VALUES
        (:id, :usr, :status, :iniciadoEm)
      ON DUPLICATE KEY UPDATE
        status = VALUES(status),
        iniciado_em = VALUES(iniciado_em),
        atualizado_em = CURRENT_TIMESTAMP
      ''',
      {
        'id': s.id,
        'usr': usrReal,
        'status': s.status,
        'iniciadoEm': s.iniciadoEm == null ? null : _fmtSql(s.iniciadoEm!),
      },
    );

    if (s.pacienteId == 'DEMOCLI01' && s.status == 'concluido') {
      await conn.execute(
        '''
        INSERT IGNORE INTO app_fidelidade_movimento
          (cli_ukey, atd_ukey, tipo, selos, descricao)
        VALUES
          ('DEMOCLI01', :atd, 'credito', 1, :desc)
        ''',
        {
          'atd': s.id,
          'desc': 'Selo conquistado · ${s.notaDemo}',
        },
      );
    }
  }

  for (final d in cenario.disponibilidades) {
    final usrReal = mapaTerapeutaIds[d.terapeutaId] ?? d.terapeutaId;
    await conn.execute(
      '''
      INSERT INTO app_disponibilidade
        (usr_ukey, data, inicio, fim, cliente_reservado)
      VALUES
        (:usr, :data, :ini, :fim, :cliente)
      ''',
      {
        'usr': usrReal,
        'data': _fmtData(d.data),
        'ini': d.inicioMin,
        'fim': d.fimMin,
        'cliente': d.clienteReservado,
      },
    );
  }
}

Future<String?> _buscarTprDaUnidade(
  ConexaoBanco conn, {
  required String unidadeId,
  required String palavra,
}) async {
  final res = await conn.execute(
    '''
    SELECT tpr_ukey, tpr_001_c
    FROM tpr
    WHERE und_ukey = :und
    ''',
    {'und': unidadeId},
  );
  for (final r in res.rows) {
    final nome = (r.colByName('tpr_001_c') ?? '').toLowerCase();
    if (nome.contains(palavra)) {
      return r.colByName('tpr_ukey');
    }
  }
  return res.rows.isNotEmpty ? res.rows.first.colByName('tpr_ukey') : null;
}

void _imprimirResumoCenario({
  required DateTime momentoApresentacao,
  required _CenarioApresentacao cenario,
  required bool apenasReset,
  required bool dryRun,
}) {
  stdout.writeln('==============================================================');
  stdout.writeln(' ROKUZEN CONNECT — PREPARAÇÃO DE DEMONSTRAÇÃO (3 PERFIS)');
  stdout.writeln('==============================================================');
  stdout.writeln(
      'Data/Hora de referência : ${_fmtDataHora(momentoApresentacao)} (Brasília)');
  stdout.writeln(
      'Modo de execução        : ${apenasReset ? "RESET" : (dryRun ? "DRY-RUN (Simulação)" : "PREPARAÇÃO")}');
  stdout.writeln(
      'Terapeutas configurados : ${cenario.terapeutas.length} (Golden Square, Grand Plaza, Mooca Plaza)');
  stdout.writeln('Pacientes fictícios     : ${cenario.pacientes.length}');
  stdout.writeln('Sessões geradas (total) : ${cenario.sessoes.length}');

  final sessoesMariana =
      cenario.sessoes.where((s) => s.pacienteId == 'DEMOCLI01').toList();
  final concluidasMariana =
      sessoesMariana.where((s) => s.status == 'concluido').length;
  final andamentoMariana =
      sessoesMariana.where((s) => s.status == 'andamento').length;

  stdout.writeln(
    'Perfil Cliente (Mariana): $concluidasMariana sessões pagas concluídas + '
    '$andamentoMariana oitava sessão EM ANDAMENTO às 09:00 (Fidelidade 7/8 -> 8/8)',
  );
  stdout.writeln(
    'Disponibilidades extras : ${cenario.disponibilidades.length} horários particulares',
  );
  stdout.writeln('==============================================================');
}

void _imprimirAjuda() {
  stdout.writeln('''
Uso: dart run bin/preparar_apresentacao.dart [opções]

Opções:
  --data=AAAA-MM-DD     Data da apresentação (padrão: 2026-12-01)
  --hora=HH:MM          Horário da apresentação (padrão: 09:00)
  --dry-run             Simula e exibe o resumo do cenário sem conectar ao banco
  --reset               Remove apenas os registros de demonstração ([DEMO_IMT_2026])
  --confirmar-demo      Autoriza a escrita no banco de demonstração isolado (exige ALLOW_DEMO_SEED=true no .env)
''');
}

String _dois(int n) => n.toString().padLeft(2, '0');

String _fmtData(DateTime d) => '${d.year}-${_dois(d.month)}-${_dois(d.day)}';

String _fmtDataHora(DateTime d) =>
    '${_dois(d.day)}/${_dois(d.month)}/${d.year} às ${_dois(d.hour)}:${_dois(d.minute)}';

String _fmtSql(DateTime d) =>
    '${_fmtData(d)} ${_dois(d.hour)}:${_dois(d.minute)}:00';
