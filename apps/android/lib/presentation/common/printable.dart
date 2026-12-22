import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../domain/services/export_payload.dart';

/// Escapes text for an HTML document.
String htmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

/// A self-contained, printable A4 page. [bodyHtml] must already be escaped.
String printablePage({required String title, required String heading, required String bodyHtml, String lang = 'bn'}) =>
    '''<!DOCTYPE html>
<html lang="$lang"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${htmlEscape(title)}</title>
<style>
@page { size: A4; margin: 18mm; }
body { font-family: "Noto Sans Bengali", "Hind Siliguri", sans-serif; color: #111; line-height: 1.6; max-width: 760px; margin: 24px auto; padding: 0 16px; }
header { text-align: center; border-bottom: 2px solid #222; padding-bottom: 8px; margin-bottom: 16px; }
header h1 { margin: 0; font-size: 22px; }
table { width: 100%; border-collapse: collapse; margin: 12px 0; }
th, td { border: 1px solid #555; padding: 6px 8px; text-align: left; }
th { background: #f0f0f0; }
.meta { display: flex; justify-content: space-between; flex-wrap: wrap; gap: 8px; }
.sign { margin-top: 64px; display: flex; justify-content: flex-end; }
.sign span { border-top: 1px solid #222; padding-top: 4px; min-width: 200px; text-align: center; }
.pre { white-space: pre-wrap; }
</style></head>
<body><header><h1>${htmlEscape(heading)}</h1></header>
$bodyHtml
</body></html>''';

/// Saves [html] as a file and opens the system share sheet, so the page can
/// be printed, saved as PDF from a browser, or sent. Returns false when
/// nothing could be shared.
Future<bool> sharePrintable(AppServices services, {required String filename, required String title, required String html}) async {
  final adapter = await services.exportFileAdapter();
  final path = await adapter.save(ExportPayload(filename: filename, mimeType: 'text/html', content: html));
  return services.shareService.shareFile(path: path, mimeType: 'text/html', title: title);
}

/// Shows a snackbar for the result of [sharePrintable].
void reportShare(BuildContext context, bool shared, {required String failure}) {
  if (!shared) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure)));
}
