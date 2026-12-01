import '../models/modelos.dart';
import 'api_cliente.dart';

/// Escala do mês escolhida pelo terapeuta (turno e dias), pelo backend.
class EscalaMensalApiService {
  String _caminho(String terapeutaId) =>
      '/terapeutas/${Uri.encodeComponent(terapeutaId)}/escala-mensal';

  /// Escala do mês (null se ainda não foi definida) e uma sugestão para
  /// preencher o formulário (a escala do mês anterior, se houver).
  Future<({EscalaMensal? definida, EscalaMensal? sugestao})> buscar(
    String terapeutaId,
    int ano,
    int mes,
  ) async {
    final dados = await ApiCliente.get(
      _caminho(terapeutaId),
      {'ano': '$ano', 'mes': '$mes'},
    );
    final definida = _escala(dados['escala'], ano, mes);
    EscalaMensal? sugestao;
    final s = dados['sugestao'];
    if (s is Map) {
      final turno = _turno(s['inicio'], s['fim']);
      final semana = _numeros(s['diasSemana'], 7);
      if (turno != null && semana.isNotEmpty) {
        sugestao = EscalaMensal(
          ano: ano,
          mes: mes,
          turno: turno,
          diasSemana: semana,
          dias: EscalaMensal.diasDaSemana(ano, mes, semana),
        );
      }
    }
    return (definida: definida, sugestao: sugestao);
  }

  Future<EscalaMensal> salvar(
    String terapeutaId,
    EscalaMensal escala,
    DateTime hoje,
  ) async {
    final dados = await ApiCliente.put(_caminho(terapeutaId), {
      'ano': escala.ano,
      'mes': escala.mes,
      'inicio': escala.turno.inicio,
      'fim': escala.turno.fim,
      'diasSemana': (escala.diasSemana.toList()..sort()),
      'dias': (escala.dias.toList()..sort()),
      'hoje': '${hoje.year}-${_dois(hoje.month)}-${_dois(hoje.day)}',
    });
    return _escala(dados['escala'], escala.ano, escala.mes) ?? escala;
  }

  static String _dois(int n) => n.toString().padLeft(2, '0');

  static EscalaMensal? _escala(Object? json, int ano, int mes) {
    if (json is! Map) return null;
    final turno = _turno(json['inicio'], json['fim']);
    if (turno == null) return null;
    final diasNoMes = DateTime(ano, mes + 1, 0).day;
    return EscalaMensal(
      ano: ano,
      mes: mes,
      turno: turno,
      diasSemana: _numeros(json['diasSemana'], 7),
      dias: _numeros(json['dias'], diasNoMes),
    );
  }

  static TurnoRokuzen? _turno(Object? inicio, Object? fim) =>
      inicio is int && fim is int && fim > inicio
          ? TurnoRokuzen.qualquer(inicio, fim)
          : null;

  static Set<int> _numeros(Object? lista, int maximo) => {
        if (lista is List)
          for (final n in lista)
            if (n is int && n >= 1 && n <= maximo) n,
      };
}
