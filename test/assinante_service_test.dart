import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/assinante_service.dart';

void main() {
  test('rejeita base que não é HTTPS', () {
    expect(
      () => assinanteServicePara(baseUrl: 'http://cronoseditais.vercel.app'),
      throwsArgumentError,
    );
  });

  test('rejeita base vazia ou com caminho', () {
    expect(() => assinanteServicePara(baseUrl: ''), throwsArgumentError);
    expect(
      () => assinanteServicePara(baseUrl: 'https://exemplo.app/painel'),
      throwsArgumentError,
    );
  });

  test('monta as rotas de login e licença sobre a base', () {
    final servico = assinanteServicePara(baseUrl: 'https://exemplo.app');
    expect(servico.rotaLogin, 'https://exemplo.app/api/login');
    expect(servico.rotaLicenca, 'https://exemplo.app/api/minha-licenca');
  });
}
