import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/store.dart';

const _readMarks = 'localGroupReadMarks';
int _readAt(StudyStore store, String id) =>
    store.rows(_readMarks).where((row) => row['id'] == id).firstOrNull?['at']
        as int? ??
    0;

FirebaseFunctions get _calls =>
    FirebaseFunctions.instanceFor(region: 'us-central1');
CollectionReference<Map<String, dynamic>> get _groups =>
    FirebaseFirestore.instance.collection('groups');

String _error(Object error) {
  if (error is FirebaseFunctionsException) {
    switch (error.code) {
      case 'not-found':
        return 'That group was not found. Check the invite code.';
      case 'invalid-argument':
        return 'Check your entry and try again.';
      case 'failed-precondition':
      case 'permission-denied':
        return 'Verify your email and make sure you are a group member.';
      case 'resource-exhausted':
        return 'This limit has been reached. Try again later.';
      case 'unavailable':
        return 'Study groups are unavailable. Check your connection.';
    }
  }
  return 'Could not complete that request. Try again.';
}

Future<String?> _entry(
  BuildContext context, {
  required String title,
  required String label,
  required int min,
  required int max,
  required String action,
  String? initial,
  TextCapitalization capitalization = TextCapitalization.sentences,
}) async {
  return showDialog<String>(
    context: context,
    builder: (context) => _EntryDialog(
      title: title,
      label: label,
      min: min,
      max: max,
      action: action,
      initial: initial,
      capitalization: capitalization,
    ),
  );
}

class _EntryDialog extends StatefulWidget {
  const _EntryDialog({
    required this.title,
    required this.label,
    required this.min,
    required this.max,
    required this.action,
    required this.initial,
    required this.capitalization,
  });
  final String title, label, action;
  final String? initial;
  final int min, max;
  final TextCapitalization capitalization;

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  final _form = GlobalKey<FormState>();
  late final controller = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void submit() {
    if (_form.currentState!.validate())
      Navigator.pop(context, controller.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Form(
      key: _form,
      child: TextFormField(
        autofocus: true,
        controller: controller,
        maxLength: widget.max,
        decoration: InputDecoration(labelText: widget.label),
        textCapitalization: widget.capitalization,
        onFieldSubmitted: (_) => submit(),
        validator: (value) => (value?.trim().length ?? 0) < widget.min
            ? 'Enter at least ${widget.min} characters.'
            : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: submit, child: Text(widget.action)),
    ],
  );
}

class StudyGroupsScreen extends StatefulWidget {
  const StudyGroupsScreen({required this.user, required this.store, super.key});
  final User user;
  final StudyStore store;

  @override
  State<StudyGroupsScreen> createState() => _StudyGroupsScreenState();
}

class _StudyGroupsScreenState extends State<StudyGroupsScreen> {
  bool _busy = false;
  late final _groupStream = _groups
      .where('memberIds', arrayContains: widget.user.uid)
      .limit(50)
      .snapshots();

  Future<void> _manage(bool create) async {
    if (_busy) return;
    final value = await _entry(
      context,
      title: create ? 'Create study group' : 'Join study group',
      label: create ? 'Group name' : 'Invite code',
      min: create ? 2 : 12,
      max: create ? 80 : 32,
      action: create ? 'Create' : 'Join',
      capitalization: create
          ? TextCapitalization.words
          : TextCapitalization.characters,
    );
    if (!mounted || value == null) return;
    setState(() => _busy = true);
    try {
      final result = await _calls
          .httpsCallable(create ? 'createStudyGroup' : 'joinStudyGroup')
          .call({if (create) 'name': value else 'code': value});
      final id = (result.data as Map)['id'] as String;
      if (mounted) _open(id);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_error(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open(String id) => Navigator.push<void>(
    context,
    MaterialPageRoute<void>(
      builder: (_) =>
          _GroupChat(groupId: id, user: widget.user, store: widget.store),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Study groups')),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _groupStream,
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs.toList() ?? [];
        docs.sort(
          (a, b) => (a.data()['name'] as String? ?? '').compareTo(
            b.data()['name'] as String? ?? '',
          ),
        );
        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              'Study better together.',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            const Text(
              'Start a private group or use an invite code from a classmate.',
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _manage(true),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Create group'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _manage(false),
                  icon: const Icon(Icons.tag_rounded),
                  label: const Text('Join by code'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if ((snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) ||
                _busy)
              const LinearProgressIndicator(),
            if (snapshot.hasError)
              const ListTile(
                leading: Icon(Icons.cloud_off_rounded),
                title: Text('Could not load your groups'),
                subtitle: Text('Check your account and network connection.'),
              )
            else if (snapshot.hasData && docs.isEmpty)
              const ListTile(
                leading: Icon(Icons.groups_outlined),
                title: Text('No groups yet'),
                subtitle: Text('Create one to invite classmates.'),
              )
            else
              for (final doc in docs)
                _GroupTile(
                  key: ValueKey(doc.id),
                  doc: doc,
                  uid: widget.user.uid,
                  store: widget.store,
                  onTap: () => _open(doc.id),
                ),
          ],
        );
      },
    ),
  );
}

class _GroupTile extends StatefulWidget {
  const _GroupTile({
    required this.doc,
    required this.uid,
    required this.store,
    required this.onTap,
    super.key,
  });
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final String uid;
  final StudyStore store;
  final VoidCallback onTap;

  @override
  State<_GroupTile> createState() => _GroupTileState();
}

class _GroupTileState extends State<_GroupTile> {
  late final _latest = widget.doc.reference
      .collection('messages')
      .orderBy('createdAt', descending: true)
      .limit(1)
      .snapshots();

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _latest,
    builder: (context, snapshot) => ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final row = snapshot.hasError
            ? null
            : snapshot.data?.docs.firstOrNull?.data();
        final latestAt =
            (row?['createdAt'] as Timestamp?)?.microsecondsSinceEpoch ?? 0;
        final unread =
            latestAt > _readAt(widget.store, widget.doc.id) &&
            row?['senderId'] != widget.uid;
        final group = widget.doc.data();
        return Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.groups_2_outlined)),
            title: Text(group['name'] as String? ?? 'Study group'),
            subtitle: Text(
              '${(group['memberIds'] as List?)?.length ?? 0} members${unread ? ' • New message' : ''}',
            ),
            trailing: unread
                ? Icon(
                    Icons.mark_chat_unread_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  )
                : const Icon(Icons.chevron_right_rounded),
            onTap: widget.onTap,
          ),
        );
      },
    ),
  );
}

class _GroupChat extends StatefulWidget {
  const _GroupChat({
    required this.groupId,
    required this.user,
    required this.store,
  });
  final String groupId;
  final User user;
  final StudyStore store;
  @override
  State<_GroupChat> createState() => _GroupChatState();
}

class _GroupChatState extends State<_GroupChat> {
  final _input = TextEditingController();
  late final _groupRef = _groups.doc(widget.groupId);
  late final _group = _groupRef.snapshots();
  late final _messagesRef = _groupRef.collection('messages');
  late final _messages = _messagesRef
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots();
  bool _sending = false;
  int _lastMarked = 0;

  void _markRead(Timestamp? timestamp) {
    final at = timestamp?.microsecondsSinceEpoch ?? 0;
    if (at <= _lastMarked || ModalRoute.isCurrentOf(context) != true) return;
    _lastMarked = at;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _readAt(widget.store, widget.groupId) >= at) return;
      unawaited(
        widget.store
            .upsert(_readMarks, {'id': widget.groupId, 'at': at})
            .catchError((Object _) {}),
      );
    });
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _notify(String text) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (_sending || text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await _messagesRef.add({
        'text': text,
        'senderId': widget.user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted && _input.text.trim() == text) _input.clear();
    } catch (e) {
      _notify(_error(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _report(String id) async {
    final reason = await _entry(
      context,
      title: 'Report this message',
      label: 'Reason',
      min: 5,
      max: 400,
      action: 'Send report',
    );
    if (reason == null || !mounted) return;
    try {
      await _calls.httpsCallable('reportStudyMessage').call({
        'id': widget.groupId,
        'messageId': id,
        'reason': reason,
      });
      _notify('Report sent.');
    } catch (e) {
      _notify(_error(e));
    }
  }

  Future<void> _leave() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave this group?'),
        content: const Text(
          'You will no longer see its messages. You can join again with an invite code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _calls.httpsCallable('leaveStudyGroup').call({
        'id': widget.groupId,
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      _notify(_error(e));
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _group,
    builder: (context, groupSnapshot) {
      final group = groupSnapshot.data?.data();
      final members =
          (group?['memberIds'] as List?)?.whereType<String>().toList() ?? [];
      final member = members.contains(widget.user.uid);
      final c = Theme.of(context).colorScheme;
      return Scaffold(
        appBar: AppBar(
          title: Text(group?['name'] as String? ?? 'Study group'),
          actions: [
            if (member)
              PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'copy') {
                    await Clipboard.setData(
                      ClipboardData(text: widget.groupId),
                    );
                    _notify('Invite code copied.');
                  } else if (value == 'members') {
                    if (!mounted) return;
                    Navigator.push<void>(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => _GroupMembers(
                          group: _groupRef,
                          self: widget.user.uid,
                        ),
                      ),
                    );
                  } else {
                    await _leave();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'copy', child: Text('Copy invite code')),
                  PopupMenuItem(value: 'members', child: Text('View members')),
                  PopupMenuItem(value: 'leave', child: Text('Leave group')),
                ],
              ),
          ],
        ),
        body:
            groupSnapshot.connectionState == ConnectionState.waiting &&
                !groupSnapshot.hasData
            ? const Center(child: CircularProgressIndicator())
            : !member
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'This private group is only visible to current members.',
                  ),
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${members.length} members',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                  ),
                  Expanded(
                    child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _messages,
                      builder: (context, snapshot) {
                        if (snapshot.hasError)
                          return const Center(
                            child: Text('Could not load messages.'),
                          );
                        if (!snapshot.hasData)
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        final docs = snapshot.data!.docs;
                        if (docs.isEmpty)
                          return const Center(
                            child: Text('Start the conversation.'),
                          );
                        _markRead(docs.first.data()['createdAt'] as Timestamp?);
                        return ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(14, 5, 14, 12),
                          itemCount: docs.length,
                          itemBuilder: (context, index) {
                            final row = docs[index].data();
                            final senderId = row['senderId'] as String? ?? '';
                            final mine = senderId == widget.user.uid;
                            final memberNumber = members.indexOf(senderId);
                            final date = (row['createdAt'] as Timestamp?)
                                ?.toDate();
                            final clock = date == null
                                ? ''
                                : TimeOfDay.fromDateTime(date).format(context);
                            return Align(
                              alignment: mine
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.sizeOf(context).width * .79,
                                ),
                                child: Card(
                                  color: mine
                                      ? c.primaryContainer
                                      : c.surfaceContainerHigh,
                                  elevation: 0,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      13,
                                      10,
                                      11,
                                      11,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                mine
                                                    ? 'You'
                                                    : memberNumber < 0
                                                    ? 'Former member'
                                                    : 'Member ${memberNumber + 1}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelMedium,
                                              ),
                                            ),
                                            if (clock.isNotEmpty) ...[
                                              const SizedBox(width: 8),
                                              Text(
                                                clock,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall,
                                              ),
                                            ],
                                            if (!mine)
                                              IconButton(
                                                tooltip: 'Report message',
                                                iconSize: 16,
                                                visualDensity:
                                                    VisualDensity.compact,
                                                onPressed: () =>
                                                    _report(docs[index].id),
                                                icon: const Icon(
                                                  Icons.flag_outlined,
                                                ),
                                              ),
                                          ],
                                        ),
                                        SelectableText(
                                          row['text'] as String? ?? '',
                                          style: TextStyle(
                                            color: mine
                                                ? c.onPrimaryContainer
                                                : c.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(13, 4, 13, 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _input,
                              maxLines: 4,
                              minLines: 1,
                              maxLength: 2000,
                              decoration: const InputDecoration(
                                hintText: 'Message the group',
                                counterText: '',
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filled(
                            onPressed: _sending ? null : _send,
                            tooltip: 'Send message',
                            icon: const Icon(Icons.send_rounded),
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

class _GroupMembers extends StatefulWidget {
  const _GroupMembers({required this.group, required this.self});
  final DocumentReference<Map<String, dynamic>> group;
  final String self;

  @override
  State<_GroupMembers> createState() => _GroupMembersState();
}

class _GroupMembersState extends State<_GroupMembers> {
  late final _stream = widget.group.snapshots();
  bool _busy = false;

  Future<void> _remove(String uid, String label) async {
    if (_busy) return;
    final okay = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove $label?'),
        content: const Text(
          'They will lose access until they join again using the group invite code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (okay != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _calls.httpsCallable('removeStudyGroupMember').call({
        'id': widget.group.id,
        'memberId': uid,
      });
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_error(error))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Group members')),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return const Center(child: Text('Group members are unavailable.'));
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final data = snapshot.data!.data();
        final members =
            (data?['memberIds'] as List?)?.whereType<String>().toList() ?? [];
        final owner = data?['ownerId'] as String?;
        if (!members.contains(widget.self))
          return const Center(
            child: Text('You’re not a member of this group.'),
          );
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            for (var i = 0; i < members.length; i++)
              ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(
                  members[i] == widget.self ? 'You' : 'Member ${i + 1}',
                ),
                subtitle: Text(members[i] == owner ? 'Owner' : 'Member'),
                trailing: owner == widget.self && members[i] != widget.self
                    ? IconButton(
                        onPressed: _busy
                            ? null
                            : () => _remove(members[i], 'member ${i + 1}'),
                        tooltip: 'Remove member',
                        icon: const Icon(Icons.person_remove_outlined),
                      )
                    : null,
              ),
          ],
        );
      },
    ),
  );
}
