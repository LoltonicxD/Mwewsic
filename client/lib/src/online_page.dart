import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';

/// Recherche de musique en ligne : le morceau choisi est téléchargé directement sur le Pi.
class OnlinePage extends StatefulWidget {
  const OnlinePage({super.key, required this.api});

  final MwewsicApi api;

  @override
  State<OnlinePage> createState() => _OnlinePageState();
}

class _OnlinePageState extends State<OnlinePage> {
  final _search = TextEditingController();
  List<OnlineResult> _results = [];
  List<DownloadJob> _jobs = [];
  bool _searching = false;
  String? _error;
  Timer? _poll;
  bool _addedSomething = false;

  @override
  void initState() {
    super.initState();
    _refreshJobs();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _doSearch() async {
    final q = _search.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await widget.api.searchOnline(q);
      setState(() => _results = results);
    } catch (e) {
      setState(() => _error = 'Recherche impossible : $e');
    } finally {
      setState(() => _searching = false);
    }
  }

  Future<void> _download(OnlineResult result) async {
    try {
      await widget.api.download(result);
      await _refreshJobs();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Téléchargement impossible : $e')));
    }
  }

  Future<void> _refreshJobs() async {
    try {
      final jobs = await widget.api.downloads();
      if (!mounted) return;
      final wasActive = _jobs.where((j) => j.isActive).map((j) => j.id).toSet();
      if (jobs.any((j) => wasActive.contains(j.id) && j.status == 'termine')) {
        _addedSomething = true;
      }
      setState(() => _jobs = jobs);
    } catch (_) {
      // Le serveur ne répond pas : on réessaiera au prochain tour.
    }
    _poll?.cancel();
    if (_jobs.any((j) => j.isActive)) {
      _poll = Timer(const Duration(seconds: 1), _refreshJobs);
    }
  }

  DownloadJob? _jobFor(OnlineResult r) {
    for (final j in _jobs) {
      if (j.videoId == r.id) return j;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final active = _jobs.where((j) => j.isActive || j.status == 'erreur').toList();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _addedSomething);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Ajouter de la musique'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SearchBar(
                controller: _search,
                autoFocus: true,
                hintText: 'Chercher un titre ou un artiste en ligne',
                leading: const Icon(Icons.travel_explore),
                onSubmitted: (_) => _doSearch(),
              ),
            ),
          ),
        ),
        body: Column(
          children: [
            if (active.isNotEmpty)
              Card(
                margin: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    for (final job in active)
                      ListTile(
                        leading: job.status == 'erreur'
                            ? const Icon(Icons.error_outline, color: Colors.red)
                            : const Icon(Icons.downloading),
                        title: Text(job.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(job.statusLabel, maxLines: 2, overflow: TextOverflow.ellipsis),
                            if (job.isActive)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: LinearProgressIndicator(
                                    value: job.status == 'en_attente' ? null : job.progress),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(child: _buildResults()),
          ],
        ),
      ),
    );
  }

  Widget _buildResults() {
    if (_searching) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)));
    }
    if (_results.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Cherche un morceau : il sera téléchargé en MP3 sur le Raspberry Pi '
            'et apparaîtra dans ta bibliothèque.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.builder(
      itemCount: _results.length,
      itemBuilder: (context, i) {
        final r = _results[i];
        final job = _jobFor(r);
        return ListTile(
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 64,
              height: 48,
              child: r.thumbnail == null
                  ? const ColoredBox(color: Colors.black12, child: Icon(Icons.music_note))
                  : Image.network(r.thumbnail!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const ColoredBox(color: Colors.black12, child: Icon(Icons.music_note))),
            ),
          ),
          title: Text(r.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text([
            r.channel,
            if (r.duration != null) _format(Duration(seconds: r.duration!.round())),
          ].where((s) => s.isNotEmpty).join(' · ')),
          trailing: switch (job?.status) {
            'termine' => const Icon(Icons.check_circle, color: Colors.green),
            null || 'erreur' => IconButton(
                tooltip: 'Télécharger sur le Pi',
                icon: const Icon(Icons.download),
                onPressed: () => _download(r),
              ),
            _ => const SizedBox(
                width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
          },
        );
      },
    );
  }

  static String _format(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
