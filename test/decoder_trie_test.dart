import 'package:flutter_test/flutter_test.dart';
import 'package:vimdroid/src/decoder/decoder_trie.dart';

void main() {
  late DecoderTrie trie;

  setUp(() {
    trie = DecoderTrie.standard();
  });

  test(': then w then q then ! walks the command-line tree', () {
    final DecoderSession session = DecoderSession(trie);
    expect(session.choose(':'), isTrue);
    expect(session.choices.map((DecoderNode n) => n.id), containsAll(<String>['w', 'q', 'x']));
    expect(session.choose('w'), isTrue);
    expect(session.sequence, ':w');
    expect(session.canExecute, isTrue);
    expect(session.choices.map((DecoderNode n) => n.id), containsAll(<String>['q', '!', 'a']));
    expect(session.choose('q'), isTrue);
    expect(session.sequence, ':wq');
    expect(session.choices.map((DecoderNode n) => n.id), contains('!'));
    expect(session.choose('!'), isTrue);
    expect(session.sequence, ':wq!');
    expect(session.emittedKeys, ':wq!');
    expect(session.confirmKeys(), ':wq!\r');
  });

  test(': then q then ! builds :q!', () {
    final DecoderSession session = DecoderSession(trie);
    session.choose(':');
    session.choose('q');
    expect(session.choices.map((DecoderNode n) => n.id), containsAll(<String>['!', 'a']));
    session.choose('!');
    expect(session.sequence, ':q!');
    expect(session.canExecute, isTrue);
  });

  test('d then i then w builds the inner-word delete', () {
    final DecoderSession session = DecoderSession(trie);
    session.choose('d');
    expect(session.choices.map((DecoderNode n) => n.id), containsAll(<String>['d', 'w', 'i', 'a']));
    session.choose('i');
    expect(session.choices.map((DecoderNode n) => n.id), contains('w'));
    session.choose('w');
    expect(session.sequence, 'diw');
    expect(session.emittedKeys, 'diw');
    expect(session.canExecute, isTrue);
  });

  test('c then w is executable and enters insert', () {
    final DecoderSession session = DecoderSession(trie);
    session.choose('c');
    session.choose('w');
    expect(session.sequence, 'cw');
    expect(session.canExecute, isTrue);
    expect(session.entersInsert, isTrue);
  });

  test('back steps the decoder up one level', () {
    final DecoderSession session = DecoderSession(trie);
    session.choose(':');
    session.choose('w');
    session.choose('q');
    expect(session.back(), isTrue);
    expect(session.sequence, ':w');
    expect(session.emittedKeys, ':w');
  });

  test('ring center clamps inside the viewport', () {
    final OffsetClamp clamped = clampRingCenter(
      focalX: 4,
      focalY: 8,
      viewportWidth: 400,
      viewportHeight: 800,
      radius: 140,
    );
    expect(clamped.dx, 140);
    expect(clamped.dy, 140);

    final OffsetClamp far = clampRingCenter(
      focalX: 399,
      focalY: 799,
      viewportWidth: 400,
      viewportHeight: 800,
      radius: 140,
    );
    expect(far.dx, 260);
    expect(far.dy, 660);
  });
}
