import 'package:flutter_test/flutter_test.dart';
import 'package:vimdroid/src/decoder/decoder_trie.dart';

void main() {
  test('Space is a first-class leader wedge with init.lua branches', () {
    final DecoderSession session = DecoderSession(DecoderTrie.standard());
    expect(session.choices.map((DecoderNode n) => n.id), contains(' '));
    expect(session.choose(' '), isTrue);
    expect(session.sequence, ' ');
    expect(
      session.choices.map((DecoderNode n) => n.id),
      containsAll(<String>['f', 'y', 'Y', 'p', 'q', 'd', 'r', 'c', 'l']),
    );
  });

  test('leader f branches into telescope pickers', () {
    final DecoderSession session = DecoderSession(DecoderTrie.standard());
    session.choose(' ');
    session.choose('f');
    expect(
      session.choices.map((DecoderNode n) => n.id),
      containsAll(<String>['f', 'g', 'b', 'h']),
    );
    session.choose('f');
    expect(session.emittedKeys, ' ff');
    expect(session.canExecute, isTrue);
  });

  test('leader l branches into VimTeX commands', () {
    final DecoderSession session = DecoderSession(DecoderTrie.standard());
    session.choose(' ');
    session.choose('l');
    expect(
      session.choices.map((DecoderNode n) => n.id),
      containsAll(<String>['l', 'v', 'c', 'e', 't']),
    );
    session.choose('l');
    expect(session.emittedKeys, ' ll');
  });
}
