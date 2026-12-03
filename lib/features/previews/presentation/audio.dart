import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:mechanix_files/features/previews/presentation/time_bubble.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';

import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';

class AudioPreview extends StatefulWidget {
  final String filePath;
  final FileExplorerPageState? state;

  const AudioPreview({super.key, required this.filePath, this.state});

  @override
  State<AudioPreview> createState() => _AudioPreviewState();
}

class _AudioPreviewState extends State<AudioPreview> {
  final AudioPlayer _player = AudioPlayer();

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  bool _isPlaying = false;
  bool _showControls = true;

  double _volume = 1.0;
  double _previousVolume = 1.0;
  bool _isMuted = false;

  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _stateSub;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initAudio();
  }

  Future<void> _initAudio() async {
    try {
      await _player.setSource(DeviceFileSource(widget.filePath));
      await _player.setVolume(_volume);

      _durSub = _player.onDurationChanged.listen((d) {
        if (!mounted) return;
        setState(() => _duration = d);
      });

      _posSub = _player.onPositionChanged.listen((p) {
        if (!mounted) return;
        setState(() => _position = p);
      });

      _stateSub = _player.onPlayerStateChanged.listen((s) {
        if (!mounted) return;
        setState(() => _isPlaying = s == PlayerState.playing);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hasError = true;
      });
    }
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  String _format(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final m = two(d.inMinutes.remainder(60));
    final s = two(d.inSeconds.remainder(60));
    return "$m:$s";
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: buildPreviewAppBar(
        context: context,
        path: widget.filePath,
        state: widget.state,
        rootContext: context,
      ),

      body: GestureDetector(
        onTap: () {
          setState(() => _showControls = !_showControls);
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: Image.asset(
                FileIcons.musicNote,
                color: colorScheme.onSurfaceVariant,
              ),
            ),

            AnimatedOpacity(
              opacity: _showControls ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                color: colorScheme.scrim.withValues(alpha: 0.38),
              ),
            ),

            AnimatedOpacity(
              opacity: _showControls ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: GestureDetector(
                onTap: () async {
                  setState(() {
                    _isPlaying
                        ? _player.pause()
                        : _player.play(DeviceFileSource(widget.filePath));
                  });
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: colorScheme.scrim.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(40),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: Icon(
                    _isPlaying ? Icons.pause : Icons.play_arrow,
                    color: colorScheme.onSurface,
                    size: 48,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),

      /// BOTTOM BAR
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(8),
            topRight: Radius.circular(8),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            /// SEEK + CONTROLS
            Stack(
              clipBehavior: Clip.none,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      MechanixIconButton.standard(
                        type: IconButtonType.rounded,
                        icon: Icon(
                          _isPlaying ? Icons.pause : Icons.play_arrow,
                        ),
                        onPressed: () {
                          setState(() {
                            _isPlaying
                                ? _player.pause()
                                : _player.play(
                                  DeviceFileSource(widget.filePath),
                                );
                          });
                        },
                      ),

                      const SizedBox(width: 14),

                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final durationMs =
                                _duration.inMilliseconds.toDouble();
                            final positionMs =
                                _position.inMilliseconds.toDouble();

                            final sliderMax =
                                durationMs <= 0 ? 1.0 : durationMs;

                            final sliderValue = positionMs.clamp(
                              0.0,
                              sliderMax,
                            );

                            return MechanixSlider(
                              min: 0.0,
                              max: sliderMax,
                              value: sliderValue,
                              showValueLabel: false,
                              onChanged: (v) {
                                _player.seek(Duration(milliseconds: v.toInt()));
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 14),

                      MechanixIconButton.standard(
                        type: IconButtonType.rounded,
                        icon: Icon(
                          _isMuted ? Icons.volume_off : Icons.volume_up,
                        ),
                        onPressed: () async {
                          setState(() {
                            _isMuted = !_isMuted;
                          });

                          if (_isMuted) {
                            // store current volume before muting
                            _previousVolume = _volume;
                            _volume = 0.0;
                          } else {
                            // restore previous volume
                            _volume = _previousVolume;
                          }

                          await _player.setVolume(_volume);
                        },
                      ),
                    ],
                  ),
                ),

                /// TIME BUBBLE
                Positioned(
                  top: -36,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: TimeBubble(
                      text: "${_format(_position)} / ${_format(_duration)}",
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
