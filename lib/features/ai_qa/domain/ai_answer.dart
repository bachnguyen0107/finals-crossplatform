class AiSource {
  const AiSource({
    required this.id,
    required this.title,
  });

  final String id;
  final String title;

  factory AiSource.fromMap(Map<String, dynamic> map) {
    final rawId = (map['id'] as String? ?? '').trim();
    final rawTitle = (map['title'] as String? ?? '').trim();
    return AiSource(
      id: rawId,
      title: rawTitle.isEmpty ? 'Untitled' : rawTitle,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiSource &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title;

  @override
  int get hashCode => Object.hash(id, title);
}

class AiAnswer {
  const AiAnswer({
    required this.answer,
    required this.insufficient,
    required this.sources,
  });

  final String? answer;
  final bool insufficient;
  final List<AiSource> sources;

  factory AiAnswer.fromMap(Map<String, dynamic> map) {
    final insufficient = map['insufficient'] == true;
    final rawAnswer = map['answer'];
    final answerText = rawAnswer is String && rawAnswer.trim().isNotEmpty
        ? rawAnswer.trim()
        : null;

    final parsedSources = _parseSources(map['sources']);

    if (insufficient || answerText == null || parsedSources.isEmpty) {
      return const AiAnswer(
        answer: null,
        insufficient: true,
        sources: [],
      );
    }

    return AiAnswer(
      answer: answerText,
      insufficient: false,
      sources: parsedSources,
    );
  }

  static List<AiSource> _parseSources(dynamic rawSources) {
    if (rawSources is! List) {
      return const <AiSource>[];
    }

    final result = <AiSource>[];
    for (final item in rawSources) {
      if (item is Map) {
        final normalized = <String, dynamic>{};
        item.forEach((key, value) {
          normalized[key.toString()] = value;
        });
        final source = AiSource.fromMap(normalized);
        if (source.id.isNotEmpty) {
          result.add(source);
        }
      }
    }
    return List<AiSource>.unmodifiable(result);
  }
}