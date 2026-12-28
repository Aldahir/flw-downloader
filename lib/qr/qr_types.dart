import 'package:flutter/material.dart' show IconData, Icons;

/// O que vai dentro de cada tipo de código QR (os mesmos formatos da versão web).
/// Tudo é construído no telemóvel; nada é enviado.

enum QrFieldKind { text, area, phone, email, number, choice, check, dateTime }

class QrField {
  const QrField(this.key, this.label,
      {this.kind = QrFieldKind.text,
      this.required = false,
      this.hint,
      this.max,
      this.options = const []});

  final String key;
  final String label;
  final QrFieldKind kind;
  final bool required;
  final String? hint;
  final int? max;

  /// Para [QrFieldKind.choice]: (valor, texto).
  final List<(String, String)> options;
}

class QrFieldError implements Exception {
  const QrFieldError(this.message);
  final String message;
  @override
  String toString() => message;
}

class QrType {
  const QrType(this.id, this.label, this.icon, this.hint, this.fields, this.build);

  final String id;
  final String label;
  final IconData icon;
  final String hint;
  final List<QrField> fields;

  /// Valores por chave: texto, `bool` ou `DateTime`. Lança [QrFieldError].
  final String Function(Map<String, Object?> values) build;
}

const qrTextMax = 1200;

String _t(Object? v) => (v ?? '').toString().trim();

String _digits(Object? v) {
  final t = _t(v);
  return (t.startsWith('+') ? '+' : '') + t.replaceAll(RegExp(r'\D'), '');
}

String _need(String v, String message) =>
    v.isEmpty ? throw QrFieldError(message) : v;

String _url(Object? v) {
  final t = _t(v);
  if (t.isEmpty || t.contains(' ')) return '';
  final full =
      RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false).hasMatch(t)
          ? t
          : 'https://$t';
  final uri = Uri.tryParse(full);
  if (uri == null || !uri.host.contains('.')) return '';
  return uri.scheme == 'http' || uri.scheme == 'https' ? uri.toString() : '';
}

String _vEsc(Object? v) => _t(v)
    .replaceAll('\\', '\\\\')
    .replaceAll(RegExp(r'\r?\n'), '\\n')
    .replaceAll(';', '\\;')
    .replaceAll(',', '\\,');

String _wEsc(String v) =>
    v.replaceAllMapped(RegExp(r'[\\;,:"]'), (m) => '\\${m[0]}');

String _utc(DateTime d) {
  final u = d.toUtc();
  String p(int n) => n.toString().padLeft(2, '0');
  return '${u.year}${p(u.month)}${p(u.day)}T${p(u.hour)}${p(u.minute)}${p(u.second)}Z';
}

const _phone = QrField('phone', 'Telefone (com indicativo)',
    kind: QrFieldKind.phone, required: true, hint: '+244 923 000 000');

final List<QrType> qrTypes = [
  QrType('url', 'Link', Icons.link_rounded, 'Abre um site', const [
    QrField('url', 'Endereço do site',
        required: true, hint: 'exemplo.com/pagina'),
  ], (f) => _need(_url(f['url']), 'Escreve um endereço válido (http ou https).')),
  QrType('text', 'Texto', Icons.notes_rounded, 'Até $qrTextMax caracteres',
      const [
        QrField('text', 'Texto',
            kind: QrFieldKind.area, required: true, max: qrTextMax),
      ], (f) {
    final t = (f['text'] ?? '').toString();
    _need(t.trim(), 'Escreve o texto.');
    if (t.length > qrTextMax) {
      throw const QrFieldError('O máximo são $qrTextMax caracteres.');
    }
    return t;
  }),
  QrType('wifi', 'Wi-Fi', Icons.wifi_rounded,
      'Liga à rede sem escrever a palavra-passe', const [
    QrField('ssid', 'Nome da rede (SSID)', required: true),
    QrField('sec', 'Segurança', kind: QrFieldKind.choice, options: [
      ('WPA', 'WPA/WPA2/WPA3'),
      ('WEP', 'WEP'),
      ('nopass', 'Sem palavra-passe'),
    ]),
    QrField('pass', 'Palavra-passe'),
    QrField('hidden', 'Rede oculta', kind: QrFieldKind.check),
  ], (f) {
    final ssid = _need((f['ssid'] ?? '').toString(), 'Escreve o nome da rede.');
    final sec = _t(f['sec']).isEmpty ? 'WPA' : _t(f['sec']);
    final pass = (f['pass'] ?? '').toString();
    if (sec != 'nopass') _need(pass, 'Escreve a palavra-passe da rede.');
    return 'WIFI:T:$sec;S:${_wEsc(ssid)};'
        '${sec != 'nopass' ? 'P:${_wEsc(pass)};' : ''}'
        '${f['hidden'] == true ? 'H:true;' : ''};';
  }),
  QrType('vcard', 'Cartão de visita', Icons.contact_page_outlined,
      'Guarda um contacto', const [
    QrField('first', 'Nome', required: true),
    QrField('last', 'Apelido'),
    QrField('org', 'Empresa'),
    QrField('title', 'Cargo'),
    QrField('mobile', 'Telemóvel', kind: QrFieldKind.phone),
    QrField('work', 'Telefone de trabalho', kind: QrFieldKind.phone),
    QrField('email', 'Email', kind: QrFieldKind.email),
    QrField('site', 'Site'),
    QrField('street', 'Morada'),
    QrField('city', 'Cidade'),
    QrField('zip', 'Código postal'),
    QrField('country', 'País'),
  ], (f) {
    _need(_t(f['first']) + _t(f['last']), 'Escreve pelo menos o nome.');
    final address = ['street', 'city', 'zip', 'country'];
    return [
      'BEGIN:VCARD',
      'VERSION:3.0',
      'N:${_vEsc(f['last'])};${_vEsc(f['first'])};;;',
      'FN:${_vEsc('${_t(f['first'])} ${_t(f['last'])}')}',
      if (_t(f['org']).isNotEmpty) 'ORG:${_vEsc(f['org'])}',
      if (_t(f['title']).isNotEmpty) 'TITLE:${_vEsc(f['title'])}',
      if (_digits(f['mobile']).isNotEmpty) 'TEL;TYPE=CELL:${_digits(f['mobile'])}',
      if (_digits(f['work']).isNotEmpty) 'TEL;TYPE=WORK:${_digits(f['work'])}',
      if (_t(f['email']).isNotEmpty) 'EMAIL:${_vEsc(f['email'])}',
      if (_url(f['site']).isNotEmpty) 'URL:${_url(f['site'])}',
      if (address.any((k) => _t(f[k]).isNotEmpty))
        'ADR;TYPE=WORK:;;${_vEsc(f['street'])};${_vEsc(f['city'])};;${_vEsc(f['zip'])};${_vEsc(f['country'])}',
      'END:VCARD',
    ].join('\n');
  }),
  QrType('whatsapp', 'WhatsApp', Icons.chat_outlined, 'Abre uma conversa', const [
    _phone,
    QrField('msg', 'Mensagem inicial', kind: QrFieldKind.area, max: 300),
  ], (f) {
    final n = _need(_digits(f['phone']).replaceAll('+', ''),
        'Escreve o número de telefone.');
    final msg = _t(f['msg']);
    return 'https://wa.me/$n${msg.isEmpty ? '' : '?text=${Uri.encodeComponent(msg)}'}';
  }),
  QrType('email', 'E-mail', Icons.email_outlined, 'Escreve um email', const [
    QrField('to', 'Para',
        kind: QrFieldKind.email, required: true, hint: 'nome@exemplo.com'),
    QrField('subject', 'Assunto'),
    QrField('body', 'Mensagem', kind: QrFieldKind.area, max: 500),
  ], (f) {
    final to = _need(_t(f['to']), 'Escreve o email de destino.');
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(to)) {
      throw const QrFieldError('Esse email não parece válido.');
    }
    final query = [
      for (final k in ['subject', 'body'])
        if (_t(f[k]).isNotEmpty) '$k=${Uri.encodeComponent(_t(f[k]))}',
    ].join('&');
    return 'mailto:$to${query.isEmpty ? '' : '?$query'}';
  }),
  QrType('sms', 'Mensagem SMS', Icons.sms_outlined, 'SMS pronto a enviar', const [
    _phone,
    QrField('msg', 'Mensagem', kind: QrFieldKind.area, max: 300),
  ], (f) {
    final n =
        _need(_digits(f['phone']), 'Escreve o número de telefone.');
    return 'SMSTO:$n:${_t(f['msg'])}';
  }),
  QrType('call', 'Chamada', Icons.call_outlined, 'Liga para um número',
      const [_phone],
      (f) => 'tel:${_need(_digits(f['phone']), 'Escreve o número de telefone.')}'),
  QrType('event', 'Evento', Icons.event_outlined, 'Adiciona ao calendário', const [
    QrField('title', 'Título', required: true),
    QrField('start', 'Início', kind: QrFieldKind.dateTime, required: true),
    QrField('end', 'Fim', kind: QrFieldKind.dateTime),
    QrField('place', 'Local'),
    QrField('desc', 'Descrição', kind: QrFieldKind.area, max: 300),
  ], (f) {
    _need(_t(f['title']), 'Escreve o título do evento.');
    final start = f['start'] as DateTime?;
    final end = f['end'] as DateTime?;
    if (start == null) throw const QrFieldError('Escolhe a data de início.');
    if (end != null && end.isBefore(start)) {
      throw const QrFieldError('O fim tem de ser depois do início.');
    }
    return [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'BEGIN:VEVENT',
      'SUMMARY:${_vEsc(f['title'])}',
      'DTSTART:${_utc(start)}',
      if (end != null) 'DTEND:${_utc(end)}',
      if (_t(f['place']).isNotEmpty) 'LOCATION:${_vEsc(f['place'])}',
      if (_t(f['desc']).isNotEmpty) 'DESCRIPTION:${_vEsc(f['desc'])}',
      'END:VEVENT',
      'END:VCALENDAR',
    ].join('\n');
  }),
  QrType('geo', 'Localização', Icons.place_outlined, 'Abre no mapa', const [
    QrField('lat', 'Latitude',
        kind: QrFieldKind.number, required: true, hint: '-8.8383'),
    QrField('lng', 'Longitude',
        kind: QrFieldKind.number, required: true, hint: '13.2344'),
  ], (f) {
    final lat = double.tryParse(_t(f['lat']).replaceAll(',', '.'));
    final lng = double.tryParse(_t(f['lng']).replaceAll(',', '.'));
    if (lat == null || lng == null || !(lat.abs() <= 90) || !(lng.abs() <= 180)) {
      throw const QrFieldError(
          'Escreve latitude (-90 a 90) e longitude (-180 a 180).');
    }
    return 'geo:$lat,$lng';
  }),
  QrType('media', 'Áudio / Vídeo', Icons.movie_outlined,
      'Link para um áudio ou vídeo', const [
    QrField('url', 'Endereço do áudio ou vídeo',
        required: true, hint: 'youtube.com/watch?v=…'),
  ], (f) => _need(_url(f['url']), 'Escreve o endereço (http ou https).')),
];

// ---------------------------------------------------------------- lote

const qrBatchMax = 500;

/// Textos de um lote: cada `{n}` do modelo recebe o número de sequência.
List<(String, String)> buildBatch(String template, String start, String end) {
  if (!template.contains('{n}')) {
    throw const QrFieldError(
        'O modelo precisa de ter {n}: é aí que entra o número de cada código.');
  }
  final s = int.tryParse(start.trim());
  final e = int.tryParse(end.trim());
  if (s == null || e == null || s < 0) {
    throw const QrFieldError('O início e o fim têm de ser números inteiros.');
  }
  if (e < s) {
    throw const QrFieldError('O fim tem de ser maior ou igual ao início.');
  }
  if (e - s + 1 > qrBatchMax) {
    throw const QrFieldError('Um lote pode ter no máximo $qrBatchMax códigos.');
  }
  final width = '$e'.length;
  return [
    for (var n = s; n <= e; n++)
      (
        '$n'.padLeft(width, '0'),
        template.replaceAll('{n}', '$n'.padLeft(width, '0')),
      ),
  ];
}

/// Índice do lote em CSV (protegido contra fórmulas de folha de cálculo).
String batchCsv(List<(String, String)> items) {
  String esc(String v) {
    final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(v) ? "'$v" : v;
    return '"${safe.replaceAll('"', '""')}"';
  }

  return '\uFEFF${[
    'ficheiro;conteudo',
    for (final (name, text) in items) '${esc(name)};${esc(text)}',
  ].join('\r\n')}\r\n';
}

// ---------------------------------------------------------------- leitura

/// O que um código lido é, em linguagem de pessoa.
class QrContent {
  const QrContent(this.kind, this.title, this.rows, {this.link, this.copy});

  /// url, wifi, vcard, event, email, tel, sms, geo ou text.
  final String kind;
  final String title;
  final List<(String, String)> rows;

  /// Endereço que o telemóvel sabe abrir.
  final Uri? link;

  /// Valor mais útil para copiar (ex.: palavra-passe do Wi-Fi).
  final String? copy;
}

String _unesc(String v) => v.replaceAllMapped(
    RegExp(r'\\(.)'), (m) => m[1] == 'n' ? '\n' : m[1]!);

Map<String, String> _lines(String raw) {
  final out = <String, String>{};
  for (final line in raw.split(RegExp(r'\r\n|\r|\n'))) {
    final i = line.indexOf(':');
    if (i < 0) continue;
    final key = line.substring(0, i).split(';').first.toUpperCase();
    out.putIfAbsent(key, () => _unesc(line.substring(i + 1)));
  }
  return out;
}

List<(String, String)> _rows(List<(String, String?)> rows) =>
    [for (final (k, v) in rows) if (v != null && v.isNotEmpty) (k, v)];

QrContent interpretQr(String raw) {
  final upper = raw.toUpperCase();
  if (upper.startsWith('WIFI:')) {
    final m = <String, String>{};
    for (final part in raw.substring(5).split(RegExp(r'(?<!\\);'))) {
      final i = part.indexOf(':');
      if (i > 0) m[part.substring(0, i)] = _unesc(part.substring(i + 1));
    }
    return QrContent(
        'wifi',
        'Rede Wi-Fi',
        _rows([
          ('Rede', m['S']),
          ('Segurança', m['T'] == 'nopass' ? 'Sem palavra-passe' : m['T']),
          ('Palavra-passe', m['P']),
        ]),
        copy: m['P']);
  }
  if (upper.startsWith('BEGIN:VCARD')) {
    final m = _lines(raw);
    return QrContent(
        'vcard',
        'Contacto',
        _rows([
          ('Nome', m['FN']),
          ('Empresa', m['ORG']),
          ('Telefone', m['TEL']),
          ('Email', m['EMAIL']),
          ('Site', m['URL']),
        ]));
  }
  if (upper.startsWith('BEGIN:VCALENDAR') || upper.startsWith('BEGIN:VEVENT')) {
    final m = _lines(raw);
    String? date(String? v) {
      final d = v == null ? null : DateTime.tryParse(v)?.toLocal();
      if (d == null) return v;
      String p(int n) => n.toString().padLeft(2, '0');
      return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';
    }

    return QrContent(
        'event',
        'Evento',
        _rows([
          ('Título', m['SUMMARY']),
          ('Início', date(m['DTSTART'])),
          ('Fim', date(m['DTEND'])),
          ('Local', m['LOCATION']),
        ]));
  }
  final uri = Uri.tryParse(raw.trim());
  if (upper.startsWith('SMSTO:') || upper.startsWith('SMS:')) {
    final parts = raw.substring(raw.indexOf(':') + 1).split(':');
    final body = parts.skip(1).join(':');
    return QrContent('sms', 'Mensagem SMS',
        _rows([('Número', parts.first), ('Mensagem', body)]),
        link: Uri(scheme: 'sms', path: parts.first));
  }
  switch (uri?.scheme.toLowerCase()) {
    case 'http' || 'https':
      return QrContent('url', 'Link', [('Endereço', raw.trim())], link: uri);
    case 'mailto':
      return QrContent('email', 'Email', [('Para', uri!.path)], link: uri);
    case 'tel':
      return QrContent('tel', 'Telefone', [('Número', uri!.path)], link: uri);
    case 'geo':
      final point = uri!.path.split(';').first;
      return QrContent('geo', 'Localização', [('Coordenadas', point)],
          link: Uri.https('maps.google.com', '/', {'q': point}));
  }
  return QrContent('text', 'Texto', [('Conteúdo', raw)]);
}
