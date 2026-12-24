import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../application/sale/sale_service.dart';
import '../../l10n/app_text.dart';
import '../common/ui_kit.dart';

/// Returns the 11-character YouTube video id for a watch, short, embed,
/// live or youtu.be link, or null for anything else (for example a Google
/// Drive link). Only https links on YouTube's own hosts count.
String? youtubeVideoId(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.scheme != 'https') return null;
  final host = uri.host.toLowerCase();
  final idPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');
  String? candidate;
  if (host == 'youtu.be') {
    candidate = uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
  } else if (const {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'youtube-nocookie.com',
    'www.youtube-nocookie.com',
  }.contains(host)) {
    final segments = uri.pathSegments;
    if (segments.isNotEmpty && segments.first == 'watch') {
      candidate = uri.queryParameters['v'];
    } else if (segments.length >= 2 && const {'embed', 'shorts', 'live', 'v'}.contains(segments.first)) {
      candidate = segments[1];
    }
  }
  return candidate != null && idPattern.hasMatch(candidate) ? candidate : null;
}

/// Builds the embedded player for a YouTube video id.
typedef VideoEmbedBuilder = Widget Function(String videoId, AppLocale locale);

/// Opens a link outside the app; returns false when nothing could open it.
typedef LinkOpener = Future<bool> Function(Uri uri);

/// Seams for tests: a real web view cannot run in a widget test, and opening
/// a link would leave the test.
class LessonMedia {
  const LessonMedia._();

  static VideoEmbedBuilder embedBuilder = (id, locale) => YoutubeLessonPlayer(videoId: id, locale: locale);

  static LinkOpener openLink = (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

  static void resetForTests() {
    embedBuilder = (id, locale) => YoutubeLessonPlayer(videoId: id, locale: locale);
    openLink = (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// A lesson's video: YouTube plays inside the app; any other link (such as
/// Google Drive) opens in the app that handles it.
class LessonVideo extends StatelessWidget {
  const LessonVideo({super.key, required this.url, required this.locale});

  final String url;
  final AppLocale locale;

  @override
  Widget build(BuildContext context) {
    final id = youtubeVideoId(url);
    if (id != null) return LessonMedia.embedBuilder(id, locale);
    return LessonLinkCard(
      url: url,
      locale: locale,
      icon: Icons.play_circle_outline,
      titleKey: 'video_lesson',
      actionKey: 'open_video',
    );
  }
}

/// A card with one button that opens [url] outside the app.
class LessonLinkCard extends StatelessWidget {
  const LessonLinkCard({
    super.key,
    required this.url,
    required this.locale,
    required this.icon,
    required this.titleKey,
    required this.actionKey,
  });

  final String url;
  final AppLocale locale;
  final IconData icon;
  final String titleKey;
  final String actionKey;

  Future<void> _open(BuildContext context) async {
    final uri = Uri.tryParse(url.trim());
    var opened = false;
    if (uri != null && uri.scheme == 'https') {
      try {
        opened = await LessonMedia.openLink(uri);
      } catch (_) {
        opened = false;
      }
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppText.get(locale, 'link_open_failed'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          children: [
            Icon(icon, size: 32),
            const SizedBox(width: Space.md),
            Expanded(child: Text(AppText.get(locale, titleKey), style: Theme.of(context).textTheme.titleMedium)),
            FilledButton.tonalIcon(
              onPressed: () => _open(context),
              icon: const Icon(Icons.open_in_new),
              label: Text(AppText.get(locale, actionKey)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Plays one YouTube video inside the app with Songjog's own controls:
/// play and pause, seek, volume and mute. The player itself does not take
/// touches, so viewers stay in the lesson, and nothing plays after the video
/// ends. YouTube's small logo stays visible, as YouTube's rules require.
class YoutubeLessonPlayer extends StatefulWidget {
  const YoutubeLessonPlayer({super.key, required this.videoId, required this.locale});

  final String videoId;
  final AppLocale locale;

  @override
  State<YoutubeLessonPlayer> createState() => _YoutubeLessonPlayerState();
}

class _YoutubeLessonPlayerState extends State<YoutubeLessonPlayer> {
  late final YoutubePlayerController _controller;
  StreamSubscription<YoutubePlayerValue>? _valueSub;
  StreamSubscription<YoutubeVideoState>? _stateSub;
  PlayerState _state = PlayerState.unknown;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double? _dragSeconds;
  double _volume = 100;
  bool _muted = false;

  String t(String key) => AppText.get(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      params: YoutubePlayerParams(
        showControls: false,
        showFullscreenButton: false,
        strictRelatedVideos: true,
        showVideoAnnotations: false,
        enableKeyboard: false,
        pointerEvents: PointerEvents.none,
        interfaceLanguage: widget.locale == AppLocale.bangla ? 'bn' : 'en',
        captionLanguage: widget.locale == AppLocale.bangla ? 'bn' : 'en',
      ),
    );
    _valueSub = _controller.stream.listen((value) async {
      if (!mounted) return;
      setState(() {
        _state = value.playerState;
      });
      if (_duration == Duration.zero && value.playerState == PlayerState.playing) {
        final seconds = await _controller.duration;
        if (mounted) {
          setState(() {
            _duration = Duration(milliseconds: (seconds * 1000).round());
          });
        }
      }
    });
    _stateSub = _controller.videoStateStream.listen((state) {
      if (!mounted || _dragSeconds != null) return;
      setState(() {
        _position = state.position;
      });
    });
  }

  @override
  void dispose() {
    _valueSub?.cancel();
    _stateSub?.cancel();
    _controller.close();
    super.dispose();
  }

  bool get _playing => _state == PlayerState.playing || _state == PlayerState.buffering;
  bool get _ended => _state == PlayerState.ended;

  Future<void> _togglePlay() async {
    if (_ended) {
      await _controller.seekTo(seconds: 0, allowSeekAhead: true);
      await _controller.playVideo();
    } else if (_playing) {
      await _controller.pauseVideo();
    } else {
      await _controller.playVideo();
    }
  }

  Future<void> _skip(int seconds) async {
    final target = (_position.inMilliseconds / 1000 + seconds).clamp(0, _maxSeconds).toDouble();
    await _controller.seekTo(seconds: target, allowSeekAhead: true);
  }

  double get _maxSeconds => _duration == Duration.zero ? 1 : _duration.inMilliseconds / 1000;

  Future<void> _toggleMute() async {
    if (_muted) {
      await _controller.unMute();
    } else {
      await _controller.mute();
    }
    if (mounted) {
      setState(() {
        _muted = !_muted;
      });
    }
  }

  static String _clock(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  String _localDigits(String text) =>
      widget.locale == AppLocale.bangla ? toBanglaDigits(text) : text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shown = _dragSeconds ?? (_position.inMilliseconds / 1000).clamp(0, _maxSeconds).toDouble();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              IgnorePointer(
                child: YoutubePlayer(controller: _controller, aspectRatio: 16 / 9),
              ),
              if (_ended)
                Positioned.fill(
                  child: ColoredBox(
                    color: scheme.surface,
                    child: Center(
                      child: FilledButton.icon(
                        onPressed: _togglePlay,
                        icon: const Icon(Icons.replay),
                        label: Text(t('video_replay')),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
            child: Row(
              children: [
                Text(_localDigits(_clock(Duration(milliseconds: (shown * 1000).round())))),
                Expanded(
                  child: Slider(
                    value: shown,
                    max: _maxSeconds,
                    semanticFormatterCallback: (value) =>
                        _localDigits(_clock(Duration(milliseconds: (value * 1000).round()))),
                    onChanged: _duration == Duration.zero
                        ? null
                        : (value) => setState(() {
                              _dragSeconds = value;
                            }),
                    onChangeEnd: (value) async {
                      await _controller.seekTo(seconds: value, allowSeekAhead: true);
                      if (mounted) {
                        setState(() {
                          _dragSeconds = null;
                          _position = Duration(milliseconds: (value * 1000).round());
                        });
                      }
                    },
                  ),
                ),
                Text(_localDigits(_clock(_duration))),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.sm),
            child: Row(
              children: [
                IconButton(
                  tooltip: t('video_back_10'),
                  onPressed: () => _skip(-10),
                  icon: const Icon(Icons.replay_10),
                ),
                IconButton.filled(
                  tooltip: _playing ? t('video_pause') : t('video_play'),
                  onPressed: _togglePlay,
                  icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                ),
                IconButton(
                  tooltip: t('video_forward_10'),
                  onPressed: () => _skip(10),
                  icon: const Icon(Icons.forward_10),
                ),
                const Spacer(),
                IconButton(
                  tooltip: _muted ? t('video_unmute') : t('video_mute'),
                  onPressed: _toggleMute,
                  icon: Icon(_muted || _volume == 0 ? Icons.volume_off : Icons.volume_up),
                ),
                SizedBox(
                  width: 112,
                  child: Slider(
                    value: _volume,
                    max: 100,
                    semanticFormatterCallback: (value) => '${t('video_volume')} ${_localDigits('${value.round()}')}',
                    onChanged: (value) => setState(() {
                      _volume = value;
                    }),
                    onChangeEnd: (value) => _controller.setVolume(value.round()),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
