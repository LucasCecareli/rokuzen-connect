import '../../core/formatadores.dart';

/// Status de um atendimento.
enum StatusAtendimento {
  confirmado,
  pendente,
  andamento,
  concluido,
  cancelado,
  faltou;

  String get rotulo => switch (this) {
        StatusAtendimento.confirmado => 'Confirmado',
        StatusAtendimento.pendente => 'Pendente',
        StatusAtendimento.andamento => 'Em andamento',
        StatusAtendimento.concluido => 'Concluído',
        StatusAtendimento.cancelado => 'Cancelado',
        StatusAtendimento.faltou => 'Faltou',
      };

  /// Cancelado ou falta: não conta nas sessões do dia.
  bool get inativo =>
      this == StatusAtendimento.cancelado || this == StatusAtendimento.faltou;

  /// Ainda vai acontecer (ou está acontecendo).
  bool get emAberto =>
      this == StatusAtendimento.confirmado ||
      this == StatusAtendimento.pendente ||
      this == StatusAtendimento.andamento;
}

/// Serviços oferecidos pela Rokuzen e as durações aceitas no agendamento.
enum Servico {
  quickMassage('Quick Massage', [15, 30]),
  // Na Maca o cliente não escolhe modalidade (Shiatsu, Anmá, Ventosa ou
  // Relaxante): o app mostra apenas "Maca".
  maca('Maca', [30, 45, 60, 90, 120]),
  // Pode receber o adicional de Auriculoterapia (10 min) em combo.
  reflexologiaPodal('Reflexologia Podal', [20, 30, 40, 60]),
  auriculoterapia('Auriculoterapia', [10]);

  const Servico(this.nome, this.duracoes);
  final String nome;
  final List<int> duracoes;
}

/// Unidades da Rokuzen.
abstract final class Unidades {
  static const goldenSquare = 'Golden Square';
  static const grandPlaza = 'Grand Plaza';
  static const moocaPlaza = 'Mooca Plaza';
  static const westPlaza = 'West Plaza';
}

class Terapeuta {
  const Terapeuta({
    required this.id,
    required this.nome,
    required this.unidade,
    required this.inicioTurno,
    required this.fimTurno,
    this.escala = const {},
    this.folgas = const {},
  });

  final String id;
  final String nome;
  final String unidade;

  /// Turno de segunda a sábado, em minutos desde a meia-noite
  /// (10h–16h, 13h–19h ou 16h–22h).
  final int inicioTurno;
  final int fimTurno;

  String get primeiroNome {
    final partes = nome.split(' ').where((s) => s.isNotEmpty).toList();
    if (partes.length > 1 && partes.first.toLowerCase() == 'terapeuta') {
      return partes[1];
    }
    return partes.isNotEmpty ? partes.first : 'Terapeuta';
  }

  /// Expediente de cada dia vindo da escala da Rokuzen (chave: o dia, sem
  /// horário). Dias fora da escala usam o turno padrão.
  final Map<DateTime, (int, int)> escala;

  /// Dias de folga escolhidos pelo terapeuta na escala do mês.
  final Set<DateTime> folgas;

  Terapeuta comEscala(
    Map<DateTime, (int, int)> escala, [
    Set<DateTime> folgas = const {},
  ]) =>
      Terapeuta(
        id: id,
        nome: nome,
        unidade: unidade,
        inicioTurno: inicioTurno,
        fimTurno: fimTurno,
        escala: escala,
        folgas: folgas,
      );

  /// false nos dias de folga da escala do mês.
  bool trabalhaEm(DateTime dia) =>
      !folgas.contains(DateTime(dia.year, dia.month, dia.day));

  /// Turno do dia: o da escala, se houver; senão o padrão (no domingo,
  /// das 14h às 20h).
  (int inicio, int fim) turnoDe(DateTime dia) {
    final daEscala = escala[DateTime(dia.year, dia.month, dia.day)];
    if (daEscala != null) return daEscala;
    return dia.weekday == DateTime.sunday
        ? (14 * 60, 20 * 60)
        : (inicioTurno, fimTurno);
  }

  /// "13:00 – 19:00" ou "Folga".
  String turnoTexto(DateTime dia) {
    if (!trabalhaEm(dia)) return 'Folga';
    final (ini, fim) = turnoDe(dia);
    return '${horaDeMinutos(ini)} – ${horaDeMinutos(fim)}';
  }

  /// Expediente da semana agrupando dias seguidos com o mesmo horário.
  /// Ex.: "Seg–sáb 09:00 – 18:00 · Dom 14:00 – 20:00".
  String resumoSemana(DateTime inicioSemana) {
    const nomes = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
    final grupos = <(int primeiro, int ultimo, String turno)>[];
    for (var i = 0; i < 7; i++) {
      final d = DateTime(
          inicioSemana.year, inicioSemana.month, inicioSemana.day + i);
      final t = turnoTexto(d);
      if (grupos.isNotEmpty && grupos.last.$3 == t) {
        grupos[grupos.length - 1] = (grupos.last.$1, i, t);
      } else {
        grupos.add((i, i, t));
      }
    }
    return grupos.map((g) {
      final dias = g.$1 == g.$2
          ? nomes[g.$1]
          : '${nomes[g.$1]}–${nomes[g.$2].toLowerCase()}';
      return '$dias ${g.$3}';
    }).join(' · ');
  }
}

/// Turno padrão da Rokuzen que o terapeuta pode escolher no mês.
class TurnoRokuzen {
  const TurnoRokuzen(this.nome, this.inicio, this.fim);
  final String nome;
  final int inicio;
  final int fim;

  /// Manhã, tarde e noite (segunda a sábado).
  static const todos = [
    TurnoRokuzen('Manhã', 10 * 60, 16 * 60),
    TurnoRokuzen('Tarde', 13 * 60, 19 * 60),
    TurnoRokuzen('Noite', 16 * 60, 22 * 60),
  ];

  /// Domingo tem horário próprio na Rokuzen.
  static const domingo = (14 * 60, 20 * 60);

  static TurnoRokuzen? de(int inicio, int fim) {
    for (final t in todos) {
      if (t.inicio == inicio && t.fim == fim) return t;
    }
    return null;
  }

  /// Turno padrão ou, se não for um deles, um turno especial definido pela
  /// administração (ex.: 7h às 13h).
  static TurnoRokuzen qualquer(int inicio, int fim) =>
      de(inicio, fim) ??
      TurnoRokuzen(
        inicio < 12 * 60
            ? 'Manhã'
            : inicio < 16 * 60
                ? 'Tarde'
                : 'Noite',
        inicio,
        fim,
      );

  /// Um dos três turnos padrão da Rokuzen.
  bool get padrao => de(inicio, fim) != null;

  int get horas => (fim - inicio) ~/ 60;
  String get faixa => '${horaDeMinutos(inicio)} – ${horaDeMinutos(fim)}';
}

/// Escala que o terapeuta escolhe para um mês: o turno e os dias em que vai
/// trabalhar. Os demais dias são folga.
class EscalaMensal {
  const EscalaMensal({
    required this.ano,
    required this.mes,
    required this.turno,
    required this.diasSemana,
    required this.dias,
  });

  final int ano;
  final int mes;
  final TurnoRokuzen turno;

  /// Dias da semana escolhidos (1 = segunda ... 7 = domingo).
  final Set<int> diasSemana;

  /// Dias do mês trabalhados (1 a 31).
  final Set<int> dias;

  int get diasNoMes => DateTime(ano, mes + 1, 0).day;

  /// Dias do mês que caem nos dias da semana escolhidos.
  static Set<int> diasDaSemana(int ano, int mes, Set<int> diasSemana) => {
        for (var d = 1; d <= DateTime(ano, mes + 1, 0).day; d++)
          if (diasSemana.contains(DateTime(ano, mes, d).weekday)) d,
      };

  bool trabalha(int dia) => dias.contains(dia);

  /// Turno do dia do mês ou null se é folga.
  (int, int)? turnoDoDia(int dia) {
    if (!dias.contains(dia)) return null;
    return DateTime(ano, mes, dia).weekday == DateTime.sunday
        ? TurnoRokuzen.domingo
        : (turno.inicio, turno.fim);
  }

  /// Total de horas no mês.
  int get horasNoMes {
    var minutos = 0;
    for (final d in dias) {
      final t = turnoDoDia(d);
      if (t != null) minutos += t.$2 - t.$1;
    }
    return minutos ~/ 60;
  }

  /// Dias que seguem o padrão da semana, mas o terapeuta marcou folga.
  List<int> get folgasExtras {
    final padrao = diasDaSemana(ano, mes, diasSemana);
    return [for (final d in padrao) if (!dias.contains(d)) d]..sort();
  }

  /// Dias fora do padrão da semana que o terapeuta incluiu.
  List<int> get diasExtras {
    final padrao = diasDaSemana(ano, mes, diasSemana);
    return [for (final d in dias) if (!padrao.contains(d)) d]..sort();
  }

  EscalaMensal copyWith({
    TurnoRokuzen? turno,
    Set<int>? diasSemana,
    Set<int>? dias,
  }) =>
      EscalaMensal(
        ano: ano,
        mes: mes,
        turno: turno ?? this.turno,
        diasSemana: diasSemana ?? this.diasSemana,
        dias: dias ?? this.dias,
      );
}

class Paciente {
  const Paciente({
    required this.id,
    required this.nome,
    required this.telefone,
    this.email,
    this.nascimento,
    this.novo = false,
  });

  final String id;
  final String nome;
  final String telefone;
  final String? email;
  final DateTime? nascimento;

  /// Cadastrado agora pelo app (mostra o selo "Novo" na lista).
  final bool novo;

  Paciente copyWith({
    String? nome,
    String? telefone,
    String? email,
    DateTime? nascimento,
  }) {
    return Paciente(
      id: id,
      nome: nome ?? this.nome,
      telefone: telefone ?? this.telefone,
      email: email ?? this.email,
      nascimento: nascimento ?? this.nascimento,
      novo: novo,
    );
  }
}

class Atendimento {
  const Atendimento({
    required this.id,
    required this.pacienteId,
    required this.pacienteNome,
    required this.inicio,
    required this.servico,
    required this.duracao,
    this.adicionalAuriculo = 0,
    required this.unidade,
    required this.sala,
    required this.status,
    this.iniciadoEm,
  });

  final String id;
  final String pacienteId;
  final String pacienteNome;
  final DateTime inicio;
  final Servico servico;

  /// Duração do serviço principal, em minutos.
  final int duracao;

  /// Minutos do adicional de Auriculoterapia (só na Reflexologia Podal).
  final int adicionalAuriculo;
  final String unidade;
  final String sala;
  final StatusAtendimento status;

  /// Hora real em que a terapeuta tocou em "Iniciar atendimento" (pode ser
  /// diferente do horário marcado). Usada na barra de progresso.
  final DateTime? iniciadoEm;

  bool get temAdicional => adicionalAuriculo > 0;
  int get duracaoTotal => duracao + adicionalAuriculo;
  DateTime get fim => inicio.add(Duration(minutes: duracaoTotal));

  /// "Maca · 60 min"
  String get servicoTexto => '${servico.nome} · $duracao min';

  /// "+ Auriculoterapia 10 min"
  String get adicionalTexto => '+ Auriculoterapia $adicionalAuriculo min';

  /// "Reflexologia Podal · 30 min + Auriculoterapia 10 min"
  String get servicoCompleto =>
      servicoTexto + (temAdicional ? ' + Auriculoterapia $adicionalAuriculo min' : '');

  /// "14:00 – 15:00 · 60 min"
  String get horarioTexto =>
      '${hora(inicio)} – ${hora(fim)} · $duracaoTotal min';

  /// "Mooca Plaza · Sala 3" (ou só a unidade, quando não há sala).
  String get localTexto => sala.isEmpty ? unidade : '$unidade · $sala';

  Atendimento comStatus(StatusAtendimento novo) => Atendimento(
        id: id,
        pacienteId: pacienteId,
        pacienteNome: pacienteNome,
        inicio: inicio,
        servico: servico,
        duracao: duracao,
        adicionalAuriculo: adicionalAuriculo,
        unidade: unidade,
        sala: sala,
        status: novo,
        iniciadoEm: iniciadoEm,
      );
}

/// Resumo usado na lista de pacientes.
class PacienteResumo {
  const PacienteResumo({
    required this.paciente,
    this.ultimaSessao,
    this.atendimentoHoje,
  });

  final Paciente paciente;
  final DateTime? ultimaSessao;

  /// Próximo atendimento do paciente hoje (para o selo "Hoje · 14:00").
  final Atendimento? atendimentoHoje;
}

/// Horário livre que o terapeuta oferece para atendimentos particulares.
class Disponibilidade {
  const Disponibilidade({
    required this.id,
    required this.data,
    required this.inicio,
    required this.fim,
    this.clienteReservado,
    this.nova = false,
  });

  final int id;

  /// Dia (sem horário).
  final DateTime data;

  /// Início e fim em minutos desde a meia-noite.
  final int inicio;
  final int fim;

  /// Nome do cliente, quando o horário já foi reservado.
  final String? clienteReservado;

  /// Acabou de ser adicionada (fundo destacado).
  final bool nova;

  bool get reservado => clienteReservado != null;
  int get duracao => fim - inicio;

  Disponibilidade copyWith({DateTime? data, int? inicio, int? fim, bool? nova}) {
    return Disponibilidade(
      id: id,
      data: data ?? this.data,
      inicio: inicio ?? this.inicio,
      fim: fim ?? this.fim,
      clienteReservado: clienteReservado,
      nova: nova ?? this.nova,
    );
  }
}
