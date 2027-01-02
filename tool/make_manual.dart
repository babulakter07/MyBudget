// Builds docs/manual/MyBudget-manual-{en,bn}.html from the in-app help text and
// the screenshots in docs/manual/images.
//   flutter test tool/make_manual.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_budget/features/help/domain/manual_content.dart';
import 'package:my_budget/features/help/domain/manual_content_bn.dart';

/// Screenshots shown under a topic.
const _images = <String, List<String>>{
  'start': ['home', 'more'],
  'add': ['add'],
  'budget': ['budget'],
  'dashboard': ['home'],
  'ledger': ['ledger'],
  'reports': ['reports'],
  'wallets': ['wallets'],
  'tracker': ['salary-sheets', 'salary-sheet'],
  'loans': ['loans'],
  'dps': ['dps'],
  'fixed_deposits': ['fd'],
  'debts': ['debts'],
  'goals': ['goals'],
  'recurring': ['recurring'],
  'backup': ['backup'],
  'master': ['categories'],
  'help': ['settings'],
};

void main() {
  test('make manual', () {
    for (final bn in [false, true]) {
      final out = StringBuffer()
        ..writeln('<!doctype html><html lang="${bn ? 'bn' : 'en'}"><head>')
        ..writeln('<meta charset="utf-8">')
        ..writeln(
          '<meta name="viewport" content="width=device-width,initial-scale=1">',
        )
        ..writeln(
          '<title>${bn ? 'MyBudget ব্যবহার নির্দেশিকা' : 'MyBudget user manual'}</title>',
        )
        ..writeln('''<style>
body{font-family:'Segoe UI','Nirmala UI',sans-serif;max-width:760px;margin:auto;padding:16px;line-height:1.55;color:#1c2321}
h1,h2{color:#0b6b57}h2{border-bottom:2px solid #cfe5df;padding-bottom:4px;margin-top:32px;break-after:avoid}
.shots{display:flex;gap:12px;flex-wrap:wrap;break-inside:avoid}
.shots img{width:240px;max-width:100%;border:1px solid #ccc;border-radius:12px}
.tip{background:#eef7f4;border-left:4px solid #0b6b57;padding:6px 10px;margin:6px 0}
</style></head><body>''')
        ..writeln(
          '<h1>${bn ? 'MyBudget ব্যবহার নির্দেশিকা' : 'MyBudget user manual'}</h1>',
        )
        ..writeln(
          '<p>${bn ? 'ছবির সব নাম ও টাকার অঙ্ক কাল্পনিক। ছবিগুলো ইংরেজি স্ক্রিনের।' : 'All names and amounts in the pictures are made up.'}</p>',
        )
        ..writeln('<ol>');
      final topics = [
        for (final t in manualTopics)
          (
            id: t.id,
            title: bn ? manualTopicsBn[t.id]!.title : t.title,
            summary: bn ? manualTopicsBn[t.id]!.summary : t.summary,
            steps: bn ? manualTopicsBn[t.id]!.steps : t.steps,
            tips: bn ? manualTopicsBn[t.id]!.tips : t.tips,
          ),
      ];
      String text(String s) => htmlEscape.convert(s);
      for (final t in topics) {
        out.writeln('<li><a href="#${t.id}">${text(t.title)}</a></li>');
      }
      out.writeln('</ol>');
      for (final t in topics) {
        out
          ..writeln('<h2 id="${t.id}">${text(t.title)}</h2>')
          ..writeln('<p>${text(t.summary)}</p><ol>');
        for (final s in t.steps) {
          out.writeln('<li>${text(s)}</li>');
        }
        out.writeln('</ol>');
        for (final tip in t.tips) {
          out.writeln('<div class="tip">${text(tip)}</div>');
        }
        final shots = [
          for (final name in _images[t.id] ?? const <String>[])
            if (File('docs/manual/images/$name.png').existsSync())
              '<img src="images/$name.png" alt="${text(t.title)}">',
        ];
        if (shots.isNotEmpty) {
          out.writeln('<div class="shots">${shots.join()}</div>');
        }
      }
      out.writeln('</body></html>');
      Directory('docs/manual').createSync(recursive: true);
      File('docs/manual/MyBudget-manual-${bn ? 'bn' : 'en'}.html')
          .writeAsStringSync(out.toString());
    }
  });
}
