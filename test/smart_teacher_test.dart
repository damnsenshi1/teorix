import 'package:flutter_test/flutter_test.dart';
import 'package:teorix/models/question.dart';

void main() {
  test('Question parses Smart Teacher fields', () {
    final q = Question.fromJson({
      'id': 'x1',
      'lesson_id': 'l1',
      'category': 'c',
      'text': 'Soru?',
      'options': ['A', 'B', 'C', 'D'],
      'correct_index': 2,
      'explanation': 'Açıklama',
      'rule': 'Kural metni',
      'option_notes': ['a yanlış', 'b yanlış', 'c doğru', 'd yanlış'],
      'tip': 'İpucu',
      'source': 'KTY md. 1',
    });
    expect(q.hasTeacherData, isTrue);
    expect(q.noteFor(2), 'c doğru');
    expect(q.noteFor(9), '');
    expect(q.rule, 'Kural metni');
    expect(q.source, 'KTY md. 1');
  });

  test('Older content without teacher fields still loads', () {
    final q = Question.fromJson({
      'id': 'x2',
      'category': 'c',
      'text': 'Soru?',
      'options': ['A', 'B'],
      'correct_index': 0,
    });
    expect(q.hasTeacherData, isFalse);
    expect(q.noteFor(0), '');
    final t = q.copyWith(rule: 'R');
    expect(t.rule, 'R');
    expect(t.correctIndex, 0);
  });
}
