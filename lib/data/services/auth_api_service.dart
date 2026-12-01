
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/app_config.dart';

class AuthConexaoException implements Exception {
  const AuthConexaoException(this.mensagem);
  final String mensagem;

  @override
  String toString() => mensagem;
}

class AuthApiService {
  static String get baseUrl => AppConfig.apiBaseUrl;

  /// Acorda silenciosamente o backend hospedado (plano gratuito do Render
  /// pode hibernar após inatividade) enquanto o usuário digita login e senha.
  static Future<void> aquecerServidor() async {
    if (AppConfig.modoDemonstracao) return;
    try {
      await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 70));
    } catch (_) {
      // Silencioso: apenas um aquecimento oportunista.
    }
  }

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
          .timeout(const Duration(seconds: 70));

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

      if (response.statusCode == 502 ||
          response.statusCode == 503 ||
          response.statusCode == 504) {
        throw const AuthConexaoException(
          'O servidor está iniciando após um período de inatividade. Aguarde alguns segundos e toque em Entrar novamente.',
        );
      }

      throw AuthConexaoException(
        'O servidor respondeu com erro (${response.statusCode}). Tente novamente em instantes.',
      );
    } on TimeoutException {
      throw const AuthConexaoException(
        'O servidor demorou para responder porque está iniciando. Aguarde alguns segundos e tente novamente.',
      );
    } on AuthConexaoException {
      rethrow;
    } on FormatException {
      throw const AuthConexaoException(
        'O servidor está inicializando e ainda não retornou uma resposta válida. Tente novamente em alguns segundos.',
      );
    } catch (_) {
      throw const AuthConexaoException(
        'Sem conexão com o servidor. Verifique sua internet ou aguarde o servidor iniciar e tente novamente.',
      );
    }
  }
}
