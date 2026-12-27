part of 'entity_value.dart';

class MarkdownEntity extends EntityValue {
  final String language;
  final String code;

  MarkdownEntity._({required this.language, required this.code});

  factory MarkdownEntity({required String markdown}) {
    final (language, code) = _parse(markdown);
    return MarkdownEntity._(language: language, code: code);
  }

  static (String, String) _parse(String markdown) {
    final trimmed = markdown.trim();
    final firstNewline = trimmed.indexOf('\n');
    if (!trimmed.startsWith('```') || firstNewline == -1) {
      return ('', trimmed);
    }
    final language = trimmed.substring(3, firstNewline).trim();
    final withoutOpen = trimmed.substring(firstNewline + 1);
    final code = withoutOpen.endsWith('```')
        ? withoutOpen.substring(0, withoutOpen.length - 3).trimRight()
        : withoutOpen;
    return (language, code);
  }
}
