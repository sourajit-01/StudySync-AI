import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/store.dart';
import '../tools/study_tools_screen.dart';

typedef _Row = Map<String, dynamic>;

const _notes = 'notes';
const _resources = 'localResources';
const _links = 'resources';
const _extensions = ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'txt', 'md'];
const _images = ['png', 'jpg', 'jpeg', 'webp'];
const _limit = 20 * 1024 * 1024;

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({required this.store, this.initialNoteId, super.key});

  final StudyStore store;
  final String? initialNoteId;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _search = TextEditingController();
  String _kind = 'All';
  String? _subject;
  bool _busy = false;

  StudyStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    final id = widget.initialNoteId;
    if (id == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final note = _store
          .rows(_notes)
          .where((row) => row['id'] == id)
          .firstOrNull;
      if (note == null) {
        _toast('This linked note is not available.');
      } else {
        _editNote(row: note);
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _work(Future<void> Function() task, String onFailure) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } on FormatException catch (error) {
      _toast(error.message);
    } on PlatformException catch (error) {
      _toast(
        error.code == 'camera_access_denied' ||
                error.code == 'photo_access_denied'
            ? 'Allow photo or camera access in device settings and try again.'
            : onFailure,
      );
    } catch (_) {
      _toast(onFailure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editNote({_Row? row, String? recognized}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _LibraryEditor(
          heading: recognized != null
              ? 'Review scanned note'
              : row == null
              ? 'New note'
              : 'Edit note',
          title: _read(row, 'title'),
          subject: _read(row, 'subject'),
          body: recognized ?? _read(row, 'body'),
          bodyLabel: 'Study notes',
          onRefine: !_store.aiAvailable
              ? null
              : (input) async {
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => NotesGeneratorScreen(
                        store: _store,
                        initialText: input,
                      ),
                    ),
                  );
                },
          initialHint: recognized == null ? null : 'Review the extracted text before saving. Handwriting may be incomplete.',
          onSave: (title, subject, body) => _store.upsert(_notes, {
            if (row != null) ...row,
            'title': title,
            'subject': subject,
            'body': body,
            'favorite': row?['favorite'] == true,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          }),
        ),
      ),
    );
  }

  Future<void> _editLink({_Row? row}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _LibraryEditor(
          heading: row == null ? 'Save a link' : 'Edit link',
          title: _read(row, 'title'),
          subject: _read(row, 'subject'),
          body: _read(row, 'url'),
          bodyLabel: 'Web address',
          isUrl: true,
          onSave: (title, subject, body) => _store.upsert(_links, {
            if (row != null) ...row,
            'kind': 'link',
            'title': title,
            'subject': subject,
            'url': body,
            'favorite': row?['favorite'] == true,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          }),
        ),
      ),
    );
  }

  Future<void> _importFile() async {
    if (kIsWeb) {
      _toast('Offline attachment storage is available in the mobile app.');
      return;
    }
    await _work(() async {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: _extensions,
        dialogTitle: 'Choose a study file',
      );
      if (file == null) return;
      final extension = file.name.split('.').last.toLowerCase();
      final size = await file.length();
      if (!_extensions.contains(extension) ||
          (size != null && (size < 1 || size > _limit))) {
        throw const FormatException('Choose a supported file up to 20 MB.');
      }
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _LibraryEditor(
            heading: 'Import a resource',
            title: file.name.replaceFirst(RegExp(r'\.[^.]+$'), ''),
            subject: _subject ?? '',
            bodyLabel: null,
            initialHint:
                '${file.name} • ${size == null ? 'Up to 20 MB' : _sizeLabel(size)} • stored on this device',
            onSave: (title, subject, _) async {
              final docs = await getApplicationDocumentsDirectory();
              final directory = await Directory(
                '${docs.path}${Platform.pathSeparator}study_library',
              ).create(recursive: true);
              final destination = File(
                '${directory.path}${Platform.pathSeparator}file_${DateTime.now().microsecondsSinceEpoch}.$extension',
              );
              try {
                var copied = 0;
                final sink = destination.openWrite();
                try {
                  await sink.addStream(
                    file.readAsByteStream().map((chunk) {
                      copied += chunk.length;
                      if (copied > _limit) {
                        throw const FormatException(
                          'Choose a supported file up to 20 MB.',
                        );
                      }
                      return chunk;
                    }),
                  );
                } finally {
                  await sink.close();
                }
                if (copied == 0)
                  throw const FormatException('This file is empty.');

                await _store.upsert(_resources, {
                  'kind': 'file',
                  'title': title,
                  'subject': subject,
                  'path': destination.path,
                  'extension': extension,
                  'originalName': file.name,
                  'size': copied,
                  'favorite': false,
                  'updatedAt': DateTime.now().toUtc().toIso8601String(),
                });
              } catch (_) {
                try {
                  await destination.delete();
                } catch (_) {}
                rethrow;
              }
            },
          ),
        ),
      );
    }, 'Could not import the selected file.');
  }

  Future<void> _scan() async {
    final platform = defaultTargetPlatform;
    if (kIsWeb ||
        (platform != TargetPlatform.android &&
            platform != TargetPlatform.iOS)) {
      _toast('Photo text recognition requires the Android or iOS app.');
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Scan a page'),
              subtitle: Text('Extract printed text from a photo.'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Use camera'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose photo'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _work(() async {
      final image = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2400,
        maxHeight: 3200,
        imageQuality: 95,
      );
      if (image == null || !mounted) return;
      final crop = await Navigator.of(context).push<Rect>(
        MaterialPageRoute(builder: (_) => _ScanCrop(file: File(image.path))),
      );
      if (crop == null) return;
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      Directory? temporary;
      final String result;
      try {
        String scanPath = image.path;
        if (crop != const Rect.fromLTWH(0, 0, 1, 1)) {
          temporary = await Directory.systemTemp.createTemp('studysync-scan-');
          scanPath = '${temporary.path}${Platform.pathSeparator}page.png';
          await _writeCrop(File(image.path), crop, File(scanPath));
        }
        result = (await recognizer.processImage(
          InputImage.fromFilePath(scanPath),
        )).text.trim();
      } finally {
        try {
          await recognizer.close();
        } finally {
          if (temporary != null) {
            try {
              await temporary.delete(recursive: true);
            } on FileSystemException catch (_) {}
          }
        }
      }
      if (result.isEmpty) {
        throw const FormatException(
          'No readable text. Try a sharper, well-lit photo of printed text.',
        );
      }
      if (mounted) await _editNote(recognized: result);
    }, 'Could not recognize text in this image. Try a clearer photo.');
  }

  Future<void> _add() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Add to your library')),
            for (final (key, label, icon) in [
              ('note', 'Write a note', Icons.edit_note_rounded),
              ('scan', 'Scan a page', Icons.document_scanner_outlined),
              (
                'file',
                'Import PDF, image, or text',
                Icons.upload_file_outlined,
              ),
              ('link', 'Save a web link', Icons.link_rounded),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(sheet, key),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'note':
        await _editNote();
      case 'scan':
        await _scan();
      case 'file':
        await _importFile();
      case 'link':
        await _editLink();
    }
  }

  Future<void> _favorite(String collection, _Row row) async {
    await _work(
      () => _store.upsert(collection, {
        ...row,
        'favorite': row['favorite'] != true,
      }),
      'Could not update the favorite.',
    );
  }

  Future<void> _delete(String collection, _Row row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Remove this resource?'),
        content: Text(
          '“${_read(row, 'title')}” will be removed from the library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _work(() async {
      final id = _read(row, 'id');
      if (id.isEmpty) return;
      await _store.remove(collection, id);
      if (collection == _resources && row['kind'] == 'file') {
        final path = _read(row, 'path');
        if (path.isNotEmpty) {
          final root = await getApplicationDocumentsDirectory();
          final prefix =
              '${root.path}${Platform.pathSeparator}study_library${Platform.pathSeparator}';
          if (path.startsWith(prefix)) {
            final name = path.substring(prefix.length);
            if (RegExp(r'^file_[0-9]+\.(pdf|png|jpg|jpeg|webp|txt|md)$')
                .hasMatch(name)) {
              try {
                await File(path).delete();
              } on FileSystemException catch (_) {
                // A missing cache copy does not prevent removing its metadata.
              }
            }
          }
        }
      }
    }, 'Could not remove this resource.');
  }

  Future<void> _open(_Row row, String collection) async {
    if (collection == _notes) {
      await _editNote(row: row);
      return;
    }
    if (row['kind'] == 'link') {
      await _work(() async {
        final uri = _httpUri(_read(row, 'url'));
        if (uri == null ||
            !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          throw const FormatException('No browser could open this link.');
        }
      }, 'Could not open this link.');
      return;
    }

    await _work(() async {
      final file = File(_read(row, 'path'));
      if (!await file.exists()) {
        throw const FormatException(
          'This local copy is missing. Import it again.',
        );
      }
      if (!mounted) return;
      final extension = _read(row, 'extension');
      if (extension == 'pdf') {
        await _share(row, collection);
        return;
      }
      final String? content = extension == 'txt' || extension == 'md'
          ? await file.readAsString()
          : null;
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(
              title: Text(_read(row, 'title')),
              actions: [
                IconButton(
                  onPressed: () => _share(row, collection),
                  tooltip: 'Share',
                  icon: const Icon(Icons.ios_share_rounded),
                ),
              ],
            ),
            body: _images.contains(extension)
                ? Center(
                    child: InteractiveViewer(
                      child: Image.file(
                        file,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            const Text('Image preview is unavailable.'),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: SelectableText(content ?? 'Preview not available.'),
                  ),
          ),
        ),
      );
    }, 'Could not open this resource.');
  }

  Future<void> _share(_Row row, String collection) async {
    try {
      final box = context.findRenderObject();
      final origin = box is RenderBox && box.hasSize
          ? box.localToGlobal(Offset.zero) & box.size
          : null;
      final title = _read(row, 'title');
      final params = switch ((collection, row['kind'])) {
        (_notes, _) => ShareParams(
          title: title,
          text: '$title\n\n${_read(row, 'body')}',
          sharePositionOrigin: origin,
        ),
        (_, 'link') => ShareParams(
          title: title,
          text: _read(row, 'url'),
          sharePositionOrigin: origin,
        ),
        _ => ShareParams(
          title: title,
          files: [XFile(_read(row, 'path'))],
          fileNameOverrides: [_read(row, 'originalName')],
          sharePositionOrigin: origin,
        ),
      };
      await SharePlus.instance.share(params);
    } catch (_) {
      _toast('Could not share this resource on this device.');
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _store,
    builder: (context, _) {
      final c = Theme.of(context).colorScheme;
      final text = Theme.of(context).textTheme;
      final all =
          [
            for (final row in _store.rows(_notes)) (row, _notes),
            for (final row in _store.rows(_resources)) (row, _resources),
            for (final row in _store.rows(_links)) (row, _links),
          ]..sort(
            (a, b) =>
                _read(b.$1, 'updatedAt').compareTo(_read(a.$1, 'updatedAt')),
          );
      final subjects =
          all
              .map((it) => _read(it.$1, 'subject').trim())
              .where((s) => s.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      final subject = subjects.contains(_subject) ? _subject : null;
      final query = _search.text.trim().toLowerCase();
      final visible = all.where((it) {
        final (row, collection) = it;
        if (_kind == 'Notes' && collection != _notes) return false;
        if (_kind == 'Files & links' && collection == _notes) return false;
        if (_kind == 'Starred' && row['favorite'] != true) return false;
        if (subject != null && _read(row, 'subject').trim() != subject)
          return false;
        return query.isEmpty ||
            [
              'title',
              'subject',
              'body',
              'originalName',
              'url',
            ].any((field) => _read(row, field).toLowerCase().contains(query));
      }).toList();
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
            margin: const EdgeInsets.only(top: 5),
            decoration: BoxDecoration(
              color: c.tertiaryContainer,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: c.tertiary.withValues(alpha: .28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ChapterTag(
                        '04  /  The reference shelf',
                        ink: c.onTertiaryContainer,
                      ),
                    ),
                    Icon(
                      Icons.bookmark_border_rounded,
                      color: c.onTertiaryContainer,
                      size: 22,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  'Study Library',
                  style: text.headlineMedium?.copyWith(
                    color: c.onTertiaryContainer,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Keep your notes, files, and links together.',
                  style: text.bodyMedium?.copyWith(
                    color: c.onTertiaryContainer,
                  ),
                ),
                const SizedBox(height: 13),
                Wrap(
                  spacing: 8,
                  runSpacing: 7,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _add,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add resource'),
                      style: FilledButton.styleFrom(
                        backgroundColor: c.onTertiaryContainer,
                        foregroundColor: c.tertiaryContainer,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _scan,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('Scan'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.onTertiaryContainer,
                        side: BorderSide(color: c.tertiary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(),
            ),
          const SizedBox(height: 18),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Find a note, file, or subject',
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 2,
            children: [
              for (final kind in ['All', 'Notes', 'Files & links', 'Starred'])
                ChoiceChip(
                  label: Text(kind),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
              if (subjects.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: 'Filter by subject',
                  onSelected: (next) =>
                      setState(() => _subject = next.isEmpty ? null : next),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: '', child: Text('All subjects')),
                    for (final s in subjects)
                      PopupMenuItem(value: s, child: Text(s)),
                  ],
                  child: Chip(
                    avatar: const Icon(Icons.folder_outlined, size: 16),
                    label: Text(subject ?? 'Subjects'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '${visible.length} ${visible.length == 1 ? 'resource' : 'resources'}',
            style: text.titleMedium,
          ),
          const SizedBox(height: 8),
          if (visible.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Icon(Icons.auto_stories_outlined, color: c.primary),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        all.isEmpty
                            ? 'Your library is empty. Write a note or import a study file to get started.'
                            : 'No resources match these filters.',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          for (final (row, collection) in visible) _tile(row, collection),
        ],
      );
    },
  );

  Widget _tile(_Row row, String collection) {
    final extension = _read(row, 'extension');
    final subject = _read(row, 'subject');
    final star = row['favorite'] == true;
    final (kind, icon) = collection == _notes
        ? ('Note', Icons.description_outlined)
        : row['kind'] == 'link'
        ? ('Link', Icons.link_rounded)
        : extension == 'pdf'
        ? ('PDF', Icons.picture_as_pdf_outlined)
        : _images.contains(extension)
        ? ('Image', Icons.image_outlined)
        : ('File', Icons.insert_drive_file_outlined);
    final c = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: c.secondaryContainer,
          foregroundColor: c.onSecondaryContainer,
          child: Icon(icon, size: 20),
        ),
        title: Text(
          _read(row, 'title'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          [
            kind,
            if (subject.isNotEmpty) subject,
            if (kind == 'PDF') 'Open via share',
          ].join(' • '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: _busy ? null : () => _open(row, collection),
        trailing: PopupMenuButton<String>(
          enabled: !_busy,
          tooltip: 'Resource options',
          icon: Icon(
            star ? Icons.star_rounded : Icons.more_vert_rounded,
            color: star ? c.primary : null,
          ),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'star',
              child: Text(star ? 'Remove star' : 'Star resource'),
            ),
            if (collection == _notes || row['kind'] == 'link')
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
            const PopupMenuItem(value: 'share', child: Text('Share')),
            const PopupMenuItem(value: 'delete', child: Text('Remove')),
          ],
          onSelected: (action) async {
            switch (action) {
              case 'star':
                await _favorite(collection, row);
              case 'edit':
                if (collection == _notes) {
                  await _editNote(row: row);
                } else {
                  await _editLink(row: row);
                }
              case 'share':
                await _share(row, collection);
              case 'delete':
                await _delete(collection, row);
            }
          },
        ),
      ),
    );
  }
}

String _read(_Row? row, String key) => row?[key]?.toString() ?? '';

String _sizeLabel(int size) => size >= 1024 * 1024
    ? '${(size / (1024 * 1024)).toStringAsFixed(1)} MB'
    : '${(size / 1024).ceil()} KB';

Uri? _httpUri(String text) {
  final uri = Uri.tryParse(text.trim());
  return uri != null &&
          ['http', 'https'].contains(uri.scheme) &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}

class _LibraryEditor extends StatefulWidget {
  const _LibraryEditor({
    required this.heading,
    required this.title,
    required this.subject,
    required this.bodyLabel,
    required this.onSave,
    this.body = '',
    this.isUrl = false,
    this.initialHint,
    this.onRefine,
  });

  final String heading;
  final String title;
  final String subject;
  final String body;
  final String? bodyLabel;
  final bool isUrl;
  final String? initialHint;
  final Future<void> Function(String)? onRefine;
  final Future<void> Function(String title, String subject, String body) onSave;

  @override
  State<_LibraryEditor> createState() => _LibraryEditorState();
}

class _LibraryEditorState extends State<_LibraryEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.title,
  );
  late final TextEditingController _subject = TextEditingController(
    text: widget.subject,
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.body,
  );
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _form.currentState?.validate() != true) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(
        _title.text.trim(),
        _subject.text.trim(),
        _body.text.trim(),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is FormatException
                ? error.message
                : 'Could not save this resource.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.heading),
      actions: [
        if (widget.onRefine != null)
          IconButton(
            tooltip: 'Refine as a new AI note',
            icon: const Icon(Icons.auto_awesome_rounded),
            onPressed: () async {
              final source = _body.text.trim();
              if (source.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Enter study text first.')),
                );
                return;
              }
              await widget.onRefine!(source);
            },
          ),
        if (widget.bodyLabel != null && !widget.isUrl)
          IconButton(
            tooltip: 'Copy note text',
            icon: const Icon(Icons.content_copy_rounded),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _body.text));
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('Note copied.')));
              }
            },
          ),
      ],
    ),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.initialHint != null) ...[
            Text(widget.initialHint!),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _title,
            enabled: !_saving,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Title'),
            textInputAction: TextInputAction.next,
            validator: (value) =>
                (value?.trim().isEmpty ?? true) ? 'Enter a title.' : null,
          ),
          const SizedBox(height: 4),
          TextFormField(
            controller: _subject,
            enabled: !_saving,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Subject (optional)'),
            textInputAction: widget.bodyLabel == null
                ? TextInputAction.done
                : TextInputAction.next,
          ),
          if (widget.bodyLabel != null) ...[
            const SizedBox(height: 4),
            TextFormField(
              controller: _body,
              enabled: !_saving,
              maxLength: widget.isUrl ? 1500 : 16000,
              keyboardType: widget.isUrl
                  ? TextInputType.url
                  : TextInputType.multiline,
              minLines: widget.isUrl ? 1 : 7,
              maxLines: widget.isUrl ? 1 : 15,
              decoration: InputDecoration(
                labelText: widget.bodyLabel,
                alignLabelWithHint: true,
              ),
              validator: (value) {
                final body = value?.trim() ?? '';
                if (body.isEmpty) return 'This field is required.';
                if (widget.isUrl && _httpUri(body) == null)
                  return 'Enter an https:// or http:// link.';
                if (body.length > (widget.isUrl ? 1500 : 16000))
                  return 'This resource is too long.';
                return null;
              },
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(_saving ? 'Saving…' : 'Save resource'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _writeCrop(
  File source,
  Rect normalizedRect,
  File destination,
) async {
  final codec = await ui.instantiateImageCodec(await source.readAsBytes());
  try {
    final frame = await codec.getNextFrame();
    final pixels = frame.image;
    try {
      final region = Rect.fromLTRB(
        normalizedRect.left * pixels.width,
        normalizedRect.top * pixels.height,
        normalizedRect.right * pixels.width,
        normalizedRect.bottom * pixels.height,
      );
      final width = region.width.ceil();
      final height = region.height.ceil();
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        pixels,
        region,
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint(),
      );
      final picture = recorder.endRecording();
      try {
        final clipped = await picture.toImage(width, height);
        try {
          final bytes = await clipped.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (bytes == null)
            throw const FormatException('Could not crop this photo.');
          await destination.writeAsBytes(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
        } finally {
          clipped.dispose();
        }
      } finally {
        picture.dispose();
      }
    } finally {
      pixels.dispose();
    }
  } finally {
    codec.dispose();
  }
}

class _ScanCrop extends StatefulWidget {
  const _ScanCrop({required this.file});
  final File file;

  @override
  State<_ScanCrop> createState() => _ScanCropState();
}

class _ScanCropState extends State<_ScanCrop> {
  RangeValues horizontal = const RangeValues(0, 1);
  RangeValues vertical = const RangeValues(0, 1);
  late final Future<double> _ratio = _imageRatio();
  Future<double> _imageRatio() async {
    final codec = await ui.instantiateImageCodec(
      await widget.file.readAsBytes(),
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        return frame.image.width / frame.image.height;
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  Rect get _region => Rect.fromLTRB(
    horizontal.start,
    vertical.start,
    horizontal.end,
    vertical.end,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Crop scan'),
      actions: [
        TextButton(
          onPressed: () => setState(() {
            horizontal = const RangeValues(0, 1);
            vertical = const RangeValues(0, 1);
          }),
          child: const Text('Reset'),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Trim the edges to keep only the text you need.'),
          const SizedBox(height: 14),
          SizedBox(
            height: 315,
            child: FutureBuilder<double>(
              future: _ratio,
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return const Center(
                    child: Text('Could not preview this photo.'),
                  );
                final ratio = snapshot.data;
                if (ratio == null)
                  return const Center(child: CircularProgressIndicator());
                return Center(
                  child: AspectRatio(
                    aspectRatio: ratio,
                    child: CustomPaint(
                      foregroundPainter: _CropMask(_region),
                      child: Image.file(widget.file, fit: BoxFit.contain),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          const Text('Left and right edges'),
          RangeSlider(
            values: horizontal,
            divisions: 20,
            onChanged: (value) {
              if (value.end - value.start >= .15)
                setState(() => horizontal = value);
            },
          ),
          const Text('Top and bottom edges'),
          RangeSlider(
            values: vertical,
            divisions: 20,
            onChanged: (value) {
              if (value.end - value.start >= .15)
                setState(() => vertical = value);
            },
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(_region),
            icon: const Icon(Icons.document_scanner_outlined),
            label: const Text('Recognize text'),
          ),
        ],
      ),
    ),
  );
}

class _CropMask extends CustomPainter {
  const _CropMask(this.normalizedRect);
  final Rect normalizedRect;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final crop = Rect.fromLTRB(
      normalizedRect.left * size.width,
      normalizedRect.top * size.height,
      normalizedRect.right * size.width,
      normalizedRect.bottom * size.height,
    );
    final difference = Path.combine(
      PathOperation.difference,
      Path()..addRect(bounds),
      Path()..addRect(crop),
    );
    canvas.drawPath(difference, Paint()..color = const Color(0x99000000));
    canvas.drawRect(
      crop.deflate(1),
      Paint()
        ..color = const Color(0xff62d8ff)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _CropMask oldDelegate) =>
      normalizedRect != oldDelegate.normalizedRect;
}
