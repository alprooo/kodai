import 'package:audioplayers/audioplayers.dart';

class BarcodeFeedback {
  static Future<AudioPool>? _pool;

  static Future<void> play() async {
    try {
      final pool = await (_pool ??= AudioPool.create(
        source: AssetSource('audio/barcode-beep.wav'),
        audioContext: AudioContextConfig(respectSilence: true).build(),
        maxPlayers: 2,
      ));
      await pool.start();
    } catch (_) {
      // Sound may be unavailable or blocked by browser autoplay rules.
      // The scan has already succeeded and needs no retry.
    }
  }
}
