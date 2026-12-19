import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:on_audio_query/on_audio_query.dart';

void main() => runApp(const LocalMusicApp());

class LocalMusicApp extends StatelessWidget {
  const LocalMusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFB69CFF);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Nada',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF101014),
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
          surface: const Color(0xFF19191F),
        ),
        useMaterial3: true,
      ),
      home: const MusicHomePage(),
    );
  }
}

class Track {
  const Track({required this.uri, required this.name});
  final String uri;
  final String name;
}

class MusicHomePage extends StatefulWidget {
  const MusicHomePage({super.key});

  @override
  State<MusicHomePage> createState() => _MusicHomePageState();
}

class _MusicHomePageState extends State<MusicHomePage> {
  final AudioPlayer _player = AudioPlayer();
  final OnAudioQuery _audioQuery = OnAudioQuery();
  bool _permissionGranted = false;
  final List<Track> _tracks = [];
  int _currentIndex = 0;
  bool _shuffle = false;
  LoopMode _loopMode = LoopMode.off;
  String _query = '';
  bool _busy = false;

  Track? get _current => _tracks.isEmpty ? null : _tracks[_currentIndex];

  @override
  void initState() {
    super.initState();
    _requestPermissionAndLoad();
  }

  Future<void> _requestPermissionAndLoad() async {
    try {
      var granted = await _audioQuery.permissionsStatus();
      if (!granted) granted = await _audioQuery.permissionsRequest();
      if (!mounted) return;
      setState(() => _permissionGranted = granted);
      if (!granted) {
        _message('Izin akses musik belum diberikan. Tekan tombol Izinkan akses musik.');
        return;
      }
      final songs = await _audioQuery.querySongs();
      final loaded = songs
          .where((song) => song.uri != null && song.uri!.isNotEmpty)
          .map((song) => Track(uri: song.uri!, name: song.title))
          .toList();
      if (!mounted) return;
      setState(() {
        _tracks
          ..clear()
          ..addAll(loaded);
      });
      if (loaded.isNotEmpty) _message('${loaded.length} lagu ditemukan.');
    } catch (e) {
      _message('Tidak dapat memuat perpustakaan musik: $e');
    }
  }

  List<int> get _visibleIndices => List.generate(_tracks.length, (i) => i)
      .where((i) => _tracks[i].name.toLowerCase().contains(_query.toLowerCase()))
      .toList();

  Future<void> _pickMusic() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: true,
        withData: false,
      );
      if (result == null) return;
      final added = result.files
          .where((f) => f.path != null)
          .map((f) => Track(uri: Uri.file(f.path!).toString(), name: f.name))
          .toList();
      if (added.isEmpty) return;
      final existing = _tracks.map((t) => t.uri).toSet();
      final unique = added.where((t) => !existing.contains(t.uri)).toList();
      setState(() => _tracks.addAll(unique));
      if (_tracks.length == unique.length) {
        await _playAt(0);
      }
    } catch (e) {
      _message('Tidak dapat membuka file: $e');
    }
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    setState(() {
      _currentIndex = index;
      _busy = true;
    });
    try {
      await _player.setAudioSource(AudioSource.uri(Uri.parse(_tracks[index].uri)));
      await _player.play();
    } catch (e) {
      _message('File tidak dapat diputar. Coba format audio lain.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePlay() async {
    if (_tracks.isEmpty) {
      await _pickMusic();
      return;
    }
    if (_player.playing) {
      await _player.pause();
    } else if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
      await _player.play();
    } else {
      await _player.play();
    }
  }

  Future<void> _next() async {
    if (_tracks.isEmpty) return;
    final next = _shuffle
        ? (_tracks.length == 1
            ? _currentIndex
            : (_currentIndex +
                    1 +
                    DateTime.now().millisecond % (_tracks.length - 1)) %
                _tracks.length)
        : (_currentIndex + 1) % _tracks.length;
    await _playAt(next);
  }

  Future<void> _previous() async {
    if (_tracks.isEmpty) return;
    if (_player.position.inSeconds > 3) {
      await _player.seek(Duration.zero);
      return;
    }
    await _playAt((_currentIndex - 1 + _tracks.length) % _tracks.length);
  }

  void _cycleRepeat() {
    setState(() {
      _loopMode = switch (_loopMode) {
        LoopMode.off => LoopMode.all,
        LoopMode.all => LoopMode.one,
        LoopMode.one => LoopMode.off,
      };
    });
    _player.setLoopMode(_loopMode);
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _time(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.graphic_eq_rounded, color: Color(0xFFB69CFF)),
          SizedBox(width: 10),
          Text('NADA',
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 2)),
        ]),
        actions: [
          IconButton(
              onPressed: _requestPermissionAndLoad,
              tooltip: 'Muat ulang perpustakaan musik',
              icon: const Icon(Icons.add_rounded)),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Cari lagu di daftar...',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: const Color(0xFF1B1B22),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: _tracks.isEmpty
                ? _emptyState()
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    itemCount: _visibleIndices.length,
                    itemBuilder: (context, row) {
                      final index = _visibleIndices[row];
                      final track = _tracks[index];
                      final selected = index == _currentIndex;
                      return ListTile(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        leading: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFF30264A)
                                  : const Color(0xFF24242C),
                              borderRadius: BorderRadius.circular(12)),
                          child: Icon(
                              selected
                                  ? Icons.equalizer_rounded
                                  : Icons.music_note_rounded,
                              color: selected
                                  ? const Color(0xFFB69CFF)
                                  : Colors.white70),
                        ),
                        title: Text(track.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500)),
                        subtitle: Text(selected ? 'Sedang dipilih' : 'Audio lokal',
                            style: const TextStyle(color: Colors.white54)),
                        trailing: selected
                            ? const Icon(Icons.volume_up_rounded,
                                color: Color(0xFFB69CFF))
                            : null,
                        onTap: () => _playAt(index),
                      );
                    },
                  ),
          ),
          _nowPlaying(current),
        ]),
      ),
    );
  }

  Widget _emptyState() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                    color: const Color(0xFF211D2B),
                    borderRadius: BorderRadius.circular(30)),
                child: const Icon(Icons.library_music_rounded,
                    size: 48, color: Color(0xFFB69CFF))),
            const SizedBox(height: 22),
            const Text('Musikmu, caramu.',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
                'Izinkan NADA mengakses musik di perangkat agar semua lagu lokal dapat dimuat otomatis.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, height: 1.5)),
            const SizedBox(height: 22),
            FilledButton.icon(
                onPressed: _pickMusic,
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text('Pilih musik')),
          ]),
        ),
      );

  Widget _nowPlaying(Track? current) => Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 12),
        decoration: BoxDecoration(
            color: const Color(0xFF1B1A22),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: .06))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [
                      Color(0xFF574477),
                      Color(0xFF24202F)
                    ]),
                    borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.album_rounded, size: 28)),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(current?.name ?? 'Belum ada lagu diputar',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  const Text('LOCAL LIBRARY',
                      style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 1.5,
                          color: Colors.white54)),
                ])),
            IconButton(
                onPressed: () => setState(() => _shuffle = !_shuffle),
                icon: Icon(Icons.shuffle_rounded,
                    color: _shuffle
                        ? const Color(0xFFB69CFF)
                        : Colors.white54)),
            IconButton(
                onPressed: _cycleRepeat,
                icon: Icon(
                    _loopMode == LoopMode.one
                        ? Icons.repeat_one_rounded
                        : Icons.repeat_rounded,
                    color: _loopMode == LoopMode.off
                        ? Colors.white54
                        : const Color(0xFFB69CFF))),
          ]),
          const SizedBox(height: 12),
          StreamBuilder<Duration>(
            stream: _player.positionStream,
            builder: (context, snap) {
              final position = snap.data ?? Duration.zero;
              final duration = _player.duration ?? Duration.zero;
              final max = duration.inMilliseconds.toDouble();
              final value = position.inMilliseconds
                  .clamp(0, duration.inMilliseconds)
                  .toDouble();
              return Column(children: [
                Slider(
                  value: max <= 0 ? 0 : value,
                  max: max <= 0 ? 1 : max,
                  onChanged: duration == Duration.zero
                      ? null
                      : (v) => _player
                          .seek(Duration(milliseconds: v.round())),
                  activeColor: const Color(0xFFB69CFF),
                  inactiveColor: Colors.white12,
                ),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_time(position),
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.white54)),
                          Text(_time(duration),
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.white54)),
                        ])),
              ]);
            },
          ),
          const SizedBox(height: 3),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
                onPressed: _previous,
                iconSize: 30,
                icon: const Icon(Icons.skip_previous_rounded)),
            const SizedBox(width: 14),
            StreamBuilder<PlayerState>(
              stream: _player.playerStateStream,
              builder: (context, snap) {
                final playing = snap.data?.playing ?? false;
                return SizedBox(
                    width: 58,
                    height: 58,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          shape: const CircleBorder(),
                          backgroundColor: const Color(0xFFB69CFF),
                          foregroundColor: const Color(0xFF17131F)),
                      onPressed: _busy ? null : _togglePlay,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 34),
                    ));
              },
            ),
            const SizedBox(width: 14),
            IconButton(
                onPressed: _next,
                iconSize: 30,
                icon: const Icon(Icons.skip_next_rounded)),
          ]),
        ]),
      );
}
