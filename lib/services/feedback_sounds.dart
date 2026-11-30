import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Non-critical quiz feedback sounds. Kept behind an interface so widget
/// tests never touch a platform audio plugin.
abstract interface class FeedbackSounds {
  Future<void> prepare();
  Future<void> playCorrect();
  Future<void> playWrong();
}

class SilentFeedbackSounds implements FeedbackSounds {
  const SilentFeedbackSounds();

  @override
  Future<void> prepare() async {}

  @override
  Future<void> playCorrect() async {}

  @override
  Future<void> playWrong() async {}
}

/// Two preloaded players keep the correct/wrong clips ready so a tap does not
/// pay for asset decoding. Audio is optional: failures are logged and never
/// interrupt answering.
class AssetFeedbackSounds implements FeedbackSounds {
  AssetFeedbackSounds({this.volume = 0.8});

  static const _correctAsset = 'audio/correct.wav';
  static const _wrongAsset = 'audio/wrong.wav';

  final double volume;
  AudioPlayer? _correct;
  AudioPlayer? _wrong;
  Future<void>? _preparing;

  @override
  Future<void> prepare() => _preparing ??= _prepare();

  Future<void> _prepare() async {
    try {
      final correct = _correct ??= AudioPlayer(playerId: 'mindscroll-correct');
      final wrong = _wrong ??= AudioPlayer(playerId: 'mindscroll-wrong');
      await Future.wait([
        _configure(correct, _correctAsset),
        _configure(wrong, _wrongAsset),
      ]);
    } catch (error) {
      debugPrint('Quiz sound unavailable: $error');
    }
  }

  Future<void> _configure(AudioPlayer player, String asset) async {
    await player.setPlayerMode(PlayerMode.lowLatency);
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setVolume(volume);
    await player.setSource(AssetSource(asset));
  }

  Future<void> _play({required bool correct}) async {
    await prepare();
    final player = correct ? _correct : _wrong;
    if (player == null) return;
    try {
      await player.stop(); // stop resets to the start of the clip
      await player.resume();
    } catch (error) {
      debugPrint('Could not play quiz sound: $error');
    }
  }

  @override
  Future<void> playCorrect() => _play(correct: true);

  @override
  Future<void> playWrong() => _play(correct: false);
}
