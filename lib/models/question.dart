class Question {
  final String id;
  final String lessonId;
  final String category;
  final String text;
  final List<String> options;
  final int correctIndex;
  final String explanation;
  final String difficulty;
  final List<String> tags;
  final String? visualKey;
  final int penaltyPoints;

  // Smart Teacher data (all optional; older content packs simply omit them).
  /// The traffic rule the question is based on, in one or two sentences.
  final String rule;
  /// One note per option: why it is correct or why it is wrong.
  final List<String> optionNotes;
  /// A short memory tip specific to this question.
  final String tip;
  /// Official reference (law article, handbook section).
  final String source;

  const Question({
    required this.id,
    required this.lessonId,
    required this.category,
    required this.text,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    required this.difficulty,
    required this.tags,
    this.visualKey,
    this.penaltyPoints = 2,
    this.rule = '',
    this.optionNotes = const [],
    this.tip = '',
    this.source = '',
  });

  bool get hasTeacherData => rule.isNotEmpty || optionNotes.length == options.length;

  /// Note for option [i], or empty when the content has none.
  String noteFor(int i) => i >= 0 && i < optionNotes.length ? optionNotes[i] : '';

  Question copyWith({
    String? text,
    List<String>? options,
    String? explanation,
    String? rule,
    List<String>? optionNotes,
    String? tip,
  }) =>
      Question(
        id: id,
        lessonId: lessonId,
        category: category,
        text: text ?? this.text,
        options: options ?? this.options,
        correctIndex: correctIndex,
        explanation: explanation ?? this.explanation,
        difficulty: difficulty,
        tags: tags,
        visualKey: visualKey,
        penaltyPoints: penaltyPoints,
        rule: rule ?? this.rule,
        optionNotes: optionNotes ?? this.optionNotes,
        tip: tip ?? this.tip,
        source: source,
      );

  factory Question.fromJson(Map<String, dynamic> json) => Question(
        id: json['id'] as String,
        lessonId: (json['lesson_id'] ?? '') as String,
        category: json['category'] as String,
        text: json['text'] as String,
        options: List<String>.from(json['options'] as List),
        correctIndex: (json['correct_index'] as num).toInt(),
        explanation: (json['explanation'] ?? '') as String,
        difficulty: (json['difficulty'] ?? 'medium') as String,
        tags: List<String>.from(json['tags'] as List? ?? const []),
        visualKey: json['visual_key'] as String?,
        penaltyPoints: (json['penalty_points'] as num?)?.toInt() ?? 2,
        rule: (json['rule'] ?? '') as String,
        optionNotes: List<String>.from(json['option_notes'] as List? ?? const []),
        tip: (json['tip'] ?? '') as String,
        source: (json['source'] ?? '') as String,
      );
}
