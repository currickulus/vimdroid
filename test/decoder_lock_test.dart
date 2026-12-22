import 'package:flutter_test/flutter_test.dart';
import 'package:vimdroid/src/decoder/decoder_lock.dart';
import 'package:vimdroid/src/decoder/decoder_trie.dart';

void main() {
  late DecoderLock lock;

  setUp(() {
    lock = DecoderLock(DecoderTrie.standard());
  });

  test('wheel 1 starts on : and wheel 2 lists command continuations', () {
    expect(lock.wheels, hasLength(greaterThanOrEqualTo(2)));
    expect(lock.itemAt(0).id, ':');
    expect(
      lock.wheels[1].map((WheelItem item) => item.id),
      containsAll(<String>['w', 'q', 'x', 'e']),
    );
  });

  test('sliding wheel 1 updates wheel 2 options', () {
    expect(lock.slideTo(0, 'd'), isTrue);
    expect(lock.itemAt(0).id, 'd');
    expect(lock.wheels.length, greaterThanOrEqualTo(2));
    expect(
      lock.wheels[1].map((WheelItem item) => item.id),
      containsAll(<String>['d', 'w', 'b', 'e', 'i', 'a']),
    );

    expect(lock.slideTo(0, 'i'), isTrue);
    expect(lock.wheels, hasLength(1));
    expect(lock.preview, 'i  —  Insert before cursor');
    expect(lock.canExecute, isTrue);
    expect(lock.entersInsert, isTrue);
  });

  test('lining up : w q ! builds :wq!', () {
    expect(lock.slideTo(0, ':'), isTrue);
    expect(lock.slideTo(1, 'w'), isTrue);
    expect(
      lock.wheels[2].map((WheelItem item) => item.id),
      containsAll(<String>[kExecuteWheelId, 'q', '!', 'a']),
    );
    expect(lock.slideTo(2, 'q'), isTrue);
    expect(
      lock.wheels[3].map((WheelItem item) => item.id),
      containsAll(<String>[kExecuteWheelId, '!']),
    );
    expect(lock.slideTo(3, '!'), isTrue);
    expect(lock.sequence, ':wq!');
    expect(lock.confirmKeys(), ':wq!\r');
    expect(lock.canExecute, isTrue);
  });

  test('d i w cascades a third drum of text objects', () {
    lock.slideTo(0, 'd');
    lock.slideTo(1, 'i');
    expect(
      lock.wheels[2].map((WheelItem item) => item.id),
      containsAll(<String>['w', '"', "'", '(', 'p']),
    );
    lock.slideTo(2, 'w');
    expect(lock.sequence, 'diw');
    expect(lock.canExecute, isTrue);
  });

  test('leader drums expose telescope and VimTeX keys', () {
    lock.slideTo(0, ' ');
    expect(
      lock.wheels[1].map((WheelItem item) => item.id),
      containsAll(<String>['f', 'l', 'y', 'Y', 'p']),
    );
    lock.slideTo(1, 'f');
    expect(
      lock.wheels[2].map((WheelItem item) => item.id),
      containsAll(<String>[kExecuteWheelId, 'f', 'g', 'b', 'h']),
    );
    lock.slideTo(2, 'f');
    expect(lock.emittedKeys, ' ff');
  });

  test('cw is executable and enters insert', () {
    lock.slideTo(0, 'c');
    lock.slideTo(1, 'w');
    expect(lock.sequence, 'cw');
    expect(lock.canExecute, isTrue);
    expect(lock.entersInsert, isTrue);
  });

  test('applyIndices executes the centered drums, not a neighbor', () {
    lock.slideTo(0, 'i');
    expect(lock.sequence, 'i');
    final int colon = lock.indexOfId(0, ':');
    lock.applyIndices(<int>[colon]);
    expect(lock.itemAt(0).id, ':');
    expect(lock.sequence.startsWith(':'), isTrue);
    expect(isInsertEntryCommand(lock.confirmKeys()), isFalse);
    expect(isInsertEntryCommand('i'), isTrue);
    expect(isInsertEntryCommand('cw'), isTrue);
    expect(isInsertEntryCommand(':wq!'), isFalse);
    expect(isInsertEntryCommand(' dd'), isFalse);
  });

  test('decoder box clamps inside the viewport', () {
    final OffsetClamp clamped = clampBoxCenter(
      focalX: 4,
      focalY: 8,
      viewportWidth: 400,
      viewportHeight: 800,
      boxWidth: 220,
      boxHeight: 228,
    );
    expect(clamped.dx, 110);
    expect(clamped.dy, 114);
  });
}
