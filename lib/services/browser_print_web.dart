import 'dart:html' as html;

Future<void> browserPrintText(String title, String text) async {
  final escaped = text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  final win = html.window.open('', '_blank') as html.Window?;
  if (win == null) {
    throw StateError('Popup blocked. Allow popups for Admin, then try again.');
  }
  win.document.write('''
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<title>$title</title>
<style>
  body { font-family: monospace; margin: 24px; color: #111; }
  pre { font-size: 14px; line-height: 1.45; white-space: pre-wrap; }
  @media print { body { margin: 12mm; } }
</style>
</head>
<body><pre>$escaped</pre></body>
</html>
''');
  win.document.close();
  await Future<void>.delayed(const Duration(milliseconds: 300));
  win.focus();
  win.print();
}
