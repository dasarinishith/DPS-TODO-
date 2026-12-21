import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../models/task.dart';
import '../services/voice_task_parser.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';
import 'add_task_sheet.dart';

/// Singleton wrapper around [SpeechToText] (the plugin recommends a single
/// instance per app session).
class VoiceInputService {
  VoiceInputService._();
  static final VoiceInputService instance = VoiceInputService._();

  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;
  bool _available = false;
  bool _permissionDenied = false;
  String? _preferredLocaleId;

  bool get isListening => _speech.isListening;
  bool get isAvailable => _available;
  bool get permissionDenied => _permissionDenied;

  /// Returns true on platforms supported by `speech_to_text`.
  bool get isPlatformSupported {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows;
  }

  /// Checks whether speech recognition is available on this device without
  /// forcing the microphone UI to stay open.
  Future<bool> checkAvailability() async {
    if (!isPlatformSupported) return false;
    if (_initialized) return _available;
    try {
      _available = await _speech.initialize(
        onStatus: _onStatus,
        onError: _onError,
      );
      _initialized = true;
      _permissionDenied = !_available && !(await _speech.hasPermission);
      if (_available) {
        await _resolveLocale();
      }
      return _available;
    } catch (_) {
      _initialized = true;
      _available = false;
      return false;
    }
  }

  void Function(String status)? _activeStatusListener;
  void Function(SpeechRecognitionError error)? _activeErrorListener;

  void _onStatus(String status) {
    _activeStatusListener?.call(status);
  }

  void _onError(SpeechRecognitionError error) {
    _activeErrorListener?.call(error);
  }

  Future<void> _resolveLocale() async {
    try {
      final locales = await _speech.locales();
      LocaleName? match;
      for (final loc in locales) {
        final normalized = loc.localeId.toLowerCase().replaceAll('-', '_');
        if (normalized == 'en_in') {
          match = loc;
          break;
        }
      }
      if (match != null) {
        _preferredLocaleId = match.localeId;
      } else {
        final system = await _speech.systemLocale();
        _preferredLocaleId = system?.localeId;
      }
    } catch (_) {
      _preferredLocaleId = null;
    }
  }

  Future<bool> startListening({
    required void Function(SpeechRecognitionResult result) onResult,
    required void Function(String status) onStatus,
    required void Function(SpeechRecognitionError error) onError,
  }) async {
    _activeStatusListener = onStatus;
    _activeErrorListener = onError;

    if (!_initialized) {
      await checkAvailability();
    }
    if (!_available) return false;

    try {
      await _speech.listen(
        onResult: onResult,
        listenOptions: SpeechListenOptions(
          localeId: _preferredLocaleId,
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 4),
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.confirmation,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stop() async {
    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
    } catch (_) {}
  }

  Future<void> cancel() async {
    try {
      await _speech.cancel();
    } catch (_) {}
    _activeStatusListener = null;
    _activeErrorListener = null;
  }

  void detachListeners() {
    _activeStatusListener = null;
    _activeErrorListener = null;
  }
}

/// Opens the voice capture sheet, parses the transcript using
/// [VoiceTaskParser], and opens the New Task sheet pre-filled for confirmation.
/// Never saves a task automatically.
Future<void> showVoiceTaskCapture({
  required BuildContext context,
  required TaskStore store,
}) async {
  final isWide = MediaQuery.sizeOf(context).width >= 640;

  final Future<String?> captureFuture = isWide
      ? showDialog<String>(
          context: context,
          barrierDismissible: true,
          builder: (ctx) => Dialog(
            backgroundColor: ctx.clrSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: const _VoiceCaptureBody(showHandle: false),
            ),
          ),
        )
      : showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: 0.42),
          builder: (ctx) => Container(
            decoration: BoxDecoration(
              color: ctx.clrSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
            ),
            child: const _VoiceCaptureBody(showHandle: true),
          ),
        );

  final transcript = await captureFuture;

  if (transcript == null || transcript.trim().isEmpty || !context.mounted) {
    return;
  }

  final parsed = VoiceTaskParser.parse(
    transcript,
    now: store.now,
    defaultPriority: store.defaultPriority,
    defaultCategory: store.defaultCategory,
    defaultReminder: TaskReminder.none,
  );

  await showTaskEditor(
    context: context,
    store: store,
    prefilledTask: parsed,
  );
}

class _VoiceCaptureBody extends StatefulWidget {
  const _VoiceCaptureBody({required this.showHandle});
  final bool showHandle;

  @override
  State<_VoiceCaptureBody> createState() => _VoiceCaptureBodyState();
}

class _VoiceCaptureBodyState extends State<_VoiceCaptureBody> {
  final _service = VoiceInputService.instance;

  bool _listening = false;
  bool _starting = true;
  bool _completed = false;
  String _transcript = '';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _beginListening();
  }

  @override
  void dispose() {
    _service.detachListeners();
    _service.cancel();
    super.dispose();
  }

  Future<void> _beginListening() async {
    setState(() {
      _starting = true;
      _listening = false;
      _errorMessage = null;
      _transcript = '';
    });

    if (!_service.isPlatformSupported) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _errorMessage = 'Voice input is not supported on this platform.';
      });
      return;
    }

    final ok = await _service.startListening(
      onResult: (result) {
        if (!mounted) return;
        setState(() {
          _transcript = result.recognizedWords.trim();
        });
        if (result.finalResult && _transcript.isNotEmpty && !_completed) {
          _finishWithTranscript();
        }
      },
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'listening') {
          setState(() {
            _starting = false;
            _listening = true;
          });
        } else if (status == 'notListening' || status == 'done') {
          setState(() {
            _starting = false;
            _listening = false;
          });
          if (_transcript.isEmpty && _errorMessage == null && status == 'done') {
            setState(() {
              _errorMessage = 'No speech detected. Tap Retry and try again.';
            });
          }
        }
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _starting = false;
          _listening = false;
          _errorMessage = _friendlyError(error.errorMsg);
        });
      },
    );

    if (!mounted) return;
    if (!ok) {
      setState(() {
        _starting = false;
        _listening = false;
        _errorMessage = _service.permissionDenied
            ? 'Microphone permission was denied. Enable it in device Settings.'
            : 'Speech recognition is unavailable on this device.';
      });
    } else {
      setState(() {
        _starting = false;
        _listening = true;
      });
    }
  }

  String _friendlyError(String raw) {
    final code = raw.toLowerCase();
    if (code.contains('permission') || code.contains('not_allowed')) {
      return 'Microphone permission was denied. Enable it in device Settings.';
    }
    if (code.contains('network') || code.contains('server')) {
      return 'No network connection for speech recognition. Check your connection and retry.';
    }
    if (code.contains('no_match') ||
        code.contains('timeout') ||
        code.contains('no_speech')) {
      return 'No speech detected. Tap Retry and speak clearly.';
    }
    if (code.contains('not_available') || code.contains('unsupported')) {
      return 'Speech recognition is not supported on this device.';
    }
    return 'Could not recognize speech ($raw). Please try again.';
  }

  Future<void> _stopListening() async {
    await _service.stop();
    if (!mounted) return;
    setState(() => _listening = false);
    if (_transcript.isNotEmpty && !_completed) {
      _finishWithTranscript();
    } else if (_transcript.isEmpty) {
      setState(() {
        _errorMessage = 'No speech detected. Tap Retry and try again.';
      });
    }
  }

  void _finishWithTranscript() {
    if (_completed) return;
    _completed = true;
    _service.detachListeners();
    Navigator.of(context).pop(_transcript);
  }

  @override
  Widget build(BuildContext context) {
    final hasError = _errorMessage != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        widget.showHandle ? 10 : 22,
        22,
        MediaQuery.paddingOf(context).bottom + 22,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showHandle)
            Container(
              width: 44,
              height: 4,
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(
                color: context.clrBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

          Row(
            children: [
              Expanded(
                child: Text(
                  'Voice Task',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                ),
              ),
              Material(
                color: context.clrSurfaceSubtle,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).pop(),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: context.clrTextPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // Mic indicator
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: hasError
                  ? context.clrDangerSoft
                  : (_listening
                      ? context.clrPrimary
                      : context.clrPrimarySoft),
              shape: BoxShape.circle,
              boxShadow: _listening
                  ? [
                      BoxShadow(
                        color: context.clrPrimary.withValues(alpha: 0.28),
                        blurRadius: 20,
                        spreadRadius: 4,
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              hasError ? Icons.mic_off_rounded : Icons.mic_rounded,
              size: 36,
              color: hasError
                  ? context.clrDanger
                  : (_listening ? Colors.white : context.clrPrimary),
            ),
          ),
          const SizedBox(height: 16),

          Text(
            hasError
                ? _errorMessage!
                : (_starting
                    ? 'Starting microphone…'
                    : (_listening
                        ? 'Listening… speak your task'
                        : 'Tap Use to review your task')),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: hasError ? FontWeight.w500 : FontWeight.w400,
              color: hasError
                  ? context.clrDanger
                  : context.clrTextSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),

          // Live transcript box
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 72),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.clrSurfaceSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.clrBorder),
            ),
            child: Text(
              _transcript.isEmpty
                  ? 'e.g. "Submit report tomorrow at 5 pm high priority business"'
                  : _transcript,
              style: TextStyle(
                fontSize: 15,
                fontWeight:
                    _transcript.isEmpty ? FontWeight.w400 : FontWeight.w600,
                color: _transcript.isEmpty
                    ? context.clrTextMuted
                    : context.clrTextPrimary,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Action buttons: Cancel, Retry, Stop / Use
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              if (_listening)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _stopListening,
                    style: FilledButton.styleFrom(
                      backgroundColor: context.clrPrimary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.stop_rounded, size: 20),
                    label: const Text('Stop'),
                  ),
                )
              else ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _beginListening,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                ),
                if (_transcript.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _finishWithTranscript,
                      style: FilledButton.styleFrom(
                        backgroundColor: context.clrPrimary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Use'),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ],
      ),
    );
  }
}
