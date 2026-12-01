import 'package:backend/config/database.dart';
import 'package:backend/repositories/admin_repository.dart';

/// Escala de um mês decidida pelo próprio terapeuta (tabela
/// app_escala_mensal): o turno padrão da Rokuzen que ele escolheu e os dias
/// do mês em que vai trabalhar.
///
/// No domingo vale sempre o horário da Rokuzen, das 14h às 20h.
class EscalaMensal {
  const EscalaMensal({
    required this.ano,
    required this.mes,
    required this.inicio,
    required this.fim,
    required this.diasSemana,
    required this.dias,
  });

  final int ano;
  final int mes;

  /// Turno em minutos desde a meia-noite.
  final int inicio;
  final int fim;

  /// Dias da semana escolhidos (1 = segunda ... 7 = domingo). Servem para
  /// sugerir a escala do mês seguinte.
  final List<int> diasSemana;

  /// Dias do mês trabalhados (1 a 31).
  final List<int> dias;

  /// Turnos padrão da Rokuzen: manhã, tarde e noite.
  static const turnos = [(10 * 60, 16 * 60), (13 * 60, 19 * 60), (16 * 60, 22 * 60)];

  /// Horário de domingo.
  static const domingo = (14 * 60, 20 * 60);

  int get diasNoMes => DateTime(ano, mes + 1, 0).day;

  /// Turno do [dia] ou null se é folga.
  (int, int)? turnoDe(DateTime dia) {
    if (dia.year != ano || dia.month != mes || !dias.contains(dia.day)) {
      return null;
    }
    return dia.weekday == DateTime.sunday ? domingo : (inicio, fim);
  }

  Map<String, Object> paraJson() => {
        'ano': ano,
        'mes': mes,
        'inicio': inicio,
        'fim': fim,
        'diasSemana': diasSemana,
        'dias': dias,
      };

  static List<int> _numeros(Object? valor, int maximo) {
    final itens = valor is String
        ? valor.split(',').map((s) => int.tryParse(s.trim()))
        : valor is List
            ? valor.map((v) => v is int ? v : int.tryParse('$v'))
            : const <int?>[];
    final lista = {
      for (final n in itens)
        if (n != null && n >= 1 && n <= maximo) n,
    }.toList()
      ..sort();
    return lista;
  }

  static EscalaMensal? doBanco(dynamic row) {
    final ano = int.tryParse('${row.colByName('ano') ?? ''}');
    final mes = int.tryParse('${row.colByName('mes') ?? ''}');
    final inicio = int.tryParse('${row.colByName('inicio') ?? ''}');
    final fim = int.tryParse('${row.colByName('fim') ?? ''}');
    if (ano == null || mes == null || inicio == null || fim == null) {
      return null;
    }
    return EscalaMensal(
      ano: ano,
      mes: mes,
      inicio: inicio,
      fim: fim,
      diasSemana: _numeros(row.colByName('dias_semana'), 7),
      dias: _numeros(row.colByName('dias'), 31),
    );
  }

  /// Lê e valida o que o app enviou. O turno precisa ser um dos padrões da
  /// Rokuzen.
  static EscalaMensal? deJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final ano = json['ano'];
    final mes = json['mes'];
    final inicio = json['inicio'];
    final fim = json['fim'];
    if (ano is! int || mes is! int || inicio is! int || fim is! int) {
      return null;
    }
    if (ano < 2020 || ano > 2100 || mes < 1 || mes > 12) return null;
    // Turnos padrão da Rokuzen ou um turno especial definido pela
    // administração (ex.: 7h às 13h), em meia hora cheia, de 4 a 12 horas.
    final especialValido = inicio >= 0 &&
        fim <= 24 * 60 &&
        inicio % 30 == 0 &&
        fim % 30 == 0 &&
        fim - inicio >= 4 * 60 &&
        fim - inicio <= 12 * 60;
    if (!turnos.contains((inicio, fim)) && !especialValido) return null;
    final diasNoMes = DateTime(ano, mes + 1, 0).day;
    return EscalaMensal(
      ano: ano,
      mes: mes,
      inicio: inicio,
      fim: fim,
      diasSemana: _numeros(json['diasSemana'], 7),
      dias: _numeros(json['dias'], diasNoMes),
    );
  }
}

class EscalaMensalRepository {
  /// Escala do mês e uma sugestão para preencher o formulário (a do mês
  /// anterior ou a escala do cadastro feita pelo administrador).
  Future<Map<String, Object?>> buscar(String terapeutaId, int ano, int mes) async {
    final connection = await Database.connect();
    try {
      final definida = await _doMes(connection, terapeutaId, ano, mes);
      Map<String, Object?>? sugestao;
      if (definida == null) {
        final anterior = DateTime(ano, mes - 1, 1);
        final mesAnterior = await _doMes(
            connection, terapeutaId, anterior.year, anterior.month);
        if (mesAnterior != null) {
          sugestao = {
            'inicio': mesAnterior.inicio,
            'fim': mesAnterior.fim,
            'diasSemana': mesAnterior.diasSemana,
          };
        } else {
          final cadastro = await connection.execute(
            'SELECT dias, inicio, fim FROM app_escala WHERE usr_ukey = :id LIMIT 1',
            {'id': terapeutaId},
          );
          if (cadastro.rows.isNotEmpty) {
            final r = cadastro.rows.first;
            final e = EscalaTerapeuta.doBanco(
                r.colByName('dias'), r.colByName('inicio'), r.colByName('fim'));
            if (e != null && EscalaMensal.turnos.contains((e.inicio, e.fim))) {
              sugestao = {
                'inicio': e.inicio,
                'fim': e.fim,
                'diasSemana': e.dias,
              };
            }
          }
        }
      }
      return {'escala': definida?.paraJson(), 'sugestao': sugestao};
    } finally {
      await connection.close();
    }
  }

  /// Escalas mensais que cobrem o período [de] até [ate] (exclusivo).
  static Future<List<EscalaMensal>> doPeriodo(
    dynamic connection,
    String terapeutaId,
    DateTime de,
    DateTime ate,
  ) async {
    final result = await connection.execute(
      '''
      SELECT ano, mes, inicio, fim, dias_semana, dias
      FROM app_escala_mensal
      WHERE usr_ukey = :id
        AND (ano * 100 + mes) >= :de
        AND (ano * 100 + mes) <= :ate
      ''',
      {
        'id': terapeutaId,
        'de': de.year * 100 + de.month,
        'ate': ate.year * 100 + ate.month,
      },
    );
    return [
      for (final row in result.rows)
        if (EscalaMensal.doBanco(row) case final e?) e,
    ];
  }

  /// Escalas de todos os terapeutas num mês (usado na agenda do
  /// administrador).
  static Future<Map<String, EscalaMensal>> doMesTodos(
      dynamic connection, int ano, int mes) async {
    final result = await connection.execute(
      '''
      SELECT usr_ukey, ano, mes, inicio, fim, dias_semana, dias
      FROM app_escala_mensal
      WHERE ano = :ano AND mes = :mes
      ''',
      {'ano': ano, 'mes': mes},
    );
    final mapa = <String, EscalaMensal>{};
    for (final row in result.rows) {
      final id = (row.colByName('usr_ukey') as String?)?.trim();
      final e = EscalaMensal.doBanco(row);
      if (id != null && e != null) mapa[id] = e;
    }
    return mapa;
  }

  static Future<EscalaMensal?> _doMes(
      dynamic connection, String terapeutaId, int ano, int mes) async {
    final result = await connection.execute(
      '''
      SELECT ano, mes, inicio, fim, dias_semana, dias
      FROM app_escala_mensal
      WHERE usr_ukey = :id AND ano = :ano AND mes = :mes
      LIMIT 1
      ''',
      {'id': terapeutaId, 'ano': ano, 'mes': mes},
    );
    if (result.rows.isEmpty) return null;
    return EscalaMensal.doBanco(result.rows.first);
  }

  /// Grava a escala do mês. Recusa (AdminRecusa) se o mês já passou ou se
  /// algum atendimento marcado ficaria fora da nova escala.
  Future<EscalaMensal> salvar(
    String terapeutaId,
    EscalaMensal nova,
    DateTime hoje,
  ) async {
    final hojeData = DateTime(hoje.year, hoje.month, hoje.day);
    final mesAtual = hoje.year * 100 + hoje.month;
    final mesNovo = nova.ano * 100 + nova.mes;
    if (mesNovo < mesAtual) {
      throw const AdminRecusa(
          'Não é possível alterar a escala de um mês que já passou.');
    }
    final limite = DateTime(hoje.year, hoje.month + 3, 1);
    if (mesNovo > limite.year * 100 + limite.month) {
      throw const AdminRecusa(
          'A escala pode ser definida no máximo 3 meses à frente.',
          codigo: 400);
    }

    final connection = await Database.connect();
    try {
      // Dias que já passaram não mudam: mantém o que estava gravado.
      var escala = nova;
      if (mesNovo == mesAtual) {
        final antiga =
            await _doMes(connection, terapeutaId, nova.ano, nova.mes);
        final dias = <int>{
          for (final d in nova.dias)
            if (d >= hoje.day) d,
          for (final d in antiga?.dias ?? const <int>[])
            if (d < hoje.day) d,
        }.toList()
          ..sort();
        escala = EscalaMensal(
          ano: nova.ano,
          mes: nova.mes,
          inicio: nova.inicio,
          fim: nova.fim,
          diasSemana: nova.diasSemana,
          dias: dias,
        );
      }

      // Atendimentos marcados daqui para frente no mês precisam caber na
      // nova escala.
      final inicioMes = DateTime(escala.ano, escala.mes, 1);
      final desde = inicioMes.isAfter(hojeData) ? inicioMes : hojeData;
      final ate = DateTime(escala.ano, escala.mes + 1, 1);
      final atendimentos = await connection.execute(
        '''
        SELECT a.atd_002_c, a.atd_003_c, a.atd_001_c
        FROM atd a
        LEFT JOIN app_status_atendimento st ON st.atd_ukey = a.atd_ukey
        WHERE (
            a.usr_ukey = :id
            OR a.usr_ukey = (SELECT usr_001_c FROM usr WHERE usr_ukey = :id LIMIT 1)
          )
          AND a.atd_002_c >= :desde
          AND a.atd_002_c < :ate
          AND (st.status IS NULL OR st.status NOT IN ('cancelado', 'faltou'))
        ORDER BY a.atd_002_c
        ''',
        {'id': terapeutaId, 'desde': _sql(desde), 'ate': _sql(ate)},
      );
      for (final row in atendimentos.rows) {
        final ini = _data(row.colByName('atd_002_c'));
        if (ini == null) continue;
        var fim = _data(row.colByName('atd_003_c'));
        if (fim == null || !fim.isAfter(ini)) {
          final d = int.tryParse(row.colByName('atd_001_c') ?? '') ?? 60;
          fim = ini.add(Duration(minutes: d > 0 ? d : 60));
        }
        final turno = escala.turnoDe(ini);
        final iniMin = ini.hour * 60 + ini.minute;
        final fimMin = fim.day != ini.day ? 24 * 60 : fim.hour * 60 + fim.minute;
        if (turno == null || iniMin < turno.$1 || fimMin > turno.$2) {
          final dia = '${_dois(ini.day)}/${_dois(ini.month)}';
          final hora = '${_dois(ini.hour)}:${_dois(ini.minute)}';
          throw AdminRecusa(
            'Você tem um atendimento marcado em $dia às $hora que ficaria '
            'fora dessa escala. Peça à recepção para remarcá-lo antes de '
            'mudar esse dia ou turno.',
          );
        }
      }

      await connection.execute(
        '''
        INSERT INTO app_escala_mensal
          (usr_ukey, ano, mes, inicio, fim, dias_semana, dias)
        VALUES (:id, :ano, :mes, :inicio, :fim, :diasSemana, :dias)
        ON DUPLICATE KEY UPDATE
          inicio = VALUES(inicio),
          fim = VALUES(fim),
          dias_semana = VALUES(dias_semana),
          dias = VALUES(dias),
          atualizado_em = CURRENT_TIMESTAMP
        ''',
        {
          'id': terapeutaId,
          'ano': escala.ano,
          'mes': escala.mes,
          'inicio': escala.inicio,
          'fim': escala.fim,
          'diasSemana': escala.diasSemana.join(','),
          'dias': escala.dias.join(','),
        },
      );
      return escala;
    } finally {
      await connection.close();
    }
  }

  static String _dois(int n) => n.toString().padLeft(2, '0');

  static String _sql(DateTime d) =>
      '${d.year}-${_dois(d.month)}-${_dois(d.day)} '
      '${_dois(d.hour)}:${_dois(d.minute)}:${_dois(d.second)}';

  static DateTime? _data(Object? valor) {
    if (valor is! String || valor.length < 10) return null;
    return DateTime.tryParse(valor.replaceFirst(' ', 'T'));
  }
}
