import 'package:backend/config/database.dart';
import 'package:backend/services/fidelidade_service.dart';
import 'package:dotenv/dotenv.dart';

/// Tabelas próprias do Rokuzen Connect.
///
/// O banco da Rokuzen não tem onde guardar a escala que a terapeuta escolhe
/// para cada mês, a disponibilidade particular, o status de cada atendimento (iniciado, concluído...), a foto
/// de perfil nem quais pacientes a terapeuta cadastrou pelo app. Em vez de
/// alterar as tabelas originais, o app usa tabelas novas com o prefixo
/// `app_`.
///
/// São criadas automaticamente quando o servidor liga (CREATE TABLE IF NOT
/// EXISTS): rodar de novo não apaga nem duplica nada.
abstract final class Migracoes {
  static const _tabelas = [
    '''
    CREATE TABLE IF NOT EXISTS app_disponibilidade (
      id INT NOT NULL AUTO_INCREMENT,
      usr_ukey VARCHAR(20) NOT NULL,
      data DATE NOT NULL,
      inicio SMALLINT NOT NULL,
      fim SMALLINT NOT NULL,
      cliente_reservado VARCHAR(150) NULL,
      criado_em TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (id),
      KEY idx_app_disp_terapeuta_data (usr_ukey, data)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_status_atendimento (
      atd_ukey VARCHAR(20) NOT NULL,
      usr_ukey VARCHAR(20) NULL,
      status VARCHAR(20) NOT NULL,
      atualizado_em TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (atd_ukey)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_perfil (
      usr_ukey VARCHAR(20) NOT NULL,
      foto MEDIUMTEXT NULL,
      atualizado_em TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (usr_ukey)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_paciente_terapeuta (
      cli_ukey VARCHAR(20) NOT NULL,
      usr_ukey VARCHAR(20) NOT NULL,
      criado_em TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (cli_ukey, usr_ukey),
      KEY idx_app_pac_terapeuta (usr_ukey)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_escala (
      usr_ukey VARCHAR(20) NOT NULL,
      dias VARCHAR(20) NOT NULL,
      inicio SMALLINT NOT NULL,
      fim SMALLINT NOT NULL,
      PRIMARY KEY (usr_ukey)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_escala_mensal (
      usr_ukey VARCHAR(20) NOT NULL,
      ano SMALLINT NOT NULL,
      mes TINYINT NOT NULL,
      inicio SMALLINT NOT NULL,
      fim SMALLINT NOT NULL,
      dias_semana VARCHAR(20) NOT NULL,
      dias VARCHAR(100) NOT NULL,
      atualizado_em TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (usr_ukey, ano, mes)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_admin (
      usr_ukey VARCHAR(20) NOT NULL,
      PRIMARY KEY (usr_ukey)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_cliente_conta (
      cli_ukey VARCHAR(20) NOT NULL,
      login VARCHAR(60) NOT NULL,
      senha_hash VARCHAR(255) NOT NULL,
      foto MEDIUMTEXT NULL,
      criado_em TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
      atualizado_em TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
      PRIMARY KEY (cli_ukey),
      UNIQUE KEY uk_app_cliente_login (login)
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS app_fidelidade_movimento (
      id INT NOT NULL AUTO_INCREMENT,
      cli_ukey VARCHAR(20) NOT NULL,
      atd_ukey VARCHAR(20) NOT NULL,
      tipo VARCHAR(20) NOT NULL,
      selos SMALLINT NOT NULL,
      descricao VARCHAR(200) NOT NULL,
      criado_em TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (id),
      UNIQUE KEY uk_app_fid_atd_tipo (atd_ukey, tipo),
      KEY idx_app_fid_cliente (cli_ukey, criado_em)
    )
    ''',
  ];

  /// Usuário administrador usado nos testes e na apresentação.
  static const _admin = (
    id: 'ADMROKUZEN',
    login: 'admrokuzen',
    senha: 'adm123',
    nome: 'Administrador Rokuzen',
    email: 'admrokuzen@adm.com',
  );

  /// Cliente fictícia de demonstração (Mariana Costa — Clube Rokuzen).
  static const _clienteDemo = (
    id: 'DEMOCLI01',
    login: 'cliente.maua',
    senha: 'cliente123',
    nome: 'Mariana Costa',
    telefone: '(11) 98765-4321',
    email: 'mariana.costa@email.com',
    nascimento: '1992-05-14 00:00:00',
    foto: 'avatar:lotus',
  );

  /// Colunas acrescentadas depois que as tabelas já existiam no banco do
  /// grupo: (tabela, coluna, definição).
  static const _colunas = [
    (
      'app_status_atendimento',
      'iniciado_em',
      'DATETIME NULL',
    ),
  ];

  static Future<void> garantirTabelas() async {
    final connection = await Database.connect();
    try {
      for (final sql in _tabelas) {
        await connection.execute(sql);
      }
      for (final (tabela, coluna, definicao) in _colunas) {
        final existe = await connection.execute(
          '''
          SELECT 1 FROM information_schema.COLUMNS
          WHERE TABLE_SCHEMA = DATABASE()
            AND TABLE_NAME = :tabela
            AND COLUMN_NAME = :coluna
          ''',
          {'tabela': tabela, 'coluna': coluna},
        );
        if (existe.rows.isEmpty) {
          await connection.execute(
            'ALTER TABLE $tabela ADD COLUMN $coluna $definicao',
          );
        }
      }

      // Cria o administrador (uma vez só). Tipo 'A' para não aparecer
      // como terapeuta (tipo '3').
      final admin = await connection.execute(
        'SELECT usr_ukey FROM usr WHERE usr_001_c = :login LIMIT 1',
        {'login': _admin.login},
      );
      var adminId = admin.rows.isEmpty
          ? null
          : admin.rows.first.colByName('usr_ukey');
      if (adminId == null) {
        await connection.execute(
          '''
          INSERT INTO usr (usr_ukey, usr_001_c, usr_002_c, usr_003_c, usr_010_c, usr_019_c)
          VALUES (:id, :login, :nome, :senha, 'A', :email)
          ''',
          {
            'id': _admin.id,
            'login': _admin.login,
            'nome': _admin.nome,
            'senha': _admin.senha,
            'email': _admin.email,
          },
        );
        adminId = _admin.id;
      }
      await connection.execute(
        'INSERT IGNORE INTO app_admin (usr_ukey) VALUES (:id)',
        {'id': adminId},
      );

      // Provisiona a conta fictícia de demonstração do perfil Cliente
      // (Mariana Costa — login: cliente.maua) APENAS quando o ambiente de
      // demonstração estiver explicitamente habilitado (ALLOW_DEMO_SEED=true),
      // evitando criar registros fictícios no banco real sem autorização.
      final env = DotEnv(includePlatformEnvironment: true, quiet: true)..load();
      final permitirDemo =
          (env['ALLOW_DEMO_SEED'] ?? '').trim().toLowerCase() == 'true';
      if (permitirDemo) {
        await connection.execute(
          '''
          INSERT IGNORE INTO cli (cli_ukey, cli_004_c, cli_012_c, cli_001_c, cli_017_c)
          VALUES (:id, :nome, :tel, :email, :nasc)
          ''',
          {
            'id': _clienteDemo.id,
            'nome': _clienteDemo.nome,
            'tel': _clienteDemo.telefone,
            'email': _clienteDemo.email,
            'nasc': _clienteDemo.nascimento,
          },
        );

        final contaCliente = await connection.execute(
          'SELECT cli_ukey FROM app_cliente_conta WHERE cli_ukey = :id OR login = :login LIMIT 1',
          {'id': _clienteDemo.id, 'login': _clienteDemo.login},
        );
        if (contaCliente.rows.isEmpty) {
          final hash = FidelidadeService.gerarHashSenha(_clienteDemo.senha);
          await connection.execute(
            '''
            INSERT INTO app_cliente_conta (cli_ukey, login, senha_hash, foto)
            VALUES (:id, :login, :hash, :foto)
            ''',
            {
              'id': _clienteDemo.id,
              'login': _clienteDemo.login,
              'hash': hash,
              'foto': _clienteDemo.foto,
            },
          );
        }
      }
    } finally {
      await connection.close();
    }
  }
}
