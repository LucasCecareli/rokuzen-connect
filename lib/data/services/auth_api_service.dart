
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/app_config.dart';

class AuthApiService {
  static String get baseUrl => AppConfig.apiBaseUrl;

  Future<Map<String, dynamic>> autenticar({
    required String login,
    required String senha,
  }) async {
    if (AppConfig.modoDemonstracao) {
      final l = login.trim().toLowerCase();
      if (l == 'admrokuzen') {
        if (senha != 'adm123' && senha != 'rokuzen123') {
          return {
            'success': false,
            'message': 'Login ou senha incorretos.',
          };
        }
        return {
          'success': true,
          'usuario': {
            'id': 'ADMROKUZEN',
            'login': 'admrokuzen',
            'nome': 'Administrador Rokuzen',
            'perfil': 'admin',
          },
        };
      }
      if (l == 'cliente.maua' ||
          l == 'mariana.costa' ||
          l == 'mariana' ||
          l == 'mariana.costa@email.com' ||
          l == 'cliente') {
        if (senha != 'cliente123') {
          return {
            'success': false,
            'message': 'Login ou senha incorretos.',
          };
        }
        return {
          'success': true,
          'usuario': {
            'id': 'DEMOCLI01',
            'login': 'cliente.maua',
            'nome': 'Mariana Costa',
            'telefone': '(11) 98765-4321',
            'email': 'mariana.costa@email.com',
            'nascimento': '1992-05-14',
            'foto': 'avatar:lotus',
            'perfil': 'cliente',
            'token': 'demo_token_mariana_costa',
          },
        };
      }
      if (l == 'mauateste') {
        if (senha != 'teste123' && senha != 'demo123') {
          return {
            'success': false,
            'message': 'Login ou senha incorretos.',
          };
        }
        return {
          'success': true,
          'usuario': {
            'id': 'MAUATESTE',
            'login': 'mauateste',
            'nome': 'Terapeuta Teste Maua',
            'tipo': '3',
            'unidadeId': '1',
            'unidade': 'Golden Square',
            'inicioTurno': 8 * 60,
            'fimTurno': 18 * 60,
          },
        };
      }
      return {
        'success': false,
        'message': 'Login ou senha incorretos.',
      };
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/login'),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'login': login.trim(),
              'senha': senha,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final dados = jsonDecode(response.body);

      if (dados is! Map<String, dynamic>) {
        throw const FormatException('Resposta inválida da API.');
      }

      if (response.statusCode == 200 && dados['success'] == true) {
        return dados;
      }

      if (response.statusCode == 400 || response.statusCode == 401) {
        return {
          'success': false,
          'message': 'Login ou senha incorretos.',
        };
      }

      throw Exception('Falha na autenticação. Código: ${response.statusCode}');
    } catch (erro) {
      if (erro is FormatException) {
        throw Exception('A API retornou uma resposta inválida.');
      }

      rethrow;
    }
  }
}
