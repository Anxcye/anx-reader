import 'dart:async';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:flutter/material.dart';

enum TtsStateEnum { playing, stopped, paused, continued }

abstract class BaseTts {
  double get volume;
  set volume(double volume);

  double get pitch;
  set pitch(double pitch);

  double get rate;
  set rate(double rate);

  ValueNotifier<TtsStateEnum> get ttsStateNotifier;
  void updateTtsState(TtsStateEnum newState);

  /// Optional callback invoked whenever the active spoken sentence changes
  /// (including chapter changes). Return `false` to stop before speaking
  /// (e.g. when End-of-Chapter sleep timer triggers).
  FutureOr<bool> Function(TtsSentenceDetail detail)? onSentenceActive;

  /// Optional guard invoked right as playback crosses into a new chapter
  /// (before speaking the new chapter's first sentence). Return `false` to
  /// stop cleanly at the chapter boundary.
  FutureOr<bool> Function(TtsSentenceDetail nextChapterFirst)?
      onChapterBoundaryReached;

  /// Optional callback invoked when the engine enters or leaves buffering state.
  void Function(bool isBuffering)? onBufferingChanged;

  /// Optional callback invoked when synthesis or playback fails visibly.
  void Function(String message)? onError;

  Future<void> init(
      Function getCurrentText, Function getNextText, Function getPrevText);

  Future<void> speak({String? content});

  /// Starts speaking directly from a specific CFI anchor in the reader.
  Future<void> speakFromCfi(String cfi) => speak();

  /// Re-anchors speaking to the currently visible page in the reader.
  Future<void> speakFromCurrentView() => speak();

  /// Moves to the next/previous chapter and resumes speaking seamlessly.
  Future<void> nextSection() => next();
  Future<void> prevSection() => prev();

  Future<dynamic> stop();

  Future<void> pause();

  Future<void> resume();

  Future<void> prev();

  Future<void> next();

  Future<void> restart();

  Future<void> dispose();

  bool get isPlaying;

  String? get currentVoiceText;

  Future<List<TtsVoice>> getVoices();
}
