import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

class BarcodeFeedback {
  BarcodeFeedback(this._player);

  static final instance = BarcodeFeedback(AudioPlayer());

  final AudioPlayer _player;
  Future<void> _pending = Future<void>.value();

  Future<void> play() => _pending = _pending.then((_) => _playOne());

  Future<void> _playOne() async {
    final completion = StreamIterator(_player.onPlayerComplete);
    try {
      await Future.wait<void>([
        completion.moveNext().then<void>((_) {}),
        _player.play(
          AssetSource('audio/beep-sound.wav'),
          ctx: AudioContextConfig(respectSilence: true).build(),
        ),
      ], eagerError: true)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Audio failures must not hold up future scans.
      try {
        await _player.stop().timeout(const Duration(seconds: 1));
      } catch (_) {}
    } finally {
      await completion.cancel();
    }
  }
}
