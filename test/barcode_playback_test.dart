import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kodai/features/billing/presentation/barcode_feedback.dart';

class _Player implements AudioPlayer {
  final completions = StreamController<void>.broadcast();
  final playedPaths = <String>[];

  @override
  Stream<void> get onPlayerComplete => completions.stream;

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {
    playedPaths.add((source as AssetSource).path);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('Rapid scans wait for each beep to finish before starting another',
      () async {
    final player = _Player();
    addTearDown(player.completions.close);
    final feedback = BarcodeFeedback(player);
    final first = feedback.play();
    final second = feedback.play();
    final third = feedback.play();

    await Future<void>.delayed(Duration.zero);
    expect(player.playedPaths, ['audio/beep-sound.wav']);

    player.completions.add(null);
    await first;
    await Future<void>.delayed(Duration.zero);
    expect(player.playedPaths, hasLength(2));

    player.completions.add(null);
    await second;
    await Future<void>.delayed(Duration.zero);
    expect(player.playedPaths, hasLength(3));

    player.completions.add(null);
    await third;
  });
}
