import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'src/api.dart';
import 'src/online_page.dart';
import 'src/update_checker.dart';

void main() => runApp(const MwewsicApp());

class MwewsicApp extends StatelessWidget {
  const MwewsicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mwewsic',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(colorSchemeSeed: Colors.deepPurple),
      darkTheme: ThemeData(colorSchemeSeed: Colors.deepPurple, brightness: Brightness.dark),
      home: const LibraryPage(),
    );
  }
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  static const _serverKey = 'server_url';

  final _player = AudioPlayer();
  final _search = TextEditingController();
  final _subscriptions = <StreamSubscription<dynamic>>[];

  MwewsicApi? _api;
  List<Track> _tracks = [];
  bool _loading = false;
  String? _error;

  int? _current; // index dans _tracks
  PlayerState _state = PlayerState.stopped;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _subscriptions.addAll([
      _player.onPlayerStateChanged.listen((s) => setState(() => _state = s)),
      _player.onPositionChanged.listen((p) => setState(() => _position = p)),
      _player.onDurationChanged.listen((d) => setState(() => _duration = d)),
      _player.onPlayerComplete.listen((_) => _next()),
    ]);
    _loadServer();
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    _player.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadServer() async {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString(_serverKey);
    if (url == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _editServer());
    } else {
      _api = MwewsicApi(url);
      await _refresh();
    }
  }

  Future<void> _editServer() async {
    final prefs = await SharedPreferences.getInstance();
    final controller = TextEditingController(
        text: prefs.getString(_serverKey) ?? 'http://raspberrypi.local:8080');
    if (!mounted) return;
    final url = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Adresse du serveur'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'http://192.168.1.20:8080'),
          keyboardType: TextInputType.url,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('Enregistrer')),
        ],
      ),
    );
    if (url == null || url.trim().isEmpty) return;
    await prefs.setString(_serverKey, url.trim());
    _api = MwewsicApi(url.trim());
    await _refresh();
  }

  Future<void> _refresh() async {
    final api = _api;
    if (api == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tracks = await api.tracks(query: _search.text);
      // On garde le morceau en cours de lecture s'il est toujours dans la liste.
      final playingId = _current == null ? null : _tracks[_current!].id;
      final newIndex = tracks.indexWhere((t) => t.id == playingId);
      setState(() {
        _tracks = tracks;
        _current = newIndex >= 0 ? newIndex : null;
      });
    } catch (e) {
      setState(() => _error = 'Impossible de joindre le serveur : $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _play(int index) async {
    final api = _api;
    if (api == null || index < 0 || index >= _tracks.length) return;
    setState(() {
      _current = index;
      _position = Duration.zero;
      _duration = Duration.zero;
    });
    await _player.play(UrlSource(api.streamUrl(_tracks[index])));
  }

  void _next() {
    final i = _current;
    if (i != null && i + 1 < _tracks.length) _play(i + 1);
  }

  void _previous() {
    final i = _current;
    if (i == null) return;
    if (_position > const Duration(seconds: 3) || i == 0) {
      _player.seek(Duration.zero);
    } else {
      _play(i - 1);
    }
  }

  Future<void> _openOnline() async {
    final api = _api;
    if (api == null) return _editServer();
    final added = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => OnlinePage(api: api)));
    if (added == true) await _refresh();
  }

  Future<void> _checkUpdates() async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Recherche de mises à jour…')));
    try {
      final info = await PackageInfo.fromPlatform();
      final result = await checkForUpdates(info.version);
      messenger.hideCurrentSnackBar();
      if (!mounted) return;
      if (!result.updateAvailable) {
        messenger.showSnackBar(SnackBar(
            content: Text('Mwewsic est à jour (version ${result.currentVersion}).')));
        return;
      }
      final open = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Nouvelle version ${result.latestVersion}'),
          content: SingleChildScrollView(
            child: Text('Version installée : ${result.currentVersion}\n\n${result.notes}'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Plus tard')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true), child: const Text('Télécharger')),
          ],
        ),
      );
      if (open == true && result.releaseUrl != null) {
        await launchUrl(Uri.parse(result.releaseUrl!), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
          SnackBar(content: Text('Impossible de vérifier les mises à jour : $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset('assets/logo/logo.png', width: 32, height: 32),
            ),
            const SizedBox(width: 12),
            const Text('Mwewsic'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Rechercher les mises à jour',
            icon: const Icon(Icons.system_update),
            onPressed: _checkUpdates,
          ),
          IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh), onPressed: _refresh),
          IconButton(tooltip: 'Serveur', icon: const Icon(Icons.dns), onPressed: _editServer),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: SearchBar(
              controller: _search,
              hintText: 'Titre, artiste, album…',
              leading: const Icon(Icons.search),
              onSubmitted: (_) => _refresh(),
            ),
          ),
        ),
      ),
      body: _buildBody(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openOnline,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      bottomNavigationBar: _current == null ? null : _buildPlayer(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
          child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)));
    }
    if (_tracks.isEmpty) return const Center(child: Text('Aucun morceau trouvé.'));
    return ListView.builder(
      itemCount: _tracks.length,
      itemBuilder: (context, i) {
        final t = _tracks[i];
        return ListTile(
          selected: i == _current,
          leading: Icon(i == _current ? Icons.graphic_eq : Icons.music_note),
          title: Text(t.title),
          subtitle: Text('${t.artist} · ${t.album}'),
          trailing: t.duration == null ? null : Text(_format(Duration(seconds: t.duration!.round()))),
          onTap: () => _play(i),
        );
      },
    );
  }

  Widget _buildPlayer() {
    final track = _tracks[_current!];
    final max = _duration.inMilliseconds.toDouble();
    final value = _position.inMilliseconds.clamp(0, _duration.inMilliseconds).toDouble();
    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Slider(
                value: max > 0 ? value : 0,
                max: max > 0 ? max : 1,
                onChanged: max > 0 ? (v) => _player.seek(Duration(milliseconds: v.round())) : null,
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text('${track.artist} · ${_format(_position)} / ${_format(_duration)}',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.skip_previous), onPressed: _previous),
                  IconButton.filled(
                    iconSize: 32,
                    icon: Icon(_state == PlayerState.playing ? Icons.pause : Icons.play_arrow),
                    onPressed: () =>
                        _state == PlayerState.playing ? _player.pause() : _player.resume(),
                  ),
                  IconButton(icon: const Icon(Icons.skip_next), onPressed: _next),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _format(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
