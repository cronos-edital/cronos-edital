<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Política de privacidade | Cronos Edital</title>
<style>@verbatim
:root { color-scheme: light dark; }
body { font: 16px/1.6 system-ui, sans-serif; max-width: 44rem; margin: 0 auto; padding: 24px 16px; }
@endverbatim</style>
</head>
<body>
<nav><a href="/privacidade">Privacidade</a> · <a href="/termos">Termos de uso</a> · <a href="/excluir-conta">Excluir conta</a></nav>
<h1>Política de privacidade</h1>
<p>Atualizado em 30/11/2026.</p>
<h2>Dados no aparelho</h2>
<p>Editais, matérias, sessões de estudo, flashcards, questões e simulados ficam no seu aparelho. O aplicativo não os envia aos nossos servidores. Se você exportar um backup, o destino do arquivo é escolha sua.</p>
<h2>Dados que o servidor recebe</h2>
<ul>
<li><strong>Cadastro de interesse:</strong> nome, e-mail, WhatsApp e origem do formulário, para entrar em contato sobre o serviço.</li>
<li><strong>Conta de assinante:</strong> nome, e-mail, senha (guardada somente como hash) e plano.</li>
<li><strong>Licença:</strong> código aleatório do aparelho, licenças emitidas e validade. O aplicativo consulta o estado da licença no máximo uma vez por dia.</li>
<li><strong>Catálogo Premium:</strong> código do aparelho para controlar a cota e entregar notificações de editais.</li>
<li><strong>Registros técnicos:</strong> endereço IP e horário das requisições, para segurança e limite de tentativas.</li>
</ul>
@if (config('cronos.correction.enabled'))
<h2>Correção de discursivas por IA</h2>
<p>Quando você pede uma correção, o enunciado, os critérios e a sua resposta saem do aparelho, passam pelo nosso servidor e são enviados à Anthropic, fornecedora do modelo de IA, que os processa fora do Brasil. Não guardamos esses textos no servidor; contamos apenas quantas correções a licença usou no mês. Não escreva dados pessoais na resposta.</p>
@endif
@if (config('cronos.ranking_enabled'))
<h2>Ranking por concurso</h2>
<p>A participação é opcional, começa desligada e exige 18 anos. Saem do aparelho o apelido que você escolher, o identificador do concurso, os minutos estudados, os acertos e o total de questões da semana, ligados a um identificador aleatório próprio do ranking. Sua licença é conferida no envio e não é gravada junto desses dados. Guardamos 12 semanas, e o botão “Sair e apagar” remove tudo.</p>
@endif
<h2>Para que usamos</h2>
<p>Para executar o contrato de assinatura, proteger o serviço contra abuso e, com o seu consentimento no formulário, entrar em contato. Não vendemos dados e o aplicativo não exibe anúncios.</p>
<h2>Com quem compartilhamos</h2>
<p>Com os provedores de hospedagem e rede que executam o serviço e, nas compras pela loja, com o Google Play, que trata o pagamento. Não recebemos dados do seu cartão.</p>
<h2>Por quanto tempo</h2>
<p>Dados de conta e licença permanecem enquanto a conta existir. Cadastros de interesse permanecem até você pedir a exclusão. Sessões expiram automaticamente.</p>
<h2>Seus direitos</h2>
<p>A Lei Geral de Proteção de Dados (Lei 13.709/2018) garante acesso, correção, portabilidade, exclusão e revogação do consentimento. Veja <a href="/excluir-conta">como excluir a conta</a> ou escreva para o contato abaixo.</p>
@if ($contato !== '')
<p>Contato: <a href="mailto:{{ $contato }}">{{ $contato }}</a></p>
@endif
</body>
</html>
