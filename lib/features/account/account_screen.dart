import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

import '../../core/store.dart';
import '../device/group_push.dart';
import 'groups_screen.dart';
import 'sign_in_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({
    required this.store,
    required this.firebaseReady,
    this.onThemeChanged,
    this.deviceSettings,
    this.themeMode = ThemeMode.system,
    super.key,
  });
  final StudyStore store;
  final bool firebaseReady;
  final ValueChanged<ThemeMode>? onThemeChanged;
  final Widget? deviceSettings;
  final ThemeMode themeMode;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _busy = false;
  String? _avatarUid;
  Future<Uint8List?>? _avatar;
  static const _maxPhotoBytes = 5 * 1024 * 1024;

  Reference _avatarPath(String uid) =>
      FirebaseStorage.instance.ref('users/$uid/profile/avatar');

  Future<Uint8List?> _loadAvatar(String uid) async {
    try {
      return await _avatarPath(uid).getData(_maxPhotoBytes);
    } catch (_) {
      return null;
    }
  }

  String? _photoType(Uint8List b) {
    if (b.length >= 3 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff)
      return 'image/jpeg';
    if (b.length >= 8 &&
        b[0] == 137 &&
        b[1] == 80 &&
        b[2] == 78 &&
        b[3] == 71 &&
        b[4] == 13 &&
        b[5] == 10 &&
        b[6] == 26 &&
        b[7] == 10)
      return 'image/png';
    if (b.length >= 12 &&
        String.fromCharCodes(b.take(4)) == 'RIFF' &&
        String.fromCharCodes(b.skip(8).take(4)) == 'WEBP')
      return 'image/webp';
    return null;
  }

  Future<void> _pickAvatar(User user) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1200,
      );
      if (photo == null) return;
      if (await photo.length() > _maxPhotoBytes)
        return _notice('Pick a photo smaller than 5 MB.');
      final data = await photo.readAsBytes();
      final type = _photoType(data);
      if (type == null || data.length > _maxPhotoBytes)
        return _notice('Choose a JPEG, PNG, or WebP image under 5 MB.');
      await _avatarPath(user.uid)
          .putData(data, SettableMetadata(contentType: type));
      if (mounted && _user?.uid == user.uid) {
        setState(() => _avatar = Future.value(data));
        _notice('Profile photo saved.');
      }
    } catch (_) {
      _notice(
        'Could not upload your photo. Check the connection and Firebase Storage setup.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeAvatar(User user) async {
    await _perform(() async {
      await _avatarPath(user.uid).delete();
      if (mounted && _user?.uid == user.uid)
        setState(() => _avatar = Future.value(null));
    }, text: 'Profile photo removed.');
  }

  User? get _user =>
      widget.firebaseReady ? FirebaseAuth.instance.currentUser : null;

  void _notice(String text) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _perform(Future<void> Function() action, {String? text}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (text != null) _notice(text);
    } on FirebaseFunctionsException catch (e) {
      _notice(
        e.code == 'failed-precondition' || e.code == 'unauthenticated'
            ? 'Sign in again with your password before deleting your cloud account.'
            : 'That request did not complete. Please try again.',
      );
    } catch (e) {
      _notice(accountError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final user = _user;
    if (user == null || _busy) return;
    if (user.email == null) return;
    final credential = await showDialog<String>(
      context: context,
      builder: (_) => const _ConfirmDelete(),
    );
    if (!mounted || credential == null) return;
    await _perform(() async {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: credential),
      );
      await user.getIdToken(true);
      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('deleteStudyAccount')
          .call({});
      await _signOut();
    }, text: 'Cloud account deleted.');
  }

  Future<void> _signOut() async {
    try {
      await GroupPush.instance.beforeSignOut().timeout(
        const Duration(seconds: 3),
      );
    } catch (_) {
      // Cloud notifications must never prevent signing out.
    }
    await FirebaseAuth.instance.signOut();
  }

  void _signIn() {
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (dialogContext) => StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          builder: (context, snapshot) {
            if (snapshot.data != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (dialogContext.mounted &&
                    ModalRoute.of(dialogContext)?.isCurrent == true) {
                  Navigator.of(dialogContext).pop();
                }
              });
            }
            return SignInScreen(
              firebaseReady: true,
              onGuest: () => Navigator.of(dialogContext).pop(),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final theme = Theme.of(context);
      final c = theme.colorScheme;
      final user = _user;
      if (_avatarUid != user?.uid) {
        _avatarUid = user?.uid;
        _avatar = user == null ? null : _loadAvatar(user.uid);
      }
      final rows = widget.store.rows('profile');
      final profile =
          rows.where((row) => row['id'] == 'main').firstOrNull ??
          <String, dynamic>{};
      final name =
          profile['name'] as String? ?? user?.displayName ?? 'Your study space';
      final subjectList =
          (profile['subjects'] as List?)?.whereType<String>().toList() ?? [];
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(19, 10, 19, 34),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: Theme.of(context).colorScheme.primaryContainer,
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ChapterTag('05  /  Student profile'),
                  const SizedBox(height: 10),
                  FutureBuilder<Uint8List?>(
                    key: ValueKey(_avatarUid),
                    future: _avatar,
                    builder: (context, snapshot) {
                      final photo = snapshot.data;
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor:
                                theme.colorScheme.secondaryContainer,
                            foregroundColor:
                                theme.colorScheme.onSecondaryContainer,
                            foregroundImage: photo == null
                                ? null
                                : MemoryImage(photo),
                            child: photo == null
                                ? Text(
                                    name.trim().isEmpty
                                        ? 'S'
                                        : name
                                              .trim()
                                              .characters
                                              .first
                                              .toUpperCase(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 23,
                                    ),
                                  )
                                : null,
                          ),
                          if (user != null)
                            PopupMenuButton<String>(
                              tooltip: 'Profile photo',
                              icon: Icon(
                                Icons.add_a_photo_outlined,
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                              enabled: !_busy,
                              onSelected: (action) => action == 'pick'
                                  ? _pickAvatar(user)
                                  : _removeAvatar(user),
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'pick',
                                  child: Text('Choose photo'),
                                ),
                                if (photo != null)
                                  const PopupMenuItem(
                                    value: 'remove',
                                    child: Text('Remove photo'),
                                  ),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 15),
                  Text(
                    name,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user?.email ?? 'Stored on this device',
                    style: TextStyle(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  if (subjectList.isNotEmpty) const SizedBox(height: 13),
                  if (subjectList.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final subject in subjectList.take(6))
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(40),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: Text(
                                subject,
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            if (user != null && !user.emailVerified) ...[
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Verify your email',
                        style: theme.textTheme.titleMedium,
                      ),
                      const Text(
                        'Open the email link to unlock AI and study groups.',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _perform(
                                    () => user.sendEmailVerification(),
                                    text: 'Verification email sent.',
                                  ),
                            child: const Text('Resend email'),
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _perform(() async {
                                    await user.reload();
                                    final updated =
                                        FirebaseAuth.instance.currentUser;
                                    await updated?.getIdToken(true);
                                    _notice(
                                      updated?.emailVerified == true
                                          ? 'Email verified.'
                                          : 'Open the verification link first.',
                                    );
                                  }),
                            child: const Text('Check verification'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 19),
            Text(
              'YOUR STUDY SPACE',
              style: theme.textTheme.labelMedium?.copyWith(
                color: c.primary,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.15,
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.tune_rounded),
              title: const Text('Study preferences'),
              subtitle: Text(
                'Daily target: ${profile['targetMinutes'] ?? 45} minutes',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => _ProfileEditor(
                    store: widget.store,
                    profile: {
                      ...profile,
                      'name': profile['name'] ?? user?.displayName ?? '',
                    },
                  ),
                ),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.groups_2_outlined),
              title: const Text('Study groups'),
              subtitle: Text(
                user?.emailVerified == true
                    ? 'Invite classmates and chat in real time'
                    : 'Requires a verified cloud account',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              enabled: user?.emailVerified == true,
              onTap: user?.emailVerified == true
                  ? () => Navigator.push<void>(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            StudyGroupsScreen(user: user!, store: widget.store),
                      ),
                    )
                  : null,
            ),
            if (widget.onThemeChanged != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.dark_mode_outlined),
                title: const Text('Appearance'),
                trailing: DropdownButton<ThemeMode>(
                  value: widget.themeMode,
                  onChanged: (m) {
                    if (m != null) widget.onThemeChanged!(m);
                  },
                  items: const [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text('System'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: Text('Light'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: Text('Dark'),
                    ),
                  ],
                ),
              ),
            if (widget.deviceSettings case final settings?) settings,
            if (user != null)
              GroupPushTile(firebaseReady: widget.firebaseReady),
            const Divider(),
            if (user == null && widget.firebaseReady)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.login_rounded),
                title: const Text('Sign in to sync'),
                onTap: _signIn,
              ),
            if (user == null && !widget.firebaseReady)
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.cloud_off_rounded),
                title: Text('Cloud sync isn’t configured'),
              ),
            if (user != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.logout_rounded),
                title: const Text('Sign out'),
                onTap: _busy ? null : () => _perform(_signOut),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.delete_outline_rounded, color: c.error),
                title: Text(
                  'Delete cloud account',
                  style: TextStyle(color: c.error),
                ),
                onTap: _busy ? null : _delete,
              ),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('About StudySync AI'),
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'StudySync AI',
                applicationVersion: '1.0',
                children: const [
                  Text(
                    'A student workspace for studying, planning, and staying focused.',
                  ),
                ],
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('How your data is used'),
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Your data'),
                  content: const Text(
                    'Guest study data stays on this device. When you sign in, your cloud-account study records are stored in Firebase. Group posts are visible to group members. If you use an AI tool, your prompt and any text you include are sent to Google Gemini. Avoid sharing private information in prompts or group chat.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({required this.store, required this.profile});
  final StudyStore store;
  final Map<String, dynamic> profile;

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  late final Map<String, TextEditingController> _fields = {
    for (final key in [
      'name',
      'institution',
      'course',
      'year',
      'subjects',
      'goal',
      'targetMinutes',
      'preferredHours',
    ])
      key: TextEditingController(
        text: key == 'subjects'
            ? ((widget.profile[key] as List?)?.join(', ') ?? '')
            : (widget.profile[key] ?? (key == 'targetMinutes' ? 45 : ''))
                  .toString(),
      ),
  };
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  String? _notice;

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      final data = _fields.map(
        (key, value) => MapEntry<String, dynamic>(key, value.text.trim()),
      );
      data['subjects'] = (data['subjects'] as String)
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .take(20)
          .toList();
      data['targetMinutes'] = int.parse(data['targetMinutes'] as String);
      await widget.store.upsert('profile', {'id': 'main', ...data});
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted)
        setState(
          () => _notice = 'Could not save your profile. Please try again.',
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Study preferences')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Make it yours',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'These details personalize your dashboard and planning tools.',
          ),
          const SizedBox(height: 18),
          for (final (field, label) in const [
            ('name', 'Full name'),
            ('institution', 'Institution'),
            ('course', 'Course or degree'),
            ('year', 'Academic year'),
            ('subjects', 'Subjects (comma separated)'),
            ('goal', 'Learning goal'),
            ('preferredHours', 'Preferred study hours'),
            ('targetMinutes', 'Daily target (minutes)'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextFormField(
                controller: _fields[field],
                maxLength: field == 'subjects'
                    ? 300
                    : field == 'goal'
                    ? 160
                    : 80,
                keyboardType: field == 'targetMinutes'
                    ? TextInputType.number
                    : TextInputType.text,
                decoration: InputDecoration(labelText: label, counterText: ''),
                validator: (value) {
                  if (field == 'name' && (value ?? '').trim().isEmpty)
                    return 'Enter your name.';
                  if (field == 'targetMinutes') {
                    final minutes = int.tryParse((value ?? '').trim());
                    if (minutes == null || minutes < 5 || minutes > 720)
                      return 'Choose 5 to 720 minutes.';
                  }
                  return null;
                },
              ),
            ),
          if (_notice != null) Text(_notice!),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save preferences'),
          ),
        ],
      ),
    ),
  );
}

class _ConfirmDelete extends StatefulWidget {
  const _ConfirmDelete();

  @override
  State<_ConfirmDelete> createState() => _ConfirmDeleteState();
}

class _ConfirmDeleteState extends State<_ConfirmDelete> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Delete cloud account?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'This permanently removes your StudySync AI account and synced study data. Enter your password to confirm.',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _password,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'Password'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_password.text.isNotEmpty) Navigator.pop(context, _password.text);
        },
        child: const Text('Delete account'),
      ),
    ],
  );
}
