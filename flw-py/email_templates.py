"""Todos os emails da web (server/email-templates.js): o mesmo desenho e uma entrada por evento.

Os valores são sempre escapados. Os botões e ligações só aparecem com PUBLIC_URL definido
(endereço da aplicação web); os dados da empresa vêm de COMPANY_NAME, _NIF, _ADDRESS e _EMAIL.
"""
import hmac
import hashlib
import base64
import html
import os
import re
from datetime import datetime, timedelta, timezone
from urllib.parse import quote

LUANDA = timezone(timedelta(hours=1))
MONTHS = ("janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho",
          "agosto", "setembro", "outubro", "novembro", "dezembro")


def _when(value=None):
    if isinstance(value, str):
        value = datetime.fromisoformat(value)
    d = (value or datetime.now(timezone.utc)).astimezone(LUANDA)
    return f"{d.day} de {MONTHS[d.month - 1]} de {d.year} às {d:%H:%M}"


def _kz(n):
    return f"{round(float(n or 0)):,}".replace(",", " ") + " Kz"


def _hello(d):
    return f"Olá, {d['name']}." if d.get("name") else "Olá."


def _lines(value):
    return [s for s in re.split(r"\n+", str(value or "")) if s]


def _t(subject, title, text, facts=(), cta=None, note=None, code=None, items=None, unsubscribe=None):
    return dict(subject=subject, title=title, text=text, facts=facts, cta=cta, note=note,
                code=code, items=items, unsubscribe=unsubscribe)


def _buy(d):
    return [("Compra", d.get("label")), ("Valor", _kz(d.get("amountKz", d.get("amount")))),
            ("Código do pedido", d.get("reference"))]


def _greeting(subject, title, message):
    return lambda d: _t(subject(d), title(d), [_hello(d), message],
                        cta=("Definições de felicitações", "#/conta/definicoes"))


def _ticket(d):
    return [("Número", d.get("id")), ("Data", _when(d.get("at")))]


SECURITY = ("Ver a segurança da conta", "#/conta/seguranca")

TEMPLATES = {
    # ---- conta ----
    "account_created": lambda d: _t("Registámos a tua conta", "Conta criada", [
        _hello(d), "Recebemos o teu registo. Falta só ativares a conta com o código que te enviámos noutro email."
        if d.get("pending") else "Recebemos o teu registo."],
        [("Nome", d.get("name")), ("Email", d.get("email")), ("Data", _when(d.get("at")))],
        note="Se não foste tu, ignora este email: sem o código a conta não fica ativa e é apagada ao fim de 7 dias."
        if d.get("pending") else "Se não foste tu, responde a este email."),
    "account_activation": lambda d: _t("Ativa a tua conta", "Ativa a tua conta", [
        _hello(d), "Escreve este código na janela onde criaste a conta, ou ao entrar."], code=d.get("code"),
        note=f"O código vale {d.get('minutes')} minutos e só serve uma vez. Se não criaste uma conta, ignora este email."),
    "welcome": lambda d: _t("Bem-vindo ao FLW Downloader", "Bem-vindo!", [
        _hello(d), "A tua conta está ativa. Já podes descarregar vídeos e áudio, criar códigos QR e acompanhar "
        "tudo no teu histórico, que só tu vês."], cta=("Começar", "#/")),
    "password_changed": lambda d: _t("A tua palavra-passe foi alterada", "Palavra-passe alterada", [
        _hello(d), "A palavra-passe da tua conta foi alterada e as outras sessões foram terminadas."],
        [("Quando", _when(d.get("at")))], SECURITY, "Se não foste tu, responde a este email o mais depressa possível."),
    "password_code": lambda d: _t("O teu código para recuperar a palavra-passe", "Recuperar palavra-passe", [
        _hello(d), "Escreve este código na janela de recuperação para escolheres uma nova palavra-passe."],
        code=d.get("code"), note=f"O código vale {d.get('minutes')} minutos e só serve uma vez. Se não foste tu a "
        "pedir, ignora este email e não o partilhes com ninguém."),
    "account_updated": lambda d: _t("Os dados da tua conta foram alterados", "Dados da conta alterados", [
        _hello(d), "Houve uma alteração na tua conta."],
        [("Alterado", d.get("changes")), ("Quando", _when(d.get("at")))],
        ("Ver o meu perfil", "#/conta/perfil"), "Se não foste tu, muda a palavra-passe."),
    "sessions_ended": lambda d: _t("Sessões terminadas na tua conta", "Sessões terminadas", [
        _hello(d), "Terminaste sessões da tua conta noutros aparelhos."], [("Quando", _when(d.get("at")))],
        SECURITY, "Se não foste tu, muda a palavra-passe."),
    "api_key_deleted": lambda d: _t("Uma chave de API foi apagada", "Chave de API apagada", [
        _hello(d), "Uma chave de API da tua conta foi apagada e deixou de funcionar."],
        [("Nome", d.get("keyName")), ("Quando", _when(d.get("at")))], ("Gerir chaves", "#/api")),
    "new_login": lambda d: _t("Novo início de sessão na tua conta", "Entraste num aparelho novo", [
        _hello(d), "A tua conta foi usada num aparelho ou navegador que ainda não conhecíamos."],
        [("Aparelho", d.get("device")), ("Local aproximado", d.get("place")), ("Quando", _when(d.get("at")))],
        ("Rever as sessões", "#/conta/seguranca"),
        "Se não foste tu, muda a palavra-passe e termina as outras sessões."),
    "login_locked": lambda d: _t("Bloqueámos o início de sessão na tua conta", "Demasiadas tentativas falhadas", [
        _hello(d), "Houve várias tentativas falhadas de entrar na tua conta. Por segurança, só será possível "
        f"tentar de novo daqui a {d.get('wait')}."], [("Quando", _when(d.get("at")))],
        note="Se não foste tu, a tua palavra-passe continua segura. Escolhe uma que não uses noutros sites."),
    "api_key_created": lambda d: _t("Nova chave de API na tua conta", "Chave de API criada", [
        _hello(d), "Foi criada uma chave de API na tua conta."],
        [("Nome", d.get("keyName")), ("Quando", _when(d.get("at")))], ("Gerir chaves", "#/api"),
        "Se não foste tu, apaga a chave e muda a palavra-passe."),
    "storage_warning": lambda d: _t(
        "Ficaste sem espaço" if d.get("pct", 0) >= 100 else "O teu espaço está quase cheio",
        "Sem espaço de armazenamento" if d.get("pct", 0) >= 100 else "Armazenamento quase cheio",
        [_hello(d), "Os novos downloads ficam bloqueados até libertares espaço ou aumentares o plano."
         if d.get("pct", 0) >= 100 else "Liberta espaço ou aumenta o plano para não ficares bloqueado."],
        [("Usado", f"{d.get('usedMB')} MB de {d.get('quotaMB')} MB ({d.get('pct')}%)")],
        ("Ver planos com mais espaço", "#/precos"), items=d.get("plans")),

    # ---- desativação, remoção e pedidos de dados ----
    "account_deactivated": lambda d: _t("Recebemos o teu pedido para apagar a conta", "A tua conta está desativada", [
        _hello(d), "Recebemos o teu pedido. A conta já está desativada: ninguém consegue entrar nela e as chaves de "
        "API deixaram de funcionar.", "Estamos a organizar os teus dados. Quando a conta for apagada por completo, "
        "enviamos-te um email a confirmar."], [("Pedido", d.get("id")), ("Data", _when(d.get("at")))],
        note="Mudaste de ideias ou não foste tu? Responde a este email antes da confirmação final."),
    "account_reactivated": lambda d: _t("A tua conta voltou a estar ativa", "Conta reativada", [
        _hello(d), "O pedido para apagar a conta foi cancelado. Já podes voltar a entrar."], cta=("Entrar", "#/conta")),
    "account_deleted": lambda d: _t("A tua conta foi apagada", "Conta apagada por completo", [
        _hello(d), "Concluímos o teu pedido: a conta, o perfil, o histórico, os ficheiros e os restantes dados "
        "pessoais foram apagados.", "Conservamos apenas os registos de pagamento (incluindo comprovativos enviados) "
        "e números agregados para relatórios, desligados da tua conta."], [("Concluído", _when(d.get("at")))],
        note="Este é o último email que recebes sobre esta conta."),
    "export_received": lambda d: _t("Estamos a reunir os teus dados", "Pedido de dados recebido", [
        _hello(d), "Estamos a organizar e a recolher todos os dados da tua conta. Avisamos-te por email assim que o "
        "ficheiro estiver pronto."], [("Pedido", d.get("id")), ("Data", _when(d.get("at")))],
        note="Se não foste tu a pedir, muda a tua palavra-passe."),
    "export_ready": lambda d: _t("Os teus dados estão prontos", "Os teus dados estão prontos", [
        _hello(d), "Reunimos os dados da tua conta num ficheiro ZIP. Por segurança, só o consegues descarregar "
        "depois de entrares na conta."], [("Disponível até", _when(d.get("expiresAt")))],
        ("Descarregar os meus dados", "#/conta/perfil")),
    "export_failed": lambda d: _t("Não conseguimos reunir os teus dados", "O pedido de dados falhou", [
        _hello(d), "Houve um problema ao reunir os teus dados. Podes fazer um novo pedido no teu perfil."],
        cta=("Pedir de novo", "#/conta/perfil")),

    # ---- pagamentos ----
    "payment_pending": lambda d: _t("Recebemos o teu pedido", "Pedido registado", [
        _hello(d), "O teu pedido foi registado. Depois de pagares, envia o comprovativo para o confirmarmos."],
        _buy(d), ("Ver os meus pedidos", "#/conta/subscricao")),
    "payment_proof_received": lambda d: _t("Recebemos o teu comprovativo", "Comprovativo recebido", [
        _hello(d), "Vamos confirmar o pagamento e avisamos-te por email."], _buy(d)),
    "payment_proof_replaced": lambda d: _t("Substituíste o teu comprovativo", "Comprovativo substituído", [
        _hello(d), "Recebemos um novo comprovativo para este pedido. Vamos usar o mais recente."], _buy(d),
        note="Se não foste tu, muda a palavra-passe e responde a este email."),
    "payment_approved": lambda d: _t(
        "O teu plano foi alterado" if d.get("previous") else "Pagamento aprovado",
        "Plano alterado" if d.get("previous") else "Pagamento aprovado",
        [_hello(d), "Confirmámos o teu pagamento e a compra já está ativa na tua conta. Obrigado!"],
        [("Compra", d.get("label")), ("Plano anterior", d.get("previous")),
         ("Ativo até", _when(d["endsAt"]) if d.get("endsAt") else ""),
         ("Valor", _kz(d["amountKz"]) if d.get("amountKz") else ""), ("Código do pedido", d.get("reference"))],
        ("Ver a minha subscrição", "#/conta/subscricao"), "Este email não é uma fatura."),
    "payment_rejected": lambda d: _t("Não conseguimos confirmar o pagamento", "Pagamento não confirmado", [
        _hello(d), "Não conseguimos confirmar este pagamento. Podes fazer um novo pedido com outro comprovativo."],
        [("Compra", d.get("label")), ("Código do pedido", d.get("reference")), ("Motivo", d.get("note"))],
        ("Fazer novo pedido", "#/precos")),
    "payment_cancelled": lambda d: _t("Pedido cancelado", "Pedido cancelado", [
        _hello(d), "Cancelaste este pedido de pagamento. Se já tinhas pago, responde a este email."], _buy(d)),
    "plan_expiring": lambda d: _t("O teu plano está a terminar", "O teu plano termina em breve", [
        _hello(d), "Os planos não renovam sozinhos. Se renovares antes do fim, os novos 30 dias somam-se aos que "
        "ainda tens."], [("Plano", d.get("label")), ("Termina", _when(d.get("endsAt")))],
        ("Renovar", "#/conta/subscricao")),
    "plan_expired": lambda d: _t("O teu plano terminou", "Passaste para o plano gratuito", [
        _hello(d), "O teu plano terminou e a conta passou para o plano gratuito. O teu histórico mantém-se, e os "
        "ficheiros que já tens ficam até ao prazo que tinham."],
        [("Plano", d.get("label")), ("Terminou", _when(d.get("endsAt")))], ("Voltar ao Pro", "#/conta/subscricao")),

    # ---- newsletter ----
    "newsletter_confirm": lambda d: _t("Subscrição da newsletter confirmada", "Subscrição confirmada",
        ["Vais receber uma ou outra novidade do FLW Downloader."], unsubscribe=d.get("token")),
    "newsletter_cancelled": lambda d: _t("Cancelaste a newsletter", "Subscrição cancelada", [
        "Não vais receber mais novidades. Podes voltar a subscrever nas definições da conta ou no rodapé do site."]),

    # ---- contacto, reclamações, devoluções ----
    "contact_received": lambda d: _t(f"Recebemos a tua mensagem ({d.get('id')})", "Recebemos a tua mensagem", [
        _hello(d), "Obrigado pelo contacto. Vamos ler a tua mensagem e responder para este email."], _ticket(d)),
    "complaint_received": lambda d: _t(f"Recebemos a tua reclamação ({d.get('id')})", "Reclamação registada", [
        _hello(d), "Lamentamos o sucedido. A tua reclamação ficou registada e vamos analisá-la e responder para "
        "este email."], _ticket(d), note="Guarda o número para qualquer contacto sobre este assunto."),
    "refund_received": lambda d: _t(f"Recebemos o teu pedido de devolução ({d.get('id')})",
        "Pedido de devolução registado", [_hello(d), "Vamos analisar o pagamento e responder para este email. Este "
        "registo ainda não é uma aprovação da devolução."],
        [("Número", d.get("id")), ("Pagamento", d.get("reference")), ("Data", _when(d.get("at")))],
        ("Política de reembolso", "#/reembolsos")),
    "ticket_reply": lambda d: _t(f"Resposta ao teu pedido ({d.get('id')})",
        {"refund": "Resposta ao teu pedido de devolução", "complaint": "Resposta à tua reclamação"}
        .get(d.get("kind"), "Resposta à tua mensagem"), [_hello(d), *_lines(d.get("reply"))],
        [("Número", d.get("id"))], ("Falar connosco", "#/contacto"),
        "Se não ficou resolvido, envia-nos uma nova mensagem com este número."),

    # ---- avisos da equipa ----
    "policy_updated": lambda d: _t(f"Atualizámos: {d.get('docs')}", "Alterações nos nossos documentos",
        [_hello(d), f"Atualizámos: {d.get('docs')}.", *_lines(d.get("summary"))], [("Em vigor a partir de", d.get("date"))],
        ("Ler", "#/privacidade" if "privacidade" in str(d.get("docs", "")).lower() else "#/termos"),
        "Se não concordares, podes pedir para apagar a conta em O meu perfil › Segurança."),
    "payment_data_changed": lambda d: _t("Mudámos os dados de pagamento", "Novos dados de pagamento", [
        _hello(d), "Os dados para pagares os teus pedidos mudaram. Antes de pagares, vê os atuais no site.",
        "Por segurança, nunca enviamos o IBAN nem a referência por email."],
        [("Pedidos por pagar", d.get("references"))], ("Ver os meus pedidos", "#/conta/subscricao"),
        "Se já pagaste com os dados anteriores, envia o comprovativo como habitualmente."),
    "new_plans": lambda d: _t("Novos planos com mais armazenamento", "Novos planos", [
        _hello(d), *_lines(d.get("summary") or "Temos novos planos, com mais espaço e mais tempo para guardares os "
        "teus ficheiros.")], cta=("Ver planos", "#/precos"), items=d.get("plans"), unsubscribe=d.get("token")),

    # ---- felicitações ----
    "birthday": _greeting(lambda d: "Feliz aniversário" + (f", {d['name']}" if d.get("name") else "") + "!",
                          lambda d: "Feliz aniversário!", "Toda a equipa do FLW Downloader te deseja um dia muito feliz."),
    "christmas": _greeting(lambda d: "Feliz Natal", lambda d: "Feliz Natal!",
                           "Desejamos-te, a ti e aos teus, um Natal com saúde, paz e alegria."),
    "new_year": _greeting(lambda d: f"Feliz Ano Novo {d.get('year', '')}".strip(),
                          lambda d: f"Feliz {d.get('year') or 'Ano Novo'}!",
                          "Obrigado por estares connosco. Que o novo ano te traga tudo de bom."),

    # ---- para a equipa (ADMIN_EMAILS) ----
    "admin_ticket": lambda d: _t(f"{d.get('kindLabel')} ({d.get('id')}): {d.get('subject')}", d.get("kindLabel"),
        _lines(d.get("message")), [("De", f"{d.get('name')} <{d.get('email')}>"), ("Assunto", d.get("subject")),
        ("Pagamento", d.get("reference")), ("Número", d.get("id"))], ("Responder", "#/admin")),
    "admin_payment": lambda d: _t(f"Pagamento por confirmar: {d.get('label')}", "Novo comprovativo",
        ["Um utilizador enviou um comprovativo de pagamento."], [("Utilizador", d.get("email")), *_buy(d)],
        ("Abrir pagamentos", "#/admin")),
    "admin_account_request": lambda d: _t("Pedido para apagar uma conta", "Conta desativada à espera", [
        "Um utilizador pediu para apagar a conta. A conta já está desativada: organiza os dados e conclui o pedido."],
        [("Utilizador", d.get("email")), ("Pedido", d.get("id"))], ("Abrir pedidos", "#/admin")),
}

# Página de remoção, na raiz do site.
UNSUBSCRIBE_PAGE = "https://twoceansmining.ao/newsletter.html"


def _sign(data):
    key = os.getenv("JWT_SECRET_KEY", "").encode()
    return hmac.new(key, b"unsubscribe:" + data, hashlib.sha256).hexdigest()[:32]


def unsubscribe_token(email):
    data = email.strip().lower().encode()
    return base64.urlsafe_b64encode(data).decode().rstrip("=") + "." + _sign(data)


def email_from_token(token):
    """O email de um link de remoção; `None` se o link foi alterado."""
    try:
        encoded, signature = token.split(".")
        data = base64.urlsafe_b64decode(encoded + "=" * (-len(encoded) % 4))
        return data.decode() if hmac.compare_digest(signature, _sign(data)) else None
    except (ValueError, TypeError):
        return None


# Mensagens escritas na administração.
APP_BUTTON = "[botão]"  # uma linha só com isto vira o botão que abre a app


def _admin_message(d):
    lines = _lines(d.get("body"))
    text = [s for s in lines if s.strip().lower() != APP_BUTTON]
    if not (text and text[0].startswith("Olá")):  # quem já cumprimenta não leva dois "Olá"
        text.insert(0, _hello(d))
    subject = d.get("subject")
    return _t(subject or "Mensagem do FLW Downloader", subject or "Mensagem", text,
              cta=("Abrir o FLW Downloader", "abrir") if len(lines) > len([s for s in lines if s.strip().lower() != APP_BUTTON]) else None)


TEMPLATES["admin_message"] = _admin_message

ALIASES = {"password_reset": "password_code"}  # nome antigo usado pela API


def render(name, data=None):
    """Devolve (assunto, texto simples, HTML)."""
    name = ALIASES.get(name, name)
    if name not in TEMPLATES:
        raise KeyError(f"Modelo de email desconhecido: {name}")
    t = TEMPLATES[name](data or {})
    esc = lambda s: html.escape(str(s if s is not None else ""))  # noqa: E731
    base = os.getenv("PUBLIC_URL", "").rstrip("/")
    facts = [(k, v) for k, v in t["facts"] if v not in (None, "")]
    # O botão que abre a app não pode desaparecer por faltar o PUBLIC_URL.
    link_base = base or ("https://api.twoceansmining.ao" if t["cta"] and t["cta"][1] == "abrir" else "")
    cta = t["cta"] if link_base else None
    unsub = f"{base}/newsletter/cancelar/{quote(str(t['unsubscribe']), safe='')}" if base and t["unsubscribe"] else None
    address = (data or {}).get("unsubscribe_email")
    if address:
        page_url = os.getenv("UNSUBSCRIBE_URL") or UNSUBSCRIBE_PAGE
        unsub = f"{page_url}?t={unsubscribe_token(address)}"
    nif = os.getenv("COMPANY_NIF")
    company = " · ".join(filter(None, [os.getenv("COMPANY_NAME"), f"NIF {nif}" if nif else "",
                                       os.getenv("COMPANY_ADDRESS"), os.getenv("COMPANY_EMAIL")]))
    p = lambda s: f'<p style="margin:0 0 14px;font-size:16px;line-height:1.55;color:#1d2230">{esc(s)}</p>'  # noqa: E731

    body = "".join(map(p, t["text"]))
    if facts:
        rows = "".join(
            f'<tr><td style="padding:10px 16px;font-size:14px;color:#5f687a;vertical-align:top;width:38%">{esc(k)}</td>'
            f'<td style="padding:10px 16px;font-size:15px;font-weight:bold;color:#1d2230;word-break:break-word">{esc(v)}</td></tr>'
            for k, v in facts)
        body += ('<table role="presentation" width="100%" cellpadding="0" cellspacing="0" '
                 f'style="margin:6px 0 18px;background:#f6f7fa;border-radius:14px">{rows}</table>')
    if t["items"]:
        body += ('<ul style="margin:0 0 18px;padding-left:20px;font-size:15px;line-height:1.7;color:#1d2230">'
                 + "".join(f"<li>{esc(x)}</li>" for x in t["items"]) + "</ul>")
    if t["code"]:
        body += ('<p style="margin:6px 0 20px;padding:16px;background:#f6f7fa;border-radius:14px;text-align:center;'
                 'font-size:34px;font-weight:bold;letter-spacing:10px;font-family:Consolas,monospace;color:#1d2230">'
                 f'{esc(t["code"])}</p>')
    if cta:
        body += (f'<p style="margin:6px 0 20px"><a href="{esc(link_base + "/" + cta[1])}" style="display:inline-block;'
                 'background:#1b8078;color:#ffffff;text-decoration:none;font-weight:bold;font-size:16px;'
                 f'padding:13px 26px;border-radius:999px">{esc(cta[0])}</a></p>')
    if t["note"]:
        body += f'<p style="margin:0 0 18px;font-size:14px;line-height:1.5;color:#5f687a">{esc(t["note"])}</p>'

    footer = [esc(company)] if company else []
    links = []
    if base:
        links.append(f'<a href="{esc(base)}/#/privacidade" style="color:#146b64">Política de privacidade</a>')
    if unsub:
        links.append(f'<a href="{esc(unsub)}" style="color:#146b64">Cancelar a newsletter</a>')
    if links:
        footer.append(" · ".join(links))

    page = (
        f'<!doctype html><html lang="pt"><head><meta charset="utf-8"><meta name="viewport" '
        f'content="width=device-width,initial-scale=1"><title>{esc(t["subject"])}</title></head>'
        "<body style=\"margin:0;background:#eef0f5;font-family:'Segoe UI',Arial,sans-serif\">"
        '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#eef0f5">'
        '<tr><td align="center" style="padding:28px 14px"><table role="presentation" width="100%" cellpadding="0" '
        'cellspacing="0" style="max-width:560px;background:#ffffff;border-radius:20px">'
        '<tr><td style="padding:26px 30px 0;font-size:17px;font-weight:bold;color:#1d2230">'
        '<span style="background:#ffd84a;padding:2px 6px">FLW Downloader</span></td></tr>'
        f'<tr><td style="padding:22px 30px 8px"><h1 style="margin:0 0 16px;font-size:24px;line-height:1.25;color:#1d2230">'
        f'{esc(t["title"])}</h1>{body}</td></tr></table>'
        f'<p style="max-width:560px;margin:18px auto 0;font-size:12px;line-height:1.6;color:#5f687a">{"<br>".join(footer)}</p>'
        "</td></tr></table></body></html>"
    )
    text = "\n".join([
        t["title"], "", *t["text"], "", f"Código: {t['code']}" if t["code"] else "",
        *[f"- {x}" for x in t["items"] or []], *[f"{k}: {v}" for k, v in facts],
        f"\n{cta[0]}: {link_base}/{cta[1]}" if cta else "", f"\n{t['note']}" if t["note"] else "",
        f"\nCancelar a newsletter: {unsub}" if unsub else "", f"\n{company}" if company else "",
    ])
    subject = re.sub(r"[\r\n]+", " ", t["subject"])
    return subject, re.sub(r"\n{3,}", "\n\n", text).strip(), page
