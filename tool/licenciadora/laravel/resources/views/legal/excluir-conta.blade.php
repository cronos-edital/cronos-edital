<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Excluir conta e dados | Cronos Edital</title>
<style>@verbatim
:root { color-scheme: light dark; }
body { font: 16px/1.6 system-ui, sans-serif; max-width: 44rem; margin: 0 auto; padding: 24px 16px; }
@endverbatim</style>
</head>
<body>
<nav><a href="/privacidade">Privacidade</a> · <a href="/termos">Termos de uso</a> · <a href="/excluir-conta">Excluir conta</a></nav>
<h1>Excluir conta e dados</h1>
<p>Atualizado em 30/11/2026.</p>
<h2>Pelo painel</h2>
<p>Entre no painel do assinante, abra <strong>Minha licença</strong>, vá até <strong>Excluir minha conta</strong> e confirme com a senha. A exclusão é imediata e não pode ser desfeita: apaga conta, sessões, dispositivo, licenças, notificações e cadastros de interesse com o mesmo e-mail.</p>
<h2>Por e-mail</h2>
<p>Sem conta, ou sem acesso a ela, envie o pedido para o contato abaixo a partir do e-mail cadastrado.</p>
<h2>Dados no aparelho</h2>
<p>Desinstalar o aplicativo ou apagar os dados dele no Android remove o que está no aparelho.</p>
@if ($contato !== '')
<p>Contato: <a href="mailto:{{ $contato }}">{{ $contato }}</a></p>
@endif
</body>
</html>
