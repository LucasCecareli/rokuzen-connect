import '../../core/app_config.dart';
import 'api_cliente.dart';

/// Criação de conta de cliente pela tela de login.
class CadastroClienteApiService {
  /// Cria a conta. Lança [ApiException] com a mensagem do servidor se não
  /// for possível (usuário em uso, e-mail já cadastrado...).
  Future<void> criarConta({
    required String nome,
    required String telefone,
    required String email,
    required String login,
    required String senha,
  }) async {
    if (AppConfig.modoDemonstracao) {
      throw const ApiException(
          'A criação de conta não está disponível no modo demonstração.');
    }
    await ApiCliente.post('/auth/cadastro-cliente', {
      'nome': nome.trim(),
      'telefone': telefone.trim(),
      'email': email.trim(),
      'login': login.trim(),
      'senha': senha,
    });
  }
}
