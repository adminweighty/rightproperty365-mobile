/// The frequently asked questions, as the website publishes them at /faq.
///
/// `assets/faq/faq.json` is generated from the website's `src/lib/faq.ts`
/// (see the README: "Questions and answers"), so both say the same thing.
/// An answer is paragraphs and short lists of plain text and links.
library;

import 'dart:convert';

/// A run of text, or a link when [href] is set.
typedef FaqInline = ({String text, String? href});

class FaqBlock {
  const FaqBlock.paragraph(this.content) : items = const [];
  const FaqBlock.list(this.items) : content = const [];

  final List<FaqInline> content;

  /// Set for a list: each item is a run of inlines.
  final List<List<FaqInline>> items;

  bool get isList => items.isNotEmpty;

  Iterable<FaqInline> get _all => isList ? items.expand((i) => i) : content;

  /// The links of the block, in reading order, each once.
  List<FaqInline> get links {
    final seen = <String>{};
    return [
      for (final i in _all)
        if (i.href != null && seen.add('${i.text}|${i.href}')) i,
    ];
  }

  String get text => isList
      ? items.map((i) => i.map((x) => x.text).join()).join(' ')
      : content.map((x) => x.text).join();
}

class Faq {
  const Faq({required this.id, required this.question, required this.answer});

  /// Its address on the website: `/faq#id`.
  final String id;
  final String question;
  final List<FaqBlock> answer;

  bool matches(String words) {
    final hay = '$question ${answer.map((b) => b.text).join(' ')}'
        .toLowerCase();
    return words
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .every(hay.contains);
  }
}

typedef FaqCategory = ({String id, String title, List<Faq> questions});

List<FaqInline> _inlines(Object? raw) => [
  for (final i in (raw as List?) ?? const [])
    if (i is String)
      (text: i, href: null)
    else if (i is Map)
      (text: '${i['text'] ?? ''}', href: i['href'] as String?),
];

/// Reads the asset. Blocks the app cannot show (the links to the app
/// stores: the reader already has the app) are left out.
List<FaqCategory> parseFaq(String source) {
  final root = jsonDecode(source) as Map<String, dynamic>;
  return [
    for (final c in (root['categories'] as List?) ?? const [])
      if (c is Map<String, dynamic>)
        (
          id: c['id'] as String? ?? '',
          title: c['title'] as String? ?? '',
          questions: [
            for (final q in (c['questions'] as List?) ?? const [])
              if (q is Map<String, dynamic>)
                Faq(
                  id: q['id'] as String? ?? '',
                  question: q['question'] as String? ?? '',
                  answer: [
                    for (final b in (q['answer'] as List?) ?? const [])
                      if (b is Map && b['type'] == 'paragraph')
                        FaqBlock.paragraph(_inlines(b['content']))
                      else if (b is Map && b['type'] == 'list')
                        FaqBlock.list([
                          for (final item in (b['items'] as List?) ?? const [])
                            _inlines(item),
                        ]),
                  ],
                ),
          ],
        ),
  ];
}
