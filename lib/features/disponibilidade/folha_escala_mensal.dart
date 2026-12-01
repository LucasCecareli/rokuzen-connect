import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_text.dart';
import '../../core/formatadores.dart';
import '../../data/models/modelos.dart';
import '../../data/repositorio.dart';
import '../../widgets/campos.dart';
import '../../widgets/componentes.dart';
import '../../widgets/folhas.dart';

const _nomesCurtos = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

/// "Segunda a sexta", "Segunda a sábado", "Todos os dias" ou "Seg, Qua e Sex".
String resumoDiasSemana(Set<int> dias) {
  final l = dias.toList()..sort();
  if (l.isEmpty) return 'Dias escolhidos um a um';
  if (l.length == 7) return 'Todos os dias';
  if (l.length == 5 && l.first == 1 && l.last == 5) return 'Segunda a sexta';
  if (l.length == 6 && l.first == 1 && l.last == 6) return 'Segunda a sábado';
  return listaComE([for (final d in l) _nomesCurtos[d - 1]]);
}

/// "5", "5 e 12", "5, 12 e 19".
String listaComE(List<String> itens) {
  if (itens.length <= 1) return itens.join();
  return '${itens.sublist(0, itens.length - 1).join(', ')} e ${itens.last}';
}

/// Abre a folha para o terapeuta escolher o turno e os dias de trabalho do
/// mês. Grava no banco e devolve a escala salva (null se fechou sem salvar).
Future<EscalaMensal?> abrirFolhaEscalaMensal(
  BuildContext context, {
  required EscalaMensal inicial,
  required DateTime hoje,
  required bool primeiraVez,
  bool jaDefinida = false,
}) {
  return abrirFolha<EscalaMensal>(
    context,
    builder: (_) => _FolhaEscalaMensal(
      inicial: inicial,
      hoje: soData(hoje),
      primeiraVez: primeiraVez,
      jaDefinida: jaDefinida,
    ),
  );
}

class _FolhaEscalaMensal extends StatefulWidget {
  const _FolhaEscalaMensal({
    required this.inicial,
    required this.hoje,
    required this.primeiraVez,
    required this.jaDefinida,
  });

  final EscalaMensal inicial;
  final DateTime hoje;
  final bool primeiraVez;

  /// A escala do mês já estava gravada (os dias que passaram ficam como
  /// estavam). Se é só uma sugestão, os dias passados seguem o padrão.
  final bool jaDefinida;

  @override
  State<_FolhaEscalaMensal> createState() => _FolhaEscalaMensalState();
}

class _FolhaEscalaMensalState extends State<_FolhaEscalaMensal> {
  late EscalaMensal _escala = widget.inicial;
  bool _salvando = false;
  String? _erro;

  /// Turnos padrão e, se a escala tiver um turno especial (definido pela
  /// administração), ele também.
  late final List<TurnoRokuzen> _turnos = [
    if (!widget.inicial.turno.padrao) widget.inicial.turno,
    ...TurnoRokuzen.todos,
  ];

  /// Tocar no calendário marca/desmarca a semana inteira.
  bool _porSemana = false;

  String get _nomeMes => meses[_escala.mes - 1];

  /// Dia do mês que já passou (não pode mudar).
  bool _passou(int dia) =>
      DateTime(_escala.ano, _escala.mes, dia).isBefore(widget.hoje);

  void _escolherTurno(TurnoRokuzen t) =>
      setState(() => _escala = _escala.copyWith(turno: t));

  /// Muda os dias da semana e refaz os dias do mês a partir deles (os dias
  /// que já passaram ficam como estavam).
  void _definirSemana(Set<int> semana) {
    final padrao = EscalaMensal.diasDaSemana(_escala.ano, _escala.mes, semana);
    final dias = <int>{
      for (final d in padrao)
        if (!_passou(d) || !widget.jaDefinida) d,
      if (widget.jaDefinida)
        for (final d in widget.inicial.dias)
          if (_passou(d)) d,
    };
    setState(() {
      _escala = _escala.copyWith(diasSemana: semana, dias: dias);
      _erro = null;
    });
  }

  void _alternarDiaSemana(int d) {
    final s = Set.of(_escala.diasSemana);
    if (!s.remove(d)) s.add(d);
    _definirSemana(s);
  }

  /// Toque num dia do calendário: troca só o dia ou a semana inteira
  /// (domingo a sábado), conforme o modo escolhido.
  void _alternarDia(int dia) {
    if (_passou(dia)) return;
    final alvo = <int>[dia];
    if (_porSemana) {
      final data = DateTime(_escala.ano, _escala.mes, dia);
      final domingo = dia - data.weekday % 7;
      alvo
        ..clear()
        ..addAll([
          for (var d = domingo; d < domingo + 7; d++)
            if (d >= 1 && d <= _escala.diasNoMes && !_passou(d)) d,
        ]);
    }
    final dias = Set.of(_escala.dias);
    // Se todos já são de trabalho, vira folga; senão, todos viram trabalho.
    if (alvo.every(dias.contains)) {
      dias.removeAll(alvo);
    } else {
      dias.addAll(alvo);
    }
    setState(() {
      _escala = _escala.copyWith(dias: dias);
      _erro = null;
    });
  }

  /// Desmarca todos os dias que ainda não passaram, para marcar à mão.
  void _limparDias() {
    setState(() {
      _escala = _escala.copyWith(
        diasSemana: <int>{},
        dias: {
          for (final d in _escala.dias)
            if (_passou(d)) d,
        },
      );
      _erro = null;
    });
  }

  Future<void> _salvar() async {
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      final salva = await repositorio.salvarEscalaMensal(_escala);
      if (mounted) Navigator.of(context).pop(salva);
    } catch (e) {
      if (mounted) {
        setState(() {
          _salvando = false;
          _erro = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _escala;
    final semana = e.diasSemana;
    final temDomingo = e.dias
        .any((d) => DateTime(e.ano, e.mes, d).weekday == DateTime.sunday);

    return FolhaFormulario(
      titulo: 'Escala de $_nomeMes',
      subtitulo: widget.primeiraVez
          ? 'Novo mês! Escolha seu turno e os dias em que vai trabalhar '
              'em $_nomeMes.'
          : 'Altere seu turno e os dias de trabalho de $_nomeMes.',
      aoFechar: _salvando ? null : () => Navigator.of(context).pop(),
      children: [
        const RotuloCampo('Carga horária'),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < _turnos.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _OpcaoTurno(
                  turno: _turnos[i],
                  selecionado: e.turno.inicio == _turnos[i].inicio &&
                      e.turno.fim == _turnos[i].fim,
                  aoTocar: () => _escolherTurno(_turnos[i]),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Turnos padrão da Rokuzen. Aos domingos o horário é sempre das '
          '${horaDeMinutos(TurnoRokuzen.domingo.$1)} às '
          '${horaDeMinutos(TurnoRokuzen.domingo.$2)}.',
          style: AppText.s(12, altura: 16, cor: AppColors.textoSuave),
        ),
        const SizedBox(height: 24),
        const RotuloCampo('Dias da semana'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Atalho(
              rotulo: 'Seg a sex',
              selecionado: _igual(semana, {1, 2, 3, 4, 5}),
              aoTocar: () => _definirSemana({1, 2, 3, 4, 5}),
            ),
            _Atalho(
              rotulo: 'Seg a sáb',
              selecionado: _igual(semana, {1, 2, 3, 4, 5, 6}),
              aoTocar: () => _definirSemana({1, 2, 3, 4, 5, 6}),
            ),
            _Atalho(
              rotulo: 'Todos os dias',
              selecionado: semana.length == 7,
              aoTocar: () => _definirSemana({1, 2, 3, 4, 5, 6, 7}),
            ),
            _Atalho(
              rotulo: 'Limpar tudo',
              selecionado: false,
              aoTocar: _limparDias,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var d = 1; d <= 7; d++) ...[
              if (d > 1) const SizedBox(width: 6),
              Expanded(
                child: _DiaSemana(
                  rotulo: _nomesCurtos[d - 1],
                  selecionado: semana.contains(d),
                  aoTocar: () => _alternarDiaSemana(d),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 24),
        const RotuloCampo('Dias do mês'),
        const SizedBox(height: 4),
        Text(
          'Marque e desmarque à vontade: toque num dia para trabalhar ou '
          'folgar. Use "Semana inteira" para folgar (ou trabalhar) a semana '
          'toda de uma vez.',
          style: AppText.s(12, altura: 16, cor: AppColors.textoSuave),
        ),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: false,
              label: Text('Um dia'),
              icon: Icon(Icons.touch_app_outlined),
            ),
            ButtonSegment(
              value: true,
              label: Text('Semana inteira'),
              icon: Icon(Icons.view_week_outlined),
            ),
          ],
          selected: {_porSemana},
          onSelectionChanged: (s) => setState(() => _porSemana = s.first),
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: AppColors.primariaSuave,
            selectedForegroundColor: AppColors.primariaEscura,
            side: const BorderSide(color: AppColors.borda),
          ),
        ),
        const SizedBox(height: 8),
        CalendarioEscala(
          escala: e,
          hoje: widget.hoje,
          aoTocar: _alternarDia,
        ),
        const SizedBox(height: 12),
        _ResumoEscala(escala: e, temDomingo: temDomingo),
        if (_erro != null) ...[
          const SizedBox(height: 12),
          ErroCampo(_erro!),
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: BotaoSecundario(
                rotulo: widget.primeiraVez ? 'Depois' : 'Cancelar',
                aoPressionar:
                    _salvando ? null : () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: BotaoPrimario(
                rotulo: 'Salvar escala',
                icone: Icons.check_rounded,
                carregando: _salvando,
                aoPressionar: _salvar,
              ),
            ),
          ],
        ),
      ],
    );
  }

  static bool _igual(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);
}

class _OpcaoTurno extends StatelessWidget {
  const _OpcaoTurno({
    required this.turno,
    required this.selecionado,
    required this.aoTocar,
  });

  final TurnoRokuzen turno;
  final bool selecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selecionado,
      label: 'Turno da ${turno.nome.toLowerCase()}, ${turno.faixa}',
      excludeSemantics: true,
      child: Material(
        color: selecionado ? AppColors.primariaSuave : AppColors.superficie,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selecionado ? AppColors.primariaForte : AppColors.borda,
            width: selecionado ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(turno.nome,
                          style: AppText.s(15,
                              peso: FontWeight.w700, altura: 20)),
                    ),
                    Icon(
                      selecionado
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 20,
                      color: selecionado
                          ? AppColors.primariaForte
                          : AppColors.contorno,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(turno.faixa,
                    style: AppText.s(13,
                        peso: FontWeight.w600,
                        altura: 18,
                        cor: AppColors.textoSecundario)),
                Text('${turno.horas}h por dia',
                    style: AppText.s(12,
                        altura: 16, cor: AppColors.textoSuave)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Atalho extends StatelessWidget {
  const _Atalho({
    required this.rotulo,
    required this.selecionado,
    required this.aoTocar,
  });

  final String rotulo;
  final bool selecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(rotulo),
      selected: selecionado,
      onSelected: (_) => aoTocar(),
      showCheckmark: false,
      labelStyle: AppText.s(13,
          peso: FontWeight.w600,
          altura: 18,
          cor: selecionado ? AppColors.primariaEscura : AppColors.texto),
      backgroundColor: AppColors.superficie,
      selectedColor: AppColors.primariaSuave,
      side: BorderSide(
        color: selecionado ? AppColors.primariaForte : AppColors.borda,
      ),
      shape: const StadiumBorder(),
    );
  }
}

class _DiaSemana extends StatelessWidget {
  const _DiaSemana({
    required this.rotulo,
    required this.selecionado,
    required this.aoTocar,
  });

  final String rotulo;
  final bool selecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selecionado,
      label: rotulo,
      excludeSemantics: true,
      child: Material(
        color: selecionado ? AppColors.primaria : AppColors.superficie,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selecionado ? AppColors.primaria : AppColors.borda,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: aoTocar,
          child: SizedBox(
            height: 44,
            child: Center(
              child: Text(
                rotulo,
                style: AppText.s(13,
                    peso: FontWeight.w700,
                    altura: 18,
                    cor: selecionado
                        ? AppColors.sobrePrimaria
                        : AppColors.textoSecundario),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResumoEscala extends StatelessWidget {
  const _ResumoEscala({required this.escala, required this.temDomingo});
  final EscalaMensal escala;
  final bool temDomingo;

  @override
  Widget build(BuildContext context) {
    final e = escala;
    final folgas = e.folgasExtras;
    final extras = e.diasExtras;
    final linhas = <String>[
      '${e.dias.length} dia${e.dias.length == 1 ? '' : 's'} de trabalho · '
          '${e.horasNoMes}h no mês',
      if (folgas.isNotEmpty)
        (folgas.length == 1 ? 'Folga no dia ' : 'Folgas nos dias ') +
                listaComE([for (final d in folgas) '$d']),
      if (extras.isNotEmpty)
        (e.diasSemana.isEmpty
                ? 'Dias de trabalho: '
                : 'Dia${extras.length == 1 ? '' : 's'} '
                    'extra${extras.length == 1 ? '' : 's'}: ') +
            listaComE([for (final d in extras) '$d']),
      if (temDomingo)
        'Domingos: ${horaDeMinutos(TurnoRokuzen.domingo.$1)} – '
            '${horaDeMinutos(TurnoRokuzen.domingo.$2)}',
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primariaSuave,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < linhas.length; i++) ...[
            if (i > 0) const SizedBox(height: 4),
            LinhaInfo(
              icone: i == 0
                  ? Icons.event_available_outlined
                  : Icons.info_outline_rounded,
              texto: linhas[i],
              destaque: i == 0,
            ),
          ],
        ],
      ),
    );
  }
}

/// Calendário do mês com os dias de trabalho (verde) e de folga. Com
/// [aoTocar], cada dia futuro pode ser tocado para trocar.
class CalendarioEscala extends StatelessWidget {
  const CalendarioEscala({
    super.key,
    required this.escala,
    required this.hoje,
    this.aoTocar,
  });

  final EscalaMensal escala;
  final DateTime hoje;
  final ValueChanged<int>? aoTocar;

  @override
  Widget build(BuildContext context) {
    final e = escala;
    final primeiro = DateTime(e.ano, e.mes, 1);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borda),
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (final l in iniciaisSemanaDomingo)
                Expanded(
                  child: SizedBox(
                    height: 32,
                    child: Center(
                      child: Text(l,
                          style: AppText.s(12,
                              peso: FontWeight.w700,
                              altura: 16,
                              cor: AppColors.textoSuave)),
                    ),
                  ),
                ),
            ],
          ),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 46,
            ),
            children: [
              for (var i = 0; i < primeiro.weekday % 7; i++) const SizedBox(),
              for (var d = 1; d <= e.diasNoMes; d++) _celula(d),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _legenda(AppColors.primaria, 'Trabalho'),
              const SizedBox(width: 16),
              _legenda(AppColors.borda, 'Folga'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legenda(Color cor, String texto) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(texto,
              style: AppText.s(12, altura: 16, cor: AppColors.textoSuave)),
        ],
      );

  Widget _celula(int dia) {
    final data = DateTime(escala.ano, escala.mes, dia);
    final trabalha = escala.trabalha(dia);
    final passou = data.isBefore(hoje);
    final ehHoje = mesmoDia(data, hoje);
    final toque = aoTocar;
    return Semantics(
      button: toque != null && !passou,
      label: '${dataPorExtenso(data)}: ${trabalha ? 'trabalho' : 'folga'}',
      excludeSemantics: true,
      child: Opacity(
        opacity: passou ? 0.45 : 1,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: toque == null || passou ? null : () => toque(dia),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: trabalha ? AppColors.primaria : Colors.transparent,
                shape: BoxShape.circle,
                border: ehHoje
                    ? Border.all(color: AppColors.primariaForte, width: 2)
                    : trabalha
                        ? null
                        : Border.all(color: AppColors.borda),
              ),
              alignment: Alignment.center,
              child: Text(
                '$dia',
                style: AppText.s(14,
                    altura: 20,
                    peso: trabalha || ehHoje
                        ? FontWeight.w700
                        : FontWeight.w500,
                    cor: trabalha
                        ? AppColors.sobrePrimaria
                        : AppColors.textoSuave),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
